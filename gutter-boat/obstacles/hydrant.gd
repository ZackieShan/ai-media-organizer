class_name Hydrant
extends Node3D
## A fire hydrant on the sidewalk with a cap that does not hold. Partway
## through the storm it lets go, and a jet of water arcs over the curb into
## the gutter for a while: a lot of water, coming in sideways, that shoves
## whatever is passing out toward the road and floods the gutter below. A
## click on the hydrant opens or shuts it.
##
## What you see is what the water is doing. The jet follows the path the
## water takes at the speed it leaves the nozzle, tears itself into ropes
## and drops on the way, and where it lands it throws up a crown of drops
## and a cloud of mist that blows away on the wind.

const JET_LOOK: Shader = preload("res://obstacles/hydrant_jet.gdshader")
## How high up the hydrant the nozzle is.
const NOZZLE_HEIGHT: float = 0.42

## The cap has blown off.
signal burst

@export var tuning: Tuning
@export var street: Street
@export var flow: FlowField
@export var storm: Storm

## True while water is coming out.
var is_open: bool = false

## How hard it is coming out, from 0 to 1. It takes a moment to build.
var _gush: float = 0.0
var _open_for: float = 0.0
var _has_burst: bool = false
var _jet: MeshInstance3D = null
var _jet_look: ShaderMaterial = null
## Drops torn off the jet on its way, drops thrown up where it lands, mist
## at the nozzle and mist where it lands.
var _shed: GPUParticles3D = null
var _crown: GPUParticles3D = null
var _haze: GPUParticles3D = null
var _cloud: GPUParticles3D = null
## Where the nozzle is on the course: distance, offset, and height above the gutter there.
var _nozzle: Vector3 = Vector3.ZERO
## The jet as it strikes whatever is floating where it lands.
var _fall: Fall = Fall.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var along: Vector3 = street.tangent_at(tuning.hydrant_distance)
	var across: Vector3 = street.road_dir_at(tuning.hydrant_distance)
	var offset: float = -tuning.hydrant_setback
	# Local X points out at the road, local Z upstream.
	global_transform = Transform3D(
		Basis(across, Vector3.UP, -along),
		street.to_world(tuning.hydrant_distance, offset, street.profile_height(offset)),
	)
	_nozzle = Vector3(tuning.hydrant_distance, offset + 0.12, street.profile_height(offset) + NOZZLE_HEIGHT)
	_build()
	_fall.strength = 0.0
	flow.add_fall(_fall)
	storm.ended.connect(func() -> void: _has_burst = false)


func _exit_tree() -> void:
	flow.remove_fall(_fall)


func _physics_process(delta: float) -> void:
	# It lets go by itself once, partway through each storm.
	if not _has_burst and storm.auto and storm.elapsed >= tuning.storm_length * tuning.hydrant_burst_at:
		_has_burst = true
		open(tuning.hydrant_burst_length)
	if storm.elapsed < tuning.storm_length * tuning.hydrant_burst_at * 0.5:
		_has_burst = false
	if is_open:
		_open_for -= delta
		if _open_for <= 0.0:
			is_open = false
	_gush = move_toward(_gush, 1.0 if is_open else 0.0, delta / 0.7)
	if _gush <= 0.01:
		_fall.strength = 0.0
		return
	# The water leaves the nozzle level and falls to the gutter.
	var speed: float = tuning.hydrant_jet_speed * _gush
	var fall: float = _nozzle.z - street.profile_height(_landing_offset(speed))
	var throw: float = speed * sqrt(2.0 * maxf(fall, 0.05) / 9.81)
	var lands: Vector2 = Vector2(_nozzle.x, _nozzle.y + throw)
	var patch: Vector2 = Vector2(0.16, 0.2)
	# A disturbance is strongest in the middle and fades to its edge, so the
	# whole patch takes a third of what its middle does.
	var rate: float = tuning.hydrant_flow * 0.001 * _gush * 3.0 / (PI * patch.x * patch.y)
	var strike: float = sqrt(2.0 * 9.81 * maxf(fall, 0.05))
	flow.disturb(lands, patch, rate, Vector2(0.0, speed), tuning.hydrant_shove * _gush, strike * tuning.fall_spread)
	# And it strikes whatever is floating there.
	_fall.centre = lands
	_fall.reach = patch
	_fall.flow = tuning.hydrant_flow * 0.001
	_fall.velocity = street.road_dir_at(_nozzle.x) * speed + Vector3.DOWN * strike
	_fall.strength = _gush


func _process(_delta: float) -> void:
	_jet.visible = _gush > 0.02
	var running: bool = _gush > 0.15
	for spray: GPUParticles3D in [_shed, _crown, _haze, _cloud]:
		spray.emitting = running
		spray.amount_ratio = clampf(_gush, 0.05, 1.0)
	if not _jet.visible:
		return
	var speed: float = tuning.hydrant_jet_speed * _gush
	var start: Vector3 = Vector3(0.12, NOZZLE_HEIGHT, 0.0)
	var fall: float = _nozzle.z - street.profile_height(_landing_offset(speed))
	var time: float = sqrt(2.0 * maxf(fall, 0.05) / 9.81)
	var reach: float = speed * time
	_jet.position = start
	_jet_look.set_shader_parameter(&"reach", reach)
	_jet_look.set_shader_parameter(&"drop", fall)
	_jet_look.set_shader_parameter(&"speed", speed)
	_jet_look.set_shader_parameter(&"gush", clampf(_gush * 1.5, 0.0, 1.0))
	# Drops leave with the jet and at its speed, so they keep it company.
	var shed: ParticleProcessMaterial = Spray.flight(_shed)
	shed.initial_velocity_min = speed * 0.8
	shed.initial_velocity_max = speed * 1.1
	var lands: Vector3 = start + Vector3(reach, -fall + 0.02, 0.0)
	_crown.position = lands
	_cloud.position = lands + Vector3(0.0, 0.08, 0.0)
	var crown: ParticleProcessMaterial = Spray.flight(_crown)
	crown.initial_velocity_min = speed * 0.2
	crown.initial_velocity_max = speed * 0.55
	var air: Vector3 = flow.air_velocity(_cloud.global_position + Vector3.UP * 0.2)
	Spray.blow(_cloud, air)
	Spray.blow(_haze, air)


## Opens the hydrant for this many seconds.
func open(seconds: float) -> void:
	if not is_open:
		burst.emit()
	is_open = true
	_open_for = seconds


## A click: open it if it is shut, shut it if it is open.
func poke(_at: Vector3) -> void:
	if is_open:
		is_open = false
	else:
		open(tuning.hydrant_burst_length)


func _landing_offset(speed: float) -> float:
	return _nozzle.y + speed * 0.33


func _build() -> void:
	# Modelled in Blender, with its big nozzle toward the road (+X).
	add_child(Props.instance(&"hydrant"))

	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1 | Kid.TOUCHABLE_LAYER
	var barrel: CylinderShape3D = CylinderShape3D.new()
	barrel.radius = 0.11
	barrel.height = 0.62
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = barrel
	shape.position = Vector3(0.0, 0.31, 0.0)
	body.add_child(shape)
	add_child(body)

	# A plain tube, which the jet's shader bends along the water's path.
	var tube: CylinderMesh = CylinderMesh.new()
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.radial_segments = 20
	tube.rings = 28
	tube.cap_top = false
	tube.cap_bottom = false
	_jet_look = ShaderMaterial.new()
	_jet_look.shader = JET_LOOK
	_jet_look.set_shader_parameter(&"grain", Spray.grain())
	_jet = MeshInstance3D.new()
	_jet.mesh = tube
	_jet.material_override = _jet_look
	_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_jet.custom_aabb = AABB(Vector3(-0.5, -2.0, -1.0), Vector3(5.0, 3.0, 2.0))
	_jet.visible = false
	add_child(_jet)

	var nozzle: Vector3 = Vector3(0.12, NOZZLE_HEIGHT, 0.0)
	# Drops torn off the jet as it goes.
	_shed = Spray.drops(600, 0.5, 0.006)
	_shed.position = nozzle
	var shed: ParticleProcessMaterial = Spray.flight(_shed)
	shed.direction = Vector3.RIGHT
	shed.spread = 7.0
	shed.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	shed.emission_sphere_radius = 0.025
	add_child(_shed)
	# A crown of drops thrown up and outward where it lands.
	_crown = Spray.drops(700, 0.5, 0.006)
	var crown: ParticleProcessMaterial = Spray.flight(_crown)
	crown.direction = Vector3(0.55, 1.0, 0.0)
	crown.spread = 50.0
	crown.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	crown.emission_box_extents = Vector3(0.08, 0.01, 0.1)
	add_child(_crown)
	# Mist: a little at the nozzle, a lot where the jet lands.
	_haze = Spray.mist(24, 1.1, 0.08, 4.0, 0.22)
	_haze.position = nozzle + Vector3(0.1, 0.0, 0.0)
	var haze: ParticleProcessMaterial = Spray.flight(_haze)
	haze.direction = Vector3(1.0, 0.2, 0.0)
	haze.spread = 35.0
	haze.initial_velocity_min = 0.3
	haze.initial_velocity_max = 1.2
	add_child(_haze)
	_cloud = Spray.mist(70, 1.9, 0.14, 4.5, 0.3)
	var cloud: ParticleProcessMaterial = Spray.flight(_cloud)
	cloud.direction = Vector3(0.4, 1.0, 0.0)
	cloud.spread = 65.0
	cloud.initial_velocity_min = 0.4
	cloud.initial_velocity_max = 1.6
	cloud.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	cloud.emission_box_extents = Vector3(0.12, 0.03, 0.14)
	add_child(_cloud)
