class_name FlowField
extends Node3D
## The fake river. Not a fluid simulation: for any point it works out a water
## height and a current velocity from the gutter curve and the storm value.
##
## The water sits level across the gutter, so it is deepest over the gutter's
## low line and thins to nothing up the road. The current runs downstream at
## the speed Manning's formula gives for the depth of water at that spot and
## the slope of the street there, with a gentle pull back toward the low
## line and a slow sideways wander so nothing rides on rails. Obstacles bend
## all of that locally through a baked grid, hoses, pipes and cracks add or
## take water from where they sit on downstream, and splashes and ripples
## ride on top for a moment. It also knows about the one moving bit of air
## above the water: the kid's breath.

## The most splashes and ripples alive at once. Matches the water shader.
const MAX_PULSES: int = 8
## The most places water can join or leave the gutter. Matches the water shader.
const MAX_INFLOWS: int = 8
## Size of one square of the obstacle grid.
const GRID_CELL: float = 0.1

@export var tuning: Tuning
@export var street: Street
@export var storm: Storm

## Seconds of water time, advanced on the physics tick.
var time: float = 0.0
## How obstacles bend the flow, baked over the whole gutter.
var grid: FlowGrid = null

var _storm: float = 0.0
var _pulses: Array[FlowPulse] = []
var _obstacles: Array[FlowObstacle] = []
## Obstacles that add or take water, and how much each adds right now.
var _sources: Array[FlowObstacle] = []
var _inflow_starts: PackedFloat32Array = PackedFloat32Array()
var _inflow_mixes: PackedFloat32Array = PackedFloat32Array()
var _inflow_amounts: PackedFloat32Array = PackedFloat32Array()
## The kid's breath: where it starts and how fast it blows there. Zero when nobody is blowing.
var _wind_origin: Vector3 = Vector3.ZERO
var _wind_velocity: Vector3 = Vector3.ZERO
## Scratch cell reused by every sample.
var _cell: FlowCell = FlowCell.new()


func _ready() -> void:
	prepare()


## Gets the flow field ready to be sampled. Its own child nodes start before
## it does, so they call this first. Calling it again does nothing.
func prepare() -> void:
	if grid != null:
		return
	_storm = storm.intensity
	storm.intensity_changed.connect(_on_storm_intensity_changed)
	grid = FlowGrid.new(street.length, tuning.water_reach, GRID_CELL)
	for node: Node in get_tree().get_nodes_in_group(FlowObstacle.GROUP):
		var obstacle: FlowObstacle = node as FlowObstacle
		_obstacles.append(obstacle)
		obstacle.flow_changed.connect(_on_obstacle_flow_changed)
		var gives_water: bool = (
			not is_zero_approx(obstacle.inflow(0.0)) or not is_zero_approx(obstacle.inflow(1.0))
		)
		if gives_water and _sources.size() < MAX_INFLOWS:
			_sources.append(obstacle)
			_inflow_starts.append(obstacle.distance())
			_inflow_mixes.append(obstacle.inflow_mix())
			_inflow_amounts.append(0.0)
	_update_inflows()
	_bake(0.0, street.length)


func _physics_process(delta: float) -> void:
	time += delta
	_age_pulses(delta)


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


## Storm strength the water is currently responding to.
func storm_strength() -> float:
	return _storm


## Water time for drawing, smoothed between physics ticks.
func visual_time() -> float:
	var tick: float = 1.0 / float(Engine.physics_ticks_per_second)
	return time + Engine.get_physics_interpolation_fraction() * tick


## Water depth over the gutter's low line in open flow at the current storm strength.
func channel_depth() -> float:
	return lerpf(tuning.depth_drizzle, tuning.depth_downpour, _storm)


## Current speed over the gutter's low line in open flow at the current
## storm strength, on a stretch of average slope.
func channel_speed() -> float:
	return speed_for(channel_depth(), street.mean_slope)


## Manning's formula: how fast water this deep runs down a bed this steep.
func speed_for(depth: float, slope: float) -> float:
	return manning() * pow(maxf(depth, 0.0), tuning.depth_speed_exponent) * sqrt(slope)


## The constant in front of Manning's formula.
func manning() -> float:
	return tuning.surface_speed / tuning.manning_roughness


## Depth added to (or taken from) open flow at this distance by hoses, pipes and cracks.
func added_depth(distance: float) -> float:
	var total: float = 0.0
	for index: int in _inflow_starts.size():
		var start: float = _inflow_starts[index]
		if distance > start:
			total += _inflow_amounts[index] * smoothstep(start, start + _inflow_mixes[index], distance)
	return total


## Water depth over the gutter's low line in open flow at this distance.
func channel_depth_at(distance: float) -> float:
	return maxf(channel_depth() + added_depth(distance), tuning.depth_floor)


## Current speed over the gutter's low line in open flow at this distance.
func channel_speed_at(distance: float) -> float:
	return speed_for(channel_depth_at(distance), street.slope_at(distance))


## Where water joins or leaves the gutter, for the water surface to draw:
## distances, mixing lengths and the depth each adds right now.
func inflow_starts() -> PackedFloat32Array:
	return _inflow_starts


func inflow_mixes() -> PackedFloat32Array:
	return _inflow_mixes


func inflow_amounts() -> PackedFloat32Array:
	return _inflow_amounts


## Samples the water at a world position.
func sample(world_position: Vector3) -> FlowSample:
	var course: Vector2 = street.to_course(world_position)
	return sample_course(course.x, course.y)


## Samples the water at a distance along the gutter and an offset from the curb.
func sample_course(distance: float, offset: float) -> FlowSample:
	var result: FlowSample = FlowSample.new()
	result.distance = distance
	result.offset = offset
	grid.sample(distance, offset, _cell)

	var low_line_y: float = street.position_at(distance).y
	var added: float = added_depth(distance)
	var deepest: float = maxf(channel_depth() + added, tuning.depth_floor) * _cell.depth_scale
	var ground: float = street.profile_height(offset) - street.pit_depth(distance, offset)
	var still_depth: float = deepest - ground
	result.ground_y = low_line_y + ground
	result.surface_y = low_line_y + deepest
	if still_depth <= 0.0:
		return result

	result.wave_height = _wave_size(still_depth) * (1.0 + _cell.roughness)
	result.surface_y += result.wave_height * _wave_shape(distance, offset)

	# The extra depth of a hole in the bed is dead water. It does not add speed.
	var open_speed: float = speed_for(minf(still_depth, deepest), street.slope_at(distance))
	var speed: float = open_speed * _cell.speed_scale
	var pull: float = clampf(
		(tuning.channel_offset - offset) * tuning.channel_pull,
		-tuning.channel_pull_limit,
		tuning.channel_pull_limit,
	)
	var sideways: float = (
		speed * (pull + tuning.turbulence * _swirl(distance, offset))
		+ open_speed * _cell.side_push
	)
	result.velocity = street.tangent_at(distance) * speed + street.road_dir_at(distance) * sideways

	if not _pulses.is_empty():
		# Splashes and ripples lift the surface and shove the current as they pass.
		var at: Vector3 = street.to_world(distance, offset)
		var room: float = clampf(still_depth / tuning.pulse_full_depth, 0.0, 1.0)
		for pulse: FlowPulse in _pulses:
			var strength: float = pulse.crest(at) * pulse.fade() * room
			if strength < 0.002:
				continue
			result.surface_y += pulse.height * strength
			result.wave_height += pulse.height * strength
			result.velocity += pulse.push_direction(at) * pulse.push * strength

	result.depth = maxf(result.surface_y - result.ground_y, 0.0)
	return result


## Splashes the water at a world position: a ring spreads out and pushes
## anything floating nearby away from the spot.
func poke(world_position: Vector3) -> void:
	var pulse: FlowPulse = FlowPulse.new()
	pulse.origin = world_position
	pulse.life = tuning.poke_life
	pulse.speed = tuning.poke_ring_speed
	pulse.height = tuning.poke_height
	pulse.push = tuning.poke_push
	pulse.thickness = tuning.poke_ring_thickness
	_add_pulse(pulse)


## Sends a small wave across the water from a world position, travelling in
## [param direction].
func push_wave(world_position: Vector3, direction: Vector3) -> void:
	var level: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if level.length() < 0.001:
		return
	var pulse: FlowPulse = FlowPulse.new()
	pulse.origin = world_position
	pulse.direction = level.normalized()
	pulse.life = tuning.wave_life
	pulse.speed = tuning.wave_speed
	pulse.height = tuning.wave_height
	pulse.push = tuning.wave_push
	pulse.thickness = tuning.wave_thickness
	pulse.half_length = tuning.wave_half_length
	_add_pulse(pulse)


## The splashes and ripples alive right now, for the water surface to draw.
func pulses() -> Array[FlowPulse]:
	return _pulses


## Works out how the obstacles bend the flow between two distances and
## stores it in the grid.
func _bake(from_distance: float, to_distance: float) -> void:
	var first: int = clampi(int(floorf(from_distance / GRID_CELL)), 0, grid.columns - 1)
	var last: int = clampi(int(ceilf(to_distance / GRID_CELL)), 0, grid.columns - 1)
	var cell: FlowCell = FlowCell.new()
	var near: Array[FlowObstacle] = []
	for column: int in range(first, last + 1):
		var distance: float = float(column) * GRID_CELL
		# Only the obstacles whose reach covers this slice of gutter matter here.
		near.clear()
		for obstacle: FlowObstacle in _obstacles:
			var along: float = distance - obstacle.distance()
			if along >= -obstacle.reach_upstream() and along <= obstacle.reach_downstream():
				near.append(obstacle)
		for row: int in grid.rows:
			var offset: float = float(row) * GRID_CELL
			cell.reset()
			for obstacle: FlowObstacle in near:
				obstacle.shape_flow(distance - obstacle.distance(), offset, cell)
			grid.write(column, row, cell)
	grid.refresh_texture()


## How tall the waves run in water this deep at the current storm strength.
func _wave_size(still_depth: float) -> float:
	return minf(
		lerpf(tuning.wave_height_drizzle, tuning.wave_height_downpour, _storm),
		still_depth * tuning.wave_depth_limit,
	)


## The shape of the waves, to be scaled by their size: standing riffles, chop
## that travels downstream, and small ripples that ride the current.
## water_surface.gdshader repeats this sum so the picture and the physics agree.
func _wave_shape(distance: float, offset: float) -> float:
	var riffle: float = sin(TAU * distance / tuning.riffle_length + offset * 2.0)
	var chop: float = sin(
		TAU * (distance - tuning.chop_speed * time) / tuning.chop_length - offset * 5.0
	)
	var ripple: float = sin(
		TAU * (distance - channel_speed() * time) / tuning.ripple_length + offset * 17.0
	)
	return 0.6 * riffle + 0.4 * chop + tuning.ripple_share * ripple


## A slow sideways wander of the current, from -1 to 1.
func _swirl(distance: float, offset: float) -> float:
	var phase: float = TAU * distance / tuning.turbulence_length
	var drift: float = time * tuning.turbulence_rate
	return sin(phase + drift) * cos(phase * 0.37 - drift * 1.7 + offset * 3.0)


func _add_pulse(pulse: FlowPulse) -> void:
	if _pulses.size() >= MAX_PULSES:
		_pulses.pop_front()
	_pulses.append(pulse)


func _age_pulses(delta: float) -> void:
	if _pulses.is_empty():
		return
	var alive: Array[FlowPulse] = []
	for pulse: FlowPulse in _pulses:
		pulse.age += delta
		if pulse.age >= pulse.life:
			continue
		# Disturbances ride downstream with the water they are in.
		var course: Vector2 = street.to_course(pulse.origin)
		var drift: Vector3 = _calm_velocity(course.x, course.y)
		pulse.origin += Vector3(drift.x, 0.0, drift.z) * delta
		alive.append(pulse)
	_pulses = alive


## The current with no waves, swirls or disturbances: what carries a pulse along.
func _calm_velocity(distance: float, offset: float) -> Vector3:
	grid.sample(distance, offset, _cell)
	var deepest: float = channel_depth_at(distance) * _cell.depth_scale
	var still_depth: float = deepest - street.profile_height(offset) + street.pit_depth(distance, offset)
	if still_depth <= 0.0:
		return Vector3.ZERO
	var speed: float = (
		speed_for(minf(still_depth, deepest), street.slope_at(distance)) * _cell.speed_scale
	)
	return street.tangent_at(distance) * speed


func _update_inflows() -> void:
	for index: int in _sources.size():
		_inflow_amounts[index] = _sources[index].inflow(_storm)


func _on_storm_intensity_changed(intensity: float) -> void:
	_storm = intensity
	_update_inflows()


func _on_obstacle_flow_changed(obstacle: FlowObstacle) -> void:
	_bake(
		obstacle.distance() - obstacle.reach_upstream(),
		obstacle.distance() + obstacle.reach_downstream(),
	)
