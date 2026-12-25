class_name FlowField
extends Node3D
## The water in the gutter, and the one bit of moving air above it.
##
## The water is simulated, not scripted. The gutter is laid out as a grid of
## small cells, each with a bed height, and the shallow water equations move
## water from cell to cell (see water/shallow_water.glsl). The storm feeds
## water in at the top of the block and off the road, and it runs down, pools,
## spills, piles up and drains by itself. Obstacles do not tell the water what
## to do. They only change the bed (a rock, a dam, a tyre), its roughness
## (gravel, a crack), or add and take water (a hose, a pipe, a drain), and
## the water works the rest out.
##
## Everything else asks this node what the water is doing at a point, with
## [method sample].
##
## The simulation runs on the graphics card and needs the Forward+ or Mobile
## renderer. Without one (the Compatibility renderer, or no display) the
## water is frozen as the steady flow the storm would settle to on an empty
## gutter, so the project still loads and runs.

## The most passing disturbances in one tick. Matches the solver.
const MAX_BRUSHES: int = ShallowWater.BRUSHES
## Size of one cell along the street and across it.
const CELL_ALONG: float = 0.04
const CELL_ACROSS: float = 0.025
## The longest time step the water can take and stay steady with cells this
## small. Each physics tick is cut into as many steps as that needs.
const LONGEST_STEP: float = 0.0022
## Water thinner than this does not float anything or show.
const WET: float = 0.0008

@export var tuning: Tuning
@export var street: Street
@export var storm: Storm
## The compiled solver, water/shallow_water.glsl.
@export var solver: RDShaderFile

## Seconds of water time, advanced on the physics tick.
var time: float = 0.0
## Cells along the street and across it.
var columns: int = 0
var rows: int = 0
## Offset from the curb of the first row of cells. Negative: a strip of sidewalk is included.
var offset_min: float = 0.0
## True when the water is really being simulated.
## The wind blowing over the whole street right now, set by the Wind node.
var gust: Vector3 = Vector3.ZERO
var simulated: bool = false
## The water as a texture, for drawing: depth, depth times speed along,
## depth times speed across, foam.
var water_texture: ImageTexture = null
## The bed as a texture, for drawing: height, roughness, inflows.
var bed_texture: ImageTexture = null

var _storm: float = 0.0
var _obstacles: Array[FlowObstacle] = []
var _sim: ShallowWater = ShallowWater.new()
## Four floats a cell: depth, depth * speed along, depth * speed across, foam.
var _water: PackedFloat32Array = PackedFloat32Array()
var _water_bytes: PackedByteArray = PackedByteArray()
var _water_drawn: bool = false
## Four floats a cell: bed height, roughness, steady inflow, storm inflow.
var _bed: PackedFloat32Array = PackedFloat32Array()
## Four floats a cell: inflow speed along and across, drain rate, unused.
var _aux: PackedFloat32Array = PackedFloat32Array()
## The street at the middle of each column of cells.
var _low: PackedFloat32Array = PackedFloat32Array()
var _slope: PackedFloat32Array = PackedFloat32Array()
## Height of the street's shape above its low line for each row of cells.
var _profile: PackedFloat32Array = PackedFloat32Array()
## Disturbances waiting for the next tick, eight floats each.
var _brushes: Array[PackedFloat32Array] = []
var _settled_storm: float = -1.0
## The kid's breath: where it starts and how fast it blows there. Zero when nobody is blowing.
var _wind_origin: Vector3 = Vector3.ZERO
var _wind_velocity: Vector3 = Vector3.ZERO
var _cell: BedCell = BedCell.new()


func _ready() -> void:
	prepare()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_sim.stop()


## Gets the water ready to be sampled. Its own child nodes start before it
## does, so they call this first. Calling it again does nothing.
func prepare() -> void:
	if columns > 0:
		return
	_storm = storm.intensity
	storm.intensity_changed.connect(_on_storm_intensity_changed)
	offset_min = -tuning.water_curb_margin
	columns = int(ceilf(street.length / CELL_ALONG))
	rows = int(ceilf((tuning.water_reach + tuning.water_curb_margin) / CELL_ACROSS))
	_low.resize(columns)
	_slope.resize(columns)
	for column: int in columns:
		var distance: float = (float(column) + 0.5) * CELL_ALONG
		_low[column] = street.position_at(distance).y
		_slope[column] = street.slope_at(distance)
	_profile.resize(rows)
	for row: int in rows:
		_profile[row] = street.profile_height(offset_min + (float(row) + 0.5) * CELL_ACROSS)
	_water.resize(columns * rows * 4)
	_bed.resize(columns * rows * 4)
	_aux.resize(columns * rows * 4)
	for node: Node in get_tree().get_nodes_in_group(FlowObstacle.GROUP):
		var obstacle: FlowObstacle = node as FlowObstacle
		_obstacles.append(obstacle)
		obstacle.flow_changed.connect(_on_obstacle_flow_changed)

	simulated = _sim.start(columns, rows, solver)
	if not simulated:
		push_warning(
			"The water simulation needs the Forward+ or Mobile renderer. "
			+ "Without it the water is frozen as a steady flow."
		)
	bed_texture = ImageTexture.create_from_image(_as_image(_bed.to_byte_array()))
	_bake(0.0, street.length)
	settle()


func _physics_process(delta: float) -> void:
	time += delta
	if not simulated:
		_brushes.clear()
		if absf(_storm - _settled_storm) > 0.02:
			settle()
		return
	var steps: int = clampi(int(ceilf(delta / LONGEST_STEP)), 1, 16)
	_water_bytes = _sim.step(_params(delta / float(steps)), steps)
	_water = _water_bytes.to_float32_array()
	_water_drawn = false
	_brushes.clear()


## Brings the textures the water is drawn from up to date. Called once a frame.
func refresh_textures() -> void:
	if _water_drawn:
		return
	_water_drawn = true
	var image: Image = _as_image(_water_bytes)
	if water_texture == null:
		water_texture = ImageTexture.create_from_image(image)
	else:
		water_texture.update(image)


## Fills the gutter with the steady flow the storm would settle to on an
## empty street: level across, as deep at the low line as the storm makes
## it, moving at the speed Manning's formula gives. The simulation takes it
## from there. Used at the start, and by tools that want settled water at once.
func settle() -> void:
	_settled_storm = _storm
	var deep: float = channel_depth()
	var index: int = 0
	for row: int in rows:
		for column: int in columns:
			var depth: float = maxf(_low[column] + deep - _bed[index], 0.0)
			# Only the gutter starts wet, not hollows out on the far side of the road.
			if _profile[row] > deep:
				depth = 0.0
			_water[index] = depth
			_water[index + 1] = depth * speed_for(depth, _slope[column], _bed[index + 1])
			_water[index + 2] = 0.0
			_water[index + 3] = 0.0
			index += 4
	_water_bytes = _water.to_byte_array()
	_water_drawn = false
	_sim.set_water(_water)


## Storm strength the water is currently being fed at.
func storm_strength() -> float:
	return _storm


## Water time for drawing, smoothed between physics ticks.
func visual_time() -> float:
	var tick: float = 1.0 / float(Engine.physics_ticks_per_second)
	return time + Engine.get_physics_interpolation_fraction() * tick


## Depth over the gutter's low line of the water the storm feeds in at the top of the block.
func channel_depth() -> float:
	return lerpf(tuning.depth_drizzle, tuning.depth_downpour, _storm)


## Speed of that water as it comes in.
func channel_speed() -> float:
	return speed_for(channel_depth(), street.slope_at(0.0), tuning.manning_roughness)


## Manning's formula: how fast water this deep settles to on a bed this steep and this rough.
func speed_for(depth: float, slope: float, roughness: float) -> float:
	return pow(maxf(depth, 0.0), 2.0 / 3.0) * sqrt(slope) / roughness


## Samples the water at a world position.
func sample(world_position: Vector3) -> FlowSample:
	var course: Vector2 = street.to_course(world_position)
	return sample_course(course.x, course.y)


## Samples the water at a distance along the gutter and an offset from the curb.
func sample_course(distance: float, offset: float) -> FlowSample:
	var result: FlowSample = FlowSample.new()
	result.distance = distance
	result.offset = offset
	var x: float = clampf(distance / CELL_ALONG - 0.5, 0.0, float(columns) - 1.001)
	var y: float = clampf((offset - offset_min) / CELL_ACROSS - 0.5, 0.0, float(rows) - 1.001)
	var column: int = int(x)
	var row: int = int(y)
	var along: float = x - float(column)
	var across: float = y - float(row)
	var near: int = (row * columns + column) * 4
	var far: int = near + columns * 4

	# The ground is blended from the four cells around the spot. The water is
	# blended only from those that are wet, so a dry bank does not drag the
	# surface up or the current down.
	var ground: float = 0.0
	var wet: float = 0.0
	var surface: float = 0.0
	var speed_along: float = 0.0
	var speed_across: float = 0.0
	var corners: PackedInt32Array = PackedInt32Array([near, near + 4, far, far + 4])
	var weights: PackedFloat32Array = PackedFloat32Array([
		(1.0 - along) * (1.0 - across), along * (1.0 - across), (1.0 - along) * across, along * across,
	])
	var lowest: float = INF
	var highest: float = -INF
	for corner: int in 4:
		var index: int = corners[corner]
		var weight: float = weights[corner]
		var bed: float = _bed[index]
		ground += weight * bed
		var depth: float = _water[index]
		if depth <= WET:
			continue
		wet += weight
		surface += weight * (bed + depth)
		speed_along += weight * _water[index + 1] / depth
		speed_across += weight * _water[index + 2] / depth
		lowest = minf(lowest, bed + depth)
		highest = maxf(highest, bed + depth)
	result.ground_y = ground
	result.surface_y = ground
	if wet < 0.02:
		return result
	surface /= wet
	if surface <= ground:
		return result
	speed_along /= wet
	speed_across /= wet
	result.surface_y = surface
	result.depth = surface - ground
	result.velocity = (
		street.tangent_at(distance) * speed_along + street.road_dir_at(distance) * speed_across
	)
	# How much the water here throws itself about: fast water splashes, and so
	# does a steep surface (a jump, a fall, a wave off the curb).
	var head: float = (speed_along * speed_along + speed_across * speed_across) / 19.6
	var steep: float = maxf(highest - lowest - _slope[column] * CELL_ALONG, 0.0)
	result.wave_height = minf(tuning.splash_from_speed * head + tuning.splash_from_slope * steep, result.depth)
	return result


## Adds an obstacle that was not there at the start, such as a rock the kid sets down.
func add_obstacle(obstacle: FlowObstacle) -> void:
	if _obstacles.has(obstacle):
		return
	_obstacles.append(obstacle)
	obstacle.flow_changed.connect(_on_obstacle_flow_changed)
	_on_obstacle_flow_changed(obstacle)


## Takes an obstacle away again and lets the water close over where it was.
func remove_obstacle(obstacle: FlowObstacle) -> void:
	if not _obstacles.has(obstacle):
		return
	_obstacles.erase(obstacle)
	obstacle.flow_changed.disconnect(_on_obstacle_flow_changed)
	_on_obstacle_flow_changed(obstacle)


## Disturbs the water for this one tick around a spot on the course. Water is
## added at [param rate] metres of depth a second, moving at [param speed]
## (x along the street, y out from the curb), and the water already there is
## shoved toward that speed at [param shove] a second.
func disturb(centre: Vector2, reach: Vector2, rate: float, speed: Vector2, shove: float) -> void:
	if _brushes.size() >= MAX_BRUSHES:
		return
	_brushes.append(PackedFloat32Array([
		centre.x, centre.y, maxf(reach.x, CELL_ALONG), maxf(reach.y, CELL_ACROSS),
		rate, speed.x, speed.y, shove,
	]))


## Drops [param depth] metres of water onto a spot, all at once. A ring
## spreads out from it.
func splash(world_position: Vector3, radius: float, depth: float) -> void:
	var tick: float = 1.0 / float(Engine.physics_ticks_per_second)
	disturb(street.to_course(world_position), Vector2(radius, radius), depth / tick, Vector2.ZERO, 0.0)


## Starts or moves the breath: air leaving [param origin] at [param velocity].
func set_wind(origin: Vector3, velocity: Vector3) -> void:
	_wind_origin = origin
	_wind_velocity = Vector3(velocity.x, 0.0, velocity.z)


## Stops the breath.
func clear_wind() -> void:
	_wind_velocity = Vector3.ZERO


## How fast the air is moving at a world position. A breath is a narrow jet
## that widens and slows as it goes, and is spent a short way out.
func air_velocity(at: Vector3) -> Vector3:
	return gust + _breath_at(at)


func _breath_at(at: Vector3) -> Vector3:
	var speed: float = _wind_velocity.length()
	if speed < 0.001:
		return Vector3.ZERO
	var direction: Vector3 = _wind_velocity / speed
	var x: float = at.x - _wind_origin.x
	var z: float = at.z - _wind_origin.z
	var along: float = x * direction.x + z * direction.z
	if along < -tuning.breath_radius or along > tuning.breath_length:
		return Vector3.ZERO
	var across_squared: float = maxf(x * x + z * z - along * along, 0.0)
	var width: float = tuning.breath_radius + maxf(along, 0.0) * tuning.breath_spread
	var strength: float = (
		exp(-across_squared / (width * width))
		* (1.0 - maxf(along, 0.0) / tuning.breath_length)
		* smoothstep(-tuning.breath_radius, 0.0, along)
		* tuning.breath_radius / width
	)
	return _wind_velocity * strength


## Works out the bed between two distances: the street itself, then
## whatever each obstacle there does to it.
func _bake(from_distance: float, to_distance: float) -> void:
	var first: int = clampi(int(floorf(from_distance / CELL_ALONG)), 0, columns - 1)
	var last: int = clampi(int(ceilf(to_distance / CELL_ALONG)), 0, columns - 1)
	var near: Array[FlowObstacle] = []
	var runoff_row: int = rows - 2
	for column: int in range(first, last + 1):
		var distance: float = (float(column) + 0.5) * CELL_ALONG
		near.clear()
		for obstacle: FlowObstacle in _obstacles:
			var along: float = distance - obstacle.distance()
			if along >= -obstacle.reach_upstream() and along <= obstacle.reach_downstream():
				near.append(obstacle)
		for row: int in rows:
			var offset: float = offset_min + (float(row) + 0.5) * CELL_ACROSS
			_cell.reset(tuning.manning_roughness)
			for obstacle: FlowObstacle in near:
				obstacle.shape_bed(distance - obstacle.distance(), offset, _cell)
			if row == runoff_row:
				# Rain running off the road comes in along its far edge.
				_cell.storm_source += tuning.road_runoff / CELL_ACROSS
			var index: int = (row * columns + column) * 4
			_bed[index] = _low[column] + _profile[row] - street.pit_depth(distance, offset) + _cell.rise
			_bed[index + 1] = _cell.roughness
			_bed[index + 2] = _cell.source
			_bed[index + 3] = _cell.storm_source
			_aux[index] = _cell.push.x
			_aux[index + 1] = _cell.push.y
			_aux[index + 2] = _cell.drain
	_sim.set_maps(_bed, _aux)
	bed_texture.update(_as_image(_bed.to_byte_array()))


## The block of numbers the solver reads each tick.
func _params(step: float) -> PackedFloat32Array:
	var params: PackedFloat32Array = PackedFloat32Array()
	params.resize(ShallowWater.PARAM_FLOATS)
	params[0] = step
	params[1] = CELL_ALONG
	params[2] = CELL_ACROSS
	params[3] = _storm
	params[4] = channel_depth()
	params[5] = _low[0]
	params[6] = _slope[0]
	params[7] = 9.81
	params[8] = 0.00002
	params[9] = tuning.water_top_speed
	params[10] = float(_brushes.size())
	params[11] = offset_min
	for index: int in _brushes.size():
		var brush: PackedFloat32Array = _brushes[index]
		for part: int in 4:
			params[ShallowWater.BRUSH_PLACE + index * 4 + part] = brush[part]
			params[ShallowWater.BRUSH_PUSH + index * 4 + part] = brush[4 + part]
	return params


func _as_image(bytes: PackedByteArray) -> Image:
	return Image.create_from_data(columns, rows, false, Image.FORMAT_RGBAF, bytes)


func _on_storm_intensity_changed(intensity: float) -> void:
	_storm = intensity


func _on_obstacle_flow_changed(obstacle: FlowObstacle) -> void:
	_bake(
		obstacle.distance() - obstacle.reach_upstream(),
		obstacle.distance() + obstacle.reach_downstream(),
	)
