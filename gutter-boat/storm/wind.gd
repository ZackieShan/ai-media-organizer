class_name Wind
extends Node3D
## The wind along the street, as a field: it is not the same everywhere,
## nor at every height.
##
## A light wind blows all the time. It starts out down the street and slowly
## swings round. Gusts come over
## it from any quarter, and a strong one runs ahead of every squall. A gust is a front that crosses the street at its own
## speed, so it reaches one end of the block before the other, builds, and
## passes. The harder it storms the stronger and more often they come. On
## top of both the air is unsteady: flurries a couple of metres across are
## carried along on the wind.
##
## All of that is the wind at head height. Near the ground it is much
## weaker, by the law every wind over open ground follows (it grows with
## the logarithm of height). And the curb is a wall to it: wind off the
## sidewalk leaves a strip of slack air in the gutter behind the curb,
## and wind off the road piles up against the curb's face.
##
## The wind pushes on whatever stands up out of the water (see
## BuiltBoat._blow), drags on the water itself, leans the rain, sways the
## trees and the grass (Sway), flutters and lifts the leaves and litter
## on the water (Flutterer) and sends the dead leaves on the road
## skittering along the ground (BlownLeaves), so you can see it coming.

## The wind ahead of a squall has got here. The rain is right behind it.
signal squall_front

## The wind joins this group, so that anything in the street can ask it what the air is doing.
const GROUP: StringName = &"wind"
## At least this long between one squall front and the next, in seconds.
const FRONT_REST: float = 14.0
const LEAVES: int = 110
## A stretch of gutter the wind cannot get at, set by whatever covers it:
## where it starts and ends along the gutter, and how far out from the curb
## it reaches. All zero for none.
static var shelter: Vector3 = Vector3.ZERO

@export var tuning: Tuning
@export var flow: FlowField
@export var storm: Storm
@export var street: Street

## The wind at head height where the camera is looking, in metres a second.
var velocity: Vector3 = Vector3.ZERO
## The wind that blows all the time, under the gusts and flurries.
var prevailing: Vector3 = Vector3.ZERO

var _wait: float = 0.0
## How long since the last squall blew in.
var _since_front: float = 0.0
var _clock: float = 0.0
var field := RegattaWind.new()
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _flurries: FastNoiseLite = FastNoiseLite.new()
## The dead leaves on the road and the sidewalk. Null if the tuning resource asks for none.
var road_leaves: BlownLeaves = null

var _leaves: GPUParticles3D = null
var _leaf_flight: ParticleProcessMaterial = null


func _ready() -> void:
	add_to_group(GROUP)
	_random.seed = 77
	_wait = tuning.wind_first_wait
	_flurries.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_flurries.frequency = 1.0
	_flurries.seed = 5
	if street == null:
		street = flow.street
	flow.wind = self
	_build_leaves()
	if tuning.road_leaves > 0:
		# The dead leaves lying about the street, which this wind shifts.
		road_leaves = BlownLeaves.new()
		road_leaves.tuning = tuning
		road_leaves.flow = flow
		road_leaves.street = street
		road_leaves.storm = storm
		road_leaves.wind = self
		add_child(road_leaves)


func _exit_tree() -> void:
	if flow != null and flow.wind == self:
		flow.wind = null


func _physics_process(delta: float) -> void:
	_clock += delta
	_since_front += delta
	# The steady wind sets out blowing down the street, as wind between
	# two rows of houses mostly does, then swings slowly round the compass
	# and swells and slackens.
	var down: Vector3 = street.tangent_at(street.length * 0.5)
	var heading: float = atan2(down.z, down.x) + _flurries.get_noise_1d(_clock * 0.011) * TAU * 1.5
	var swell: float = 1.0 + 0.5 * _flurries.get_noise_1d(_clock * 0.05 + 40.0)
	field.steady = Vector3(cos(heading), 0.0, sin(heading)) * _storm_speed() * tuning.wind_steady * swell
	prevailing = field.steady
	field.gustiness = tuning.wind_gustiness
	field.flurry_size = tuning.wind_flurry_size
	var passing := field.remaining > 0.0
	field.advance(delta)
	if passing:
		if field.remaining <= 0.0:
			var gap: float = lerpf(tuning.wind_gap_drizzle, tuning.wind_gap_downpour, storm.intensity)
			_wait = gap * _random.randf_range(0.6, 1.4)
	else:
		_wait -= delta
		if _since_front > FRONT_REST and storm.coming(tuning.wind_lead) - storm.intensity > tuning.wind_front_rise:
			# A squall is nearly here. Its front blows the way the weather is going.
			_since_front = 0.0
			gust(atan2(prevailing.z, prevailing.x) + _random.randf_range(-0.4, 0.4), 1.25)
			squall_front.emit()
		elif _wait <= 0.0:
			gust(_random.randf() * TAU, _random.randf_range(0.7, 1.15))
	velocity = overhead(_focus())
	flow.gust = velocity


## Starts a gust blowing toward [param heading] (radians round the
## compass), at [param share] of what the storm can manage right now. Its
## front crosses the boat's initial position, independent of camera motion.
func gust(heading: float, share: float = 1.0) -> void:
	var speed := _storm_speed() * share
	if speed <= 0.0:
		return
	var boat := get_tree().get_first_node_in_group(&"player_boat") as Node3D
	var target := boat.global_position if is_instance_valid(boat) else street.to_world(street.length * 0.5, 0.3)
	field.gust(target, Vector3(cos(heading), 0.0, sin(heading)) * speed,
			_random.randf_range(tuning.wind_gust_min, tuning.wind_gust_max))


## The wind at head height above a spot, before the ground has its say.
func overhead(spot: Vector3) -> Vector3:
	return field.overhead(spot)


## The wind at a spot: [param distance] along the gutter, [param offset]
## out from the curb, [param height] above the ground or the water there.
func at(spot: Vector3, distance: float, offset: float, height: float) -> Vector3:
	return exposed(spot, distance, offset, height, street.road_dir_at(distance)) * low_down(height)


## Head-height wind with local shelter evaluated at the receiver height.
## The water solver converts this to the reference height for surface drag.
func exposed(spot: Vector3, distance: float, offset: float, height: float, outward: Vector3) -> Vector3:
	var blowing := overhead(spot)
	if covered(distance, offset):
		var along := outward.cross(Vector3.UP)
		return along * blowing.dot(along) * 0.15
	var across := blowing.dot(outward)
	var kept := crosswind_factor(tuning, across, offset, height)
	return blowing + outward * across * (kept - 1.0)


## Boats and water share the same crosswind attenuation. A shallow
## valley has no upright curb. In a stream account for both banks,
## with the effective bank crest halfway up each sloping flank.
static func crosswind_factor(settings: Tuning, across: float, offset: float, height: float) -> float:
	if settings.stream_bed:
		var run := settings.bank_run * 0.5
		var near := RegattaWind.shelter_factor(across, offset + run, height,
				settings.curb_height, settings.wind_lee_reach, settings.wind_lee_left)
		var far := RegattaWind.shelter_factor(-across, settings.pan_width + run - offset, height,
				settings.far_bank_height, settings.wind_lee_reach, settings.wind_lee_left)
		return minf(near, far)
	var wall := settings.curb_height
	if settings.ending == "grate":
		wall = maxf(0.0, wall - settings.curb_fillet_height)
	return RegattaWind.shelter_factor(across, offset, height, wall, settings.wind_lee_reach, settings.wind_lee_left)


static func covered(distance: float, offset: float) -> bool:
	return distance > shelter.x and distance < shelter.y and offset < shelter.z


## The air at a spot, with the kid's breath as well as the wind: what a
## leaf lying there feels.
func air_at(spot: Vector3, distance: float, offset: float, height: float) -> Vector3:
	return at(spot, distance, offset, height) + flow.breath_at(spot)


## How much of the wind at head height is left at [param height] above the
## ground: the logarithmic law of the wind over rough ground.
func low_down(height: float) -> float:
	return minf(RegattaWind.height_factor(height, tuning.wind_roughness), 1.3)


func _storm_speed() -> float:
	# The cold air that falls out of a squall runs ahead of its rain, so the
	# wind picks up first. That is the warning.
	var strength: float = maxf(storm.intensity, storm.coming(tuning.wind_lead))
	return lerpf(tuning.wind_speed_drizzle, tuning.wind_speed_downpour, strength) * storm.wind_share()


## Where the camera is looking, on the ground: the spot [member velocity] is the wind at.
func focus() -> Vector3:
	return _focus()


func _focus() -> Vector3:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return street.to_world(street.length * 0.5, 0.3)
	var ahead: Vector3 = -camera.global_basis.z
	ahead.y = 0.0
	return camera.global_position + ahead.normalized() * 1.2


func _process(delta: float) -> void:
	var speed: float = velocity.length()
	# The trees, the hedge and the grass lean to the same wind, and the gust
	# crossing the street reaches them one after another.
	Sway.blow(tuning, field.steady, field.peak, field.front, field.spread, speed, delta)
	_leaves.emitting = speed > tuning.wind_leaves_from
	var storm_rain: Node = storm.get_node_or_null(^"Rain")
	if storm_rain != null and storm_rain.has_method(&"lean"):
		storm_rain.call(&"lean", velocity)
	if speed <= tuning.wind_leaves_from:
		return
	# The harder it blows, the more leaves are in the air.
	_leaves.amount_ratio = clampf(speed / maxf(tuning.wind_speed_downpour, 0.1), 0.12, 1.0)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	# Leaves come in from upwind of where the camera is looking.
	var ahead: Vector3 = -camera.global_basis.z
	ahead.y = 0.0
	var middle: Vector3 = camera.global_position + ahead.normalized() * 1.2
	var ground: FlowSample = flow.sample(middle)
	middle.y = maxf(ground.surface_y, ground.ground_y) + 0.06
	_leaves.global_position = middle - velocity.normalized() * 2.2 + Vector3.UP * 0.3
	_leaf_flight.direction = velocity.normalized() + Vector3.UP * 0.1
	# Some scud along the ground, where the wind is weak, and some are
	# picked right up and go nearly as fast as the wind itself.
	_leaf_flight.initial_velocity_min = speed * 0.3
	_leaf_flight.initial_velocity_max = speed * 0.85


func _build_leaves() -> void:
	_leaves = GPUParticles3D.new()
	_leaves.top_level = true
	_leaves.amount = LEAVES
	_leaves.lifetime = 2.4
	_leaves.emitting = false
	_leaves.local_coords = false
	_leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_leaves.visibility_aabb = AABB(Vector3(-25.0, -3.0, -25.0), Vector3(50.0, 9.0, 50.0))
	_leaf_flight = ParticleProcessMaterial.new()
	_leaf_flight.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_leaf_flight.emission_box_extents = Vector3(1.8, 0.32, 1.8)
	_leaf_flight.spread = 16.0
	_leaf_flight.gravity = Vector3(0.0, -0.5, 0.0)
	_leaf_flight.angular_velocity_min = -540.0
	_leaf_flight.angular_velocity_max = 540.0
	_leaf_flight.particle_flag_rotate_y = true
	_leaf_flight.scale_min = 0.6
	_leaf_flight.scale_max = 1.4
	# They flutter: the air near the ground is never steady.
	_leaf_flight.turbulence_enabled = true
	_leaf_flight.turbulence_noise_strength = 0.6
	_leaf_flight.turbulence_noise_scale = 2.5
	_leaf_flight.turbulence_influence_min = 0.05
	_leaf_flight.turbulence_influence_max = 0.2
	var shades: Gradient = Gradient.new()
	shades.set_color(0, Color(0.3, 0.1, 0.02))
	shades.set_color(1, Color(0.2, 0.11, 0.03))
	var ramp: GradientTexture1D = GradientTexture1D.new()
	ramp.gradient = shades
	_leaf_flight.color_initial_ramp = ramp
	_leaves.process_material = _leaf_flight
	# The same leaf that lies on the road, so one in the air is one of those picked up.
	var leaf: ArrayMesh = BlownLeaves.leaf_shape(tuning.wind_leaf_size, true)
	leaf.surface_set_material(0, PartLook.leaves_look())
	_leaves.draw_pass_1 = leaf
	add_child(_leaves)
