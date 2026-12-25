class_name Wind
extends Node3D
## The wind along the street, as a field: it is not the same everywhere,
## nor at every height.
##
## A light wind blows all the time. It starts out down the street and slowly
## swings round. Gusts come over
## it from any quarter. A gust is a front that crosses the street at its own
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
## BuiltBoat._blow), drags on the water itself, leans the rain and sends
## leaves skittering along the ground so you can see it coming.

const LEAVES: int = 26
## Height the wind speeds in the tuning resource are given at.
const HEAD_HEIGHT: float = 2.0
## What the flurry noise has to be multiplied by to give it a spread of one.
const FLURRY_GAIN: float = 3.4

@export var tuning: Tuning
@export var flow: FlowField
@export var storm: Storm
@export var street: Street

## The wind at head height where the camera is looking, in metres a second.
var velocity: Vector3 = Vector3.ZERO
## The wind that blows all the time, under the gusts and flurries.
var prevailing: Vector3 = Vector3.ZERO

var _wait: float = 0.0
var _clock: float = 0.0
## The gust passing now: its wind at the peak, where its middle is, how
## long it is from front to back (one spread), and how long it has left.
var _peak: Vector3 = Vector3.ZERO
var _front: Vector3 = Vector3.ZERO
var _spread: float = 1.0
var _left: float = 0.0
var _steady: Vector3 = Vector3.ZERO
## How far the flurries have been carried so far.
var _carried: Vector3 = Vector3.ZERO
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _flurries: FastNoiseLite = FastNoiseLite.new()
var _leaves: CPUParticles3D = null


func _ready() -> void:
	_random.seed = 77
	_wait = tuning.wind_first_wait
	_flurries.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_flurries.frequency = 1.0
	_flurries.seed = 5
	if street == null:
		street = flow.street
	flow.wind = self
	_build_leaves()


func _exit_tree() -> void:
	if flow != null and flow.wind == self:
		flow.wind = null


func _physics_process(delta: float) -> void:
	_clock += delta
	# The steady wind sets out blowing down the street, as wind between
	# two rows of houses mostly does, then swings slowly round the compass
	# and swells and slackens.
	var down: Vector3 = street.tangent_at(street.length * 0.5)
	var heading: float = atan2(down.z, down.x) + _flurries.get_noise_1d(_clock * 0.011) * TAU * 1.5
	var swell: float = 1.0 + 0.5 * _flurries.get_noise_1d(_clock * 0.05 + 40.0)
	_steady = Vector3(cos(heading), 0.0, sin(heading)) * _storm_speed() * tuning.wind_steady * swell
	prevailing = _steady
	if _left > 0.0:
		_left -= delta
		_front += _peak * delta
		if _left <= 0.0:
			_peak = Vector3.ZERO
			var gap: float = lerpf(tuning.wind_gap_drizzle, tuning.wind_gap_downpour, storm.intensity)
			_wait = gap * _random.randf_range(0.6, 1.4)
	else:
		_wait -= delta
		if _wait <= 0.0:
			gust(_random.randf() * TAU, _random.randf_range(0.7, 1.15))
	velocity = overhead(_focus())
	_carried += velocity * delta
	flow.gust = velocity


## Starts a gust blowing toward [param heading] (radians round the
## compass), at [param share] of what the storm can manage right now. Its
## front starts upwind of where the camera is looking and sweeps across.
func gust(heading: float, share: float = 1.0) -> void:
	var speed: float = maxf(_storm_speed() * share, 0.1)
	var passing: float = _random.randf_range(tuning.wind_gust_min, tuning.wind_gust_max)
	_peak = Vector3(cos(heading), 0.0, sin(heading)) * speed
	# From first breath to last is about five spreads of the front.
	_spread = speed * passing / 5.0
	_front = _focus() - _peak.normalized() * _spread * 2.5
	_left = passing


## The wind at head height above a spot, before the ground has its say.
func overhead(spot: Vector3) -> Vector3:
	var blowing: Vector3 = _steady
	if _left > 0.0:
		var behind: float = (spot - _front).dot(_peak.normalized()) / _spread
		blowing += _peak * exp(-0.5 * behind * behind)
	var speed: float = blowing.length()
	if speed > 0.01 and tuning.wind_gustiness > 0.0:
		var where: Vector3 = (spot - _carried) / tuning.wind_flurry_size
		var flurry: float = speed * tuning.wind_gustiness * FLURRY_GAIN
		blowing.x += flurry * _flurries.get_noise_3d(where.x, where.z, _clock * 0.35)
		blowing.z += flurry * _flurries.get_noise_3d(where.x + 71.3, where.z - 19.7, _clock * 0.35)
	return blowing


## The wind at a spot: [param distance] along the gutter, [param offset]
## out from the curb, [param height] above the ground or the water there.
func at(spot: Vector3, distance: float, offset: float, height: float) -> Vector3:
	var blowing: Vector3 = overhead(spot) * low_down(height)
	# The curb. Only the wind across the street is stopped by it.
	var outward: Vector3 = street.road_dir_at(distance)
	var across: float = blowing.dot(outward)
	var curb: float = tuning.curb_height
	var kept: float = 1.0
	if offset > 0.0 and across > 0.0:
		# Blowing off the sidewalk: slack air behind the curb, deepest
		# against it and thinning out to nothing a few curb heights away.
		var reach: float = maxf(curb * tuning.wind_lee_reach, 0.001)
		var top: float = curb * (1.0 - offset / reach)
		var inside: float = 1.0 - smoothstep(top * 0.5, top + curb * 0.5, height)
		kept = lerpf(1.0, tuning.wind_lee_left, inside * (1.0 - smoothstep(reach * 0.6, reach, offset)))
	elif offset > 0.0 and across < 0.0:
		# Blowing onto the curb: the air piles up and stops against its face.
		var stopped: float = (1.0 - smoothstep(0.0, curb * 2.0, offset)) * (1.0 - smoothstep(curb * 0.7, curb * 1.5, height))
		kept = lerpf(1.0, tuning.wind_lee_left, stopped)
	return blowing + outward * across * (kept - 1.0)


## How much of the wind at head height is left at [param height] above the
## ground: the logarithmic law of the wind over rough ground.
func low_down(height: float) -> float:
	var rough: float = tuning.wind_roughness
	return clampf(log((maxf(height, 0.0) + rough) / rough) / log((HEAD_HEIGHT + rough) / rough), 0.0, 1.3)


func _storm_speed() -> float:
	return lerpf(tuning.wind_speed_drizzle, tuning.wind_speed_downpour, storm.intensity)


func _focus() -> Vector3:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return street.to_world(street.length * 0.5, 0.3)
	var ahead: Vector3 = -camera.global_basis.z
	ahead.y = 0.0
	return camera.global_position + ahead.normalized() * 1.2


func _process(_delta: float) -> void:
	var speed: float = velocity.length()
	_leaves.emitting = speed > 1.5
	var storm_rain: Node = storm.get_node_or_null(^"Rain")
	if storm_rain != null and storm_rain.has_method(&"lean"):
		storm_rain.call(&"lean", velocity)
	if speed <= 1.5:
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	# Leaves come in from upwind of where the camera is looking.
	var ahead: Vector3 = -camera.global_basis.z
	ahead.y = 0.0
	var middle: Vector3 = camera.global_position + ahead.normalized() * 1.2
	var ground: FlowSample = flow.sample(middle)
	middle.y = maxf(ground.surface_y, ground.ground_y) + 0.06
	_leaves.global_position = middle - velocity.normalized() * 1.4
	_leaves.direction = velocity.normalized() + Vector3.UP * 0.12
	# Leaves are down on the ground, where the wind is far weaker.
	_leaves.initial_velocity_min = speed * 0.3
	_leaves.initial_velocity_max = speed * 0.6


func _build_leaves() -> void:
	_leaves = CPUParticles3D.new()
	_leaves.top_level = true
	_leaves.amount = LEAVES
	_leaves.lifetime = 1.6
	_leaves.emitting = false
	_leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_leaves.emission_box_extents = Vector3(0.9, 0.05, 0.9)
	_leaves.spread = 14.0
	_leaves.gravity = Vector3(0.0, -0.6, 0.0)
	_leaves.angular_velocity_min = -540.0
	_leaves.angular_velocity_max = 540.0
	_leaves.particle_flag_rotate_y = true
	_leaves.scale_amount_min = 0.6
	_leaves.scale_amount_max = 1.4
	var leaf: QuadMesh = QuadMesh.new()
	leaf.size = Vector2(0.03, 0.018)
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = Color(0.62, 0.34, 0.1)
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.roughness = 0.9
	look.vertex_color_use_as_albedo = true
	leaf.material = look
	_leaves.mesh = leaf
	var shades: Gradient = Gradient.new()
	shades.set_color(0, Color(1.0, 0.85, 0.5))
	shades.set_color(1, Color(0.75, 1.0, 0.6))
	_leaves.color_initial_ramp = shades
	add_child(_leaves)
