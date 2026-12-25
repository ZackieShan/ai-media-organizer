class_name Wind
extends Node3D
## Gusts of wind along the street. Between gusts the air is still. A gust
## comes from any quarter, builds, holds and dies away, and is stronger and
## more often the harder it storms. It pushes on whatever stands up out of
## the water, so a boat with a sail feels it most. It leans the rain and
## sends leaves skittering along the ground so you can see it coming.

const LEAVES: int = 26

@export var tuning: Tuning
@export var flow: FlowField
@export var storm: Storm

## The wind right now, in metres a second.
var velocity: Vector3 = Vector3.ZERO

var _wait: float = 0.0
var _length: float = 0.0
var _age: float = 0.0
var _peak: Vector3 = Vector3.ZERO
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _leaves: CPUParticles3D = null


func _ready() -> void:
	_random.seed = 77
	_wait = tuning.wind_first_wait
	_build_leaves()


func _physics_process(delta: float) -> void:
	if _length > 0.0:
		_age += delta
		# Builds fast, dies away slowly.
		var through: float = _age / _length
		var swell: float = smoothstep(0.0, 0.25, through) * (1.0 - smoothstep(0.55, 1.0, through))
		velocity = _peak * swell
		if _age >= _length:
			_length = 0.0
			velocity = Vector3.ZERO
			var gap: float = lerpf(tuning.wind_gap_drizzle, tuning.wind_gap_downpour, storm.intensity)
			_wait = gap * _random.randf_range(0.6, 1.4)
	else:
		_wait -= delta
		if _wait <= 0.0:
			gust(_random.randf() * TAU, _random.randf_range(0.7, 1.15))
	flow.gust = velocity


## Starts a gust blowing toward [param heading] (radians round the
## compass), at [param share] of what the storm can manage right now.
func gust(heading: float, share: float = 1.0) -> void:
	var speed: float = lerpf(tuning.wind_speed_drizzle, tuning.wind_speed_downpour, storm.intensity) * share
	_peak = Vector3(cos(heading), 0.0, sin(heading)) * speed
	_length = _random.randf_range(tuning.wind_gust_min, tuning.wind_gust_max)
	_age = 0.0


func _process(_delta: float) -> void:
	var speed: float = velocity.length()
	_leaves.emitting = speed > 0.4
	var storm_rain: Node = storm.get_node_or_null(^"Rain")
	if storm_rain != null and storm_rain.has_method(&"lean"):
		storm_rain.call(&"lean", velocity)
	if speed <= 0.4:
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
	_leaves.initial_velocity_min = speed * 0.7
	_leaves.initial_velocity_max = speed * 1.3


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
