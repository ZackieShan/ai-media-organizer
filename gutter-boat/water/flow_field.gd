class_name FlowField
extends Node3D
## The fake river. Not a fluid simulation: for any point it works out a water
## height and a current velocity from the gutter curve and the storm value.
##
## The water sits level across the gutter, so it is deepest over the gutter's
## low line and thins to nothing up the road. The current runs downstream,
## fastest where the water is deepest, with a gentle pull back toward the low
## line and a slow sideways wander so nothing rides on rails.

@export var tuning: Tuning
@export var street: Street
@export var storm: Storm

## Seconds of water time, advanced on the physics tick.
var time: float = 0.0

var _storm: float = 0.0


func _ready() -> void:
	_storm = storm.intensity
	storm.intensity_changed.connect(_on_storm_intensity_changed)


func _physics_process(delta: float) -> void:
	time += delta


## Storm strength the water is currently responding to.
func storm_strength() -> float:
	return _storm


## Water time for drawing, smoothed between physics ticks.
func visual_time() -> float:
	var tick: float = 1.0 / float(Engine.physics_ticks_per_second)
	return time + Engine.get_physics_interpolation_fraction() * tick


## Water depth over the gutter's low line at the current storm strength.
func channel_depth() -> float:
	return lerpf(tuning.depth_drizzle, tuning.depth_downpour, _storm)


## Current speed over the gutter's low line at the current storm strength.
func channel_speed() -> float:
	return lerpf(tuning.speed_drizzle, tuning.speed_downpour, _storm)


## Samples the water at a world position.
func sample(world_position: Vector3) -> FlowSample:
	var course: Vector2 = street.to_course(world_position)
	return sample_course(course.x, course.y)


## Samples the water at a distance along the gutter and an offset from the curb.
func sample_course(distance: float, offset: float) -> FlowSample:
	var result: FlowSample = FlowSample.new()
	result.distance = distance
	result.offset = offset

	var low_line_y: float = street.position_at(distance).y
	var deepest: float = channel_depth()
	var ground: float = street.profile_height(offset)
	var still_depth: float = deepest - ground
	result.ground_y = low_line_y + ground
	result.surface_y = low_line_y + deepest
	if still_depth <= 0.0:
		return result

	result.wave_height = _wave_size(still_depth)
	result.surface_y += result.wave_height * _wave_shape(distance, offset)
	result.depth = maxf(result.surface_y - result.ground_y, 0.0)

	var depth_ratio: float = clampf(still_depth / deepest, 0.0, 1.0)
	var speed: float = channel_speed() * pow(depth_ratio, tuning.depth_speed_exponent)
	var pull: float = clampf(
		(tuning.channel_offset - offset) * tuning.channel_pull,
		-tuning.channel_pull_limit,
		tuning.channel_pull_limit,
	)
	var sideways: float = speed * (pull + tuning.turbulence * _swirl(distance, offset))
	result.velocity = street.tangent_at(distance) * speed + street.road_dir_at(distance) * sideways
	return result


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


func _on_storm_intensity_changed(intensity: float) -> void:
	_storm = intensity
