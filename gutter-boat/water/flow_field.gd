class_name FlowField
extends Node3D
## The water in the gutter, and the one bit of moving air above it.
##
## The water is simulated, not scripted. The gutter is laid out as a grid of
## small cells, each with a bed height, and the shallow water equations move
## water from cell to cell (see addons/regatta_water/shallow_water.glsl). The storm feeds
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
## The most bits of hull that can hold the water back in one tick. Matches the solver.
const MAX_PADDLES: int = ShallowWater.PADDLES
## Size of one cell along the street and across it.
const CELL_ALONG: float = 0.04
const CELL_ACROSS: float = 0.025
## Design depth for the Courant estimate, including backed-up pools.
const DESIGN_DEPTH := 0.25
const AIR_INTERVAL := 1.0 / 30.0
## Water thinner than this does not float anything or show.
const WET: float = 0.0008

@export var tuning: Tuning
@export var street: Street
@export var storm: Storm
## The compiled solver, addons/regatta_water/shallow_water.glsl.
@export var solver: RDShaderFile

## Seconds of water time, advanced on the physics tick.
var time: float = 0.0
## Cells along the street and across it.
var columns: int = 0
var rows: int = 0
## Offset from the curb of the first row of cells. Negative: a strip of sidewalk is included.
var offset_min: float = 0.0
## The wind over the whole street right now at head height, for when there
## is no Wind node to ask.
var gust: Vector3 = Vector3.ZERO
## The weather's wind, if there is any. It knows how the wind differs from
## place to place and with height. Set by the Wind node itself.
var wind: Wind = null
var simulated: bool = false
## Lower-resolution air field shared by the momentum solver and surface.
var air_texture: ImageTexture
var _air_size: Vector2i
var _air: PackedFloat32Array
var _air_wait := 0.0
## How much each cell of a road of stones is above or below the street's smooth shape. Empty on tar.
var _stones: PackedFloat32Array = PackedFloat32Array()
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
## Streams of water landing in the gutter hard enough to knock a boat about.
var falls: Array[Fall] = []
var _brushes: Array[PackedFloat32Array] = []
## Bits of hull holding the water back, waiting for the next tick: eight floats each.
var _paddles_first: PackedFloat32Array = PackedFloat32Array()
var _paddles_jammed: PackedFloat32Array = PackedFloat32Array()
var _paddles_loose: PackedFloat32Array = PackedFloat32Array()
var _eddies: FastNoiseLite = FastNoiseLite.new()
## How far the eddies have been carried downstream so far.
var _drift: float = 0.0
var _settled_storm: float = -1.0
## The kid's breath: where it starts and how fast it blows there. Zero when nobody is blowing.
var _wind_origin: Vector3 = Vector3.ZERO
var _wind_velocity: Vector3 = Vector3.ZERO
var _cell: BedCell = BedCell.new()


func _ready() -> void:
	_eddies.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_eddies.frequency = 1.0
	_eddies.fractal_type = FastNoiseLite.FRACTAL_FBM
	_eddies.fractal_octaves = 2
	_eddies.seed = 9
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
	if street.stones != null:
		# Worked out once: the bed is built again every time something in the gutter shifts.
		_stones.resize(columns * rows)
		for row: int in rows:
			for column: int in columns:
				_stones[row * columns + column] = street.stones.height(
					(float(column) + 0.5) * CELL_ALONG, offset_min + (float(row) + 0.5) * CELL_ACROSS
				)
	_water.resize(columns * rows * 4)
	_bed.resize(columns * rows * 4)
	_aux.resize(columns * rows * 4)
	for node: Node in get_tree().get_nodes_in_group(FlowObstacle.GROUP):
		var obstacle: FlowObstacle = node as FlowObstacle
		_obstacles.append(obstacle)
		obstacle.flow_changed.connect(_on_obstacle_flow_changed)

	_air_size = Vector2i(ceili(columns * CELL_ALONG / 0.4), ceili(rows * CELL_ACROSS / 0.125))
	_air.resize(_air_size.x * _air_size.y * 4)
	air_texture = ImageTexture.create_from_image(_air_image())
	simulated = _sim.start(columns, rows, solver, _air_size)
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
	_drift += channel_speed() * delta
	_air_wait -= delta
	if _air_wait <= 1e-8:
		_air_wait += AIR_INTERVAL
		_update_air()
	if not simulated:
		_brushes.clear()
		_clear_paddles()
		if absf(_storm - _settled_storm) > 0.02:
			settle()
		return
	var steps := ShallowWater.substeps(Vector2(CELL_ALONG, CELL_ACROSS), delta, DESIGN_DEPTH, tuning.water_top_speed)
	_water_bytes = _sim.step(_params(delta / float(steps)), steps)
	_water = _water_bytes.to_float32_array()
	_water_drawn = false
	_brushes.clear()
	_clear_paddles()


func _clear_paddles() -> void:
	_paddles_first.clear()
	_paddles_jammed.clear()
	_paddles_loose.clear()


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
	result.read(_water, _bed, Vector2i(columns, rows), Vector2(CELL_ALONG, CELL_ACROSS),
			Vector2(distance, offset - offset_min), WET)
	if result.depth <= 0.0:
		return result
	var speed_along := result.current.x
	var speed_across := result.current.y
	var outward := street.road_dir_at(distance)
	var downstream := outward.cross(Vector3.UP)
	result.slope = (downstream * result.gradient.x + outward * result.gradient.y).limit_length(tuning.surface_slope_most)
	# The bed churns the water. How hard is the shear speed, which follows
	# from the same law of roughness that holds the current back (Manning):
	# fast, thin water over a rough bed churns most, a deep slow pool hardly
	# at all. The churning is carried along as eddies about as big as the
	# water is deep, drifting downstream and changing as they go.
	var pace: float = sqrt(speed_along * speed_along + speed_across * speed_across)
	result.churn = 3.13 * result.roughness * pace / pow(maxf(result.depth, 0.002), 1.0 / 6.0)
	if tuning.turbulence > 0.0 and result.churn > 0.0005:
		var grain: float = 1.0 / tuning.eddy_size
		var where: Vector3 = Vector3((distance - _drift) * grain, offset * grain * 1.6, time / tuning.eddy_time)
		# Increase mixing in strong shear and bound the RMS speed near jumps.
		var rotation := minf(absf(result.vorticity) * result.depth, pace)
		var rms := minf(result.churn + 0.07 * rotation, pace * 0.25)
		var swirl := RegattaSample.eddy(_eddies, where) * (tuning.turbulence * rms)
		speed_along += swirl.x
		speed_across += swirl.y
	result.velocity = downstream * speed_along + outward * speed_across
	# A floating point follows the surface slope, even across a wave.
	result.velocity.y = result.velocity.dot(result.slope)
	# How much the water here throws itself about: fast water splashes, and so
	# does a steep surface (a jump, a fall, a wave off the curb).
	var head: float = (speed_along * speed_along + speed_across * speed_across) / 19.6
	var steep: float = maxf(result.surface_range - _slope[result.column] * CELL_ALONG, 0.0)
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
func disturb(centre: Vector2, reach: Vector2, rate: float, speed: Vector2, shove: float, spread: float = 0.0) -> void:
	if _brushes.size() >= MAX_BRUSHES:
		return
	_brushes.append(PackedFloat32Array([
		centre.x, centre.y, maxf(reach.x, CELL_ALONG), maxf(reach.y, CELL_ACROSS),
		rate, speed.x, speed.y, shove, spread,
	]))


## Tells everything afloat about a stream of water landing in the gutter
## with force behind it. The fall stays until it is taken away again.
func add_fall(fall: Fall) -> void:
	if not falls.has(fall):
		falls.append(fall)


func remove_fall(fall: Fall) -> void:
	falls.erase(fall)


## Tells the water that a bit of hull is in it at [param spot], for this one
## tick. The water under it, out to [param reach] metres along the street
## and across it, is dragged toward the hull's own [param velocity] with a
## [param hold] of so many metres a second (the drag on the hull, divided by
## the density of water, by how fast the water is slipping past and by the
## patch it is spread over). The main boat is asked to go [param first] so
## that it is never the one left out when the street is full of junk.
## [param pressure_head] is the centre pressure divided by water density
## and gravity, in metres. It displaces the water even at zero slip.
func press(
	spot: FlowSample, reach: Vector2, velocity: Vector3, hold: float, first: bool = false, jammed: bool = false,
	pressure_head: float = 0.0
) -> void:
	if tuning.hold_back <= 0.0 or (hold <= 0.0 and pressure_head <= 0.0):
		return
	var outward := street.road_dir_at(spot.distance)
	var paddle: PackedFloat32Array = PackedFloat32Array([
		spot.distance, spot.offset, maxf(reach.x, CELL_ALONG * 1.5), maxf(reach.y, CELL_ACROSS * 1.5),
		velocity.dot(outward.cross(Vector3.UP)), velocity.dot(outward),
		hold * tuning.hold_back, pressure_head * tuning.hold_back,
	])
	# When there are more than the water can take in one tick, the player's
	# boat comes first, then whatever is blocking the channel.
	if first:
		_paddles_first.append_array(paddle)
	elif jammed:
		_paddles_jammed.append_array(paddle)
	else:
		_paddles_loose.append_array(paddle)


## How many bits of hull are holding the water back this tick.
func paddle_count() -> int:
	@warning_ignore("integer_division")
	return mini((_paddles_first.size() + _paddles_jammed.size() + _paddles_loose.size()) / 8, MAX_PADDLES)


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
	if wind == null:
		return gust + _breath_at(at)
	var under: FlowSample = sample(at)
	var height: float = at.y - maxf(under.surface_y, under.ground_y)
	return wind.at(at, under.distance, under.offset, height) + _breath_at(at)


## True while the kid is blowing.
func breath_blowing() -> bool:
	return _wind_velocity != Vector3.ZERO


## How fast the kid's breath is moving the air at a world position, on top of the wind.
func breath_at(at: Vector3) -> Vector3:
	return _breath_at(at)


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
		var barrier: float = 0.0 if tuning.stream_bed else street.drain_barrier(distance)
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
			if row == runoff_row and barrier == 0.0:
				# Rain running off the road comes in along its far edge.
				_cell.storm_source += tuning.road_runoff / CELL_ACROSS
			var index: int = (row * columns + column) * 4
			_bed[index] = _low[column] + barrier + _profile[row] - street.pit_depth_over(distance, offset, CELL_ALONG, CELL_ACROSS) + _cell.rise
			if not _stones.is_empty():
				_bed[index] += _stones[row * columns + column]
			_bed[index + 1] = _cell.roughness
			_bed[index + 2] = _cell.source
			_bed[index + 3] = _cell.storm_source
			_aux[index] = _cell.push.x
			_aux[index + 1] = _cell.push.y
			_aux[index + 2] = _cell.drain
	_sim.set_maps(_bed, _aux)
	bed_texture.update(_as_image(_bed.to_byte_array()))


func _air_image() -> Image:
	return Image.create_from_data(_air_size.x, _air_size.y, false, Image.FORMAT_RGBAF, _air.to_byte_array())


## Sample the same travelling gust and shelter as the sails, in each
## section's local frame. The solver interpolates between sample centres.
func _update_air() -> void:
	var scale := RegattaWind.height_factor(10.0, tuning.wind_roughness)
	# Shelter varies over centimetres while the gust field varies over
	# metres. Reuse two shelter coefficients per row and interpolate the
	# free wind between cross-stream probes at most four rows apart.
	var spacing := rows * CELL_ACROSS / _air_size.y
	var factors := PackedVector2Array()
	for y: int in _air_size.y:
		var offset := offset_min + (y + 0.5) * spacing
		factors.append(Vector2(
			Wind.crosswind_factor(tuning, 1.0, offset, 0.04),
			Wind.crosswind_factor(tuning, -1.0, offset, 0.04)))
	var stride := clampi(floori(tuning.wind_flurry_size * 0.2 / spacing), 1, 4)
	for x: int in _air_size.x:
		var distance := (x + 0.5) * columns * CELL_ALONG / _air_size.x
		var origin := street.position_at(distance)
		var outward := street.road_dir_at(distance)
		var along := outward.cross(Vector3.UP)
		var start := origin + outward * (offset_min + 0.5 * spacing)
		var next := gust if wind == null else wind.overhead(start)
		var air := next
		var increment := Vector3.ZERO
		for y: int in _air_size.y:
			if y % stride == 0:
				air = next
				next = gust if wind == null else wind.overhead(start + outward * ((y + stride) * spacing))
				increment = (next - air) / stride
			var across := air.dot(outward)
			var sheltered := Wind.covered(distance, offset_min + (y + 0.5) * spacing)
			var factor := factors[y].x if across > 0.0 else factors[y].y
			var i := 4 * (y * _air_size.x + x)
			_air[i] = air.dot(along) * scale * (0.15 if sheltered else 1.0)
			_air[i + 1] = 0.0 if sheltered else across * scale * factor
			_air[i + 2] = 0.0 if sheltered else 1.0
			air += increment
	_sim.set_air(_air)
	air_texture.update(_air_image())


## The block of numbers the solver reads each tick.
func _params(step: float) -> PackedFloat32Array:
	var params := ShallowWater.parameters(Vector2(CELL_ALONG, CELL_ACROSS), step)
	params[ShallowWater.OPTIONS] = 0.0
	params[ShallowWater.OPTIONS + 1] = 1.0
	params[3] = _storm
	params[4] = channel_depth()
	params[5] = _low[0]
	params[6] = _slope[0]
	params[9] = tuning.water_top_speed
	params[10] = float(_brushes.size())
	params[11] = offset_min
	for index: int in _brushes.size():
		var brush: PackedFloat32Array = _brushes[index]
		for part: int in 4:
			params[ShallowWater.BRUSH_PLACE + index * 4 + part] = brush[part]
			params[ShallowWater.BRUSH_PUSH + index * 4 + part] = brush[4 + part]
		params[ShallowWater.BRUSH_MORE + index * 4] = brush[8]
	params[ShallowWater.WIND + 3] = tuning.air_density / tuning.water_density * 0.0013 * tuning.wind_on_water
	var count: int = paddle_count()
	var paddles: PackedFloat32Array = _paddles_first + _paddles_jammed + _paddles_loose
	params[ShallowWater.WIND + 2] = float(count)
	var box: Rect2 = Rect2()
	for index: int in count:
		var from: int = index * 8
		for part: int in 4:
			params[ShallowWater.PADDLE_PLACE + index * 4 + part] = paddles[from + part]
			params[ShallowWater.PADDLE_PUSH + index * 4 + part] = paddles[from + 4 + part]
		var patch: Rect2 = Rect2(
			paddles[from] - paddles[from + 2], paddles[from + 1] - paddles[from + 3],
			paddles[from + 2] * 2.0, paddles[from + 3] * 2.0,
		)
		box = patch if index == 0 else box.merge(patch)
	params[ShallowWater.PADDLE_BOX] = box.position.x
	params[ShallowWater.PADDLE_BOX + 1] = box.position.y
	params[ShallowWater.PADDLE_BOX + 2] = box.end.x
	params[ShallowWater.PADDLE_BOX + 3] = box.end.y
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
