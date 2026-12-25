class_name Hydrant
extends Node3D
## A fire hydrant on the sidewalk with a cap that does not hold. Partway
## through the storm it lets go, and a jet of water arcs over the curb into
## the gutter for a while: a lot of water, coming in sideways, that shoves
## whatever is passing out toward the road and floods the gutter below. A
## click on the hydrant opens or shuts it.

const RED: Color = Color(0.5, 0.07, 0.05)
const CAP: Color = Color(0.78, 0.76, 0.7)
const JET: Color = Color(0.88, 0.92, 0.95, 0.7)
const JET_PIECES: int = 10
## How high up the hydrant the nozzle is.
const NOZZLE_HEIGHT: float = 0.42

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
var _spray: CPUParticles3D = null
## Where the nozzle is on the course: distance, offset, and height above the gutter there.
var _nozzle: Vector3 = Vector3.ZERO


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
	storm.ended.connect(func() -> void: _has_burst = false)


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
	flow.disturb(lands, patch, rate, Vector2(0.0, speed * 0.6), tuning.hydrant_shove * _gush)


func _process(_delta: float) -> void:
	_jet.visible = _gush > 0.02
	_spray.emitting = _gush > 0.3
	if not _jet.visible:
		return
	var speed: float = tuning.hydrant_jet_speed * _gush
	var start: Vector3 = Vector3(0.12, NOZZLE_HEIGHT, 0.0)
	var fall: float = _nozzle.z - street.profile_height(_landing_offset(speed))
	var time: float = sqrt(2.0 * maxf(fall, 0.05) / 9.81)
	# The jet's mesh is one falling arc of unit reach and unit drop.
	_jet.position = start
	_jet.scale = Vector3(speed * time, fall, 1.0)
	_spray.position = start + Vector3(speed * time, -fall + 0.02, 0.0)


## Opens the hydrant for this many seconds.
func open(seconds: float) -> void:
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
	var red: StandardMaterial3D = StandardMaterial3D.new()
	red.albedo_color = RED
	red.roughness = 0.45
	var pale: StandardMaterial3D = StandardMaterial3D.new()
	pale.albedo_color = CAP
	pale.roughness = 0.35
	pale.metallic = 0.6
	_add_round(0.085, 0.085, 0.5, Vector3(0.0, 0.25, 0.0), Basis.IDENTITY, red)
	_add_round(0.11, 0.11, 0.03, Vector3(0.0, 0.015, 0.0), Basis.IDENTITY, red)
	_add_round(0.1, 0.1, 0.025, Vector3(0.0, 0.5, 0.0), Basis.IDENTITY, red)
	var dome: SphereMesh = SphereMesh.new()
	dome.radius = 0.09
	dome.height = 0.14
	dome.is_hemisphere = true
	dome.material = red
	var top: MeshInstance3D = MeshInstance3D.new()
	top.mesh = dome
	top.position = Vector3(0.0, 0.51, 0.0)
	add_child(top)
	_add_round(0.02, 0.02, 0.04, Vector3(0.0, 0.6, 0.0), Basis.IDENTITY, pale)
	# The nozzle that faces the road, and one on each side.
	var sideways: Basis = Basis(Vector3.BACK, PI * 0.5)
	_add_round(0.045, 0.05, 0.07, Vector3(0.105, NOZZLE_HEIGHT, 0.0), sideways, pale)
	var lengthways: Basis = Basis(Vector3.RIGHT, PI * 0.5)
	_add_round(0.035, 0.04, 0.06, Vector3(0.0, NOZZLE_HEIGHT, 0.1), lengthways, pale)
	_add_round(0.035, 0.04, 0.06, Vector3(0.0, NOZZLE_HEIGHT, -0.1), lengthways, pale)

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

	# One falling arc, a unit out and a unit down, that fans out and breaks
	# up as it falls. It is stretched to fit the jet each frame.
	var arc: SurfaceTool = SurfaceTool.new()
	arc.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for piece: int in JET_PIECES + 1:
		var along: float = float(piece) / float(JET_PIECES)
		var half: float = 0.022 + 0.07 * along
		arc.set_normal(Vector3.UP)
		arc.add_vertex(Vector3(along, -along * along, half))
		arc.set_normal(Vector3.UP)
		arc.add_vertex(Vector3(along, -along * along, -half))
	var flat: ArrayMesh = arc.commit()
	# And the same arc on edge, so the jet has body from every side.
	arc.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for piece: int in JET_PIECES + 1:
		var along: float = float(piece) / float(JET_PIECES)
		var half: float = 0.03 + 0.05 * along
		arc.set_normal(Vector3.BACK)
		arc.add_vertex(Vector3(along, -along * along + half, 0.0))
		arc.set_normal(Vector3.BACK)
		arc.add_vertex(Vector3(along, -along * along - half, 0.0))
	_jet = MeshInstance3D.new()
	_jet.mesh = arc.commit(flat)
	var water: StandardMaterial3D = StandardMaterial3D.new()
	water.albedo_color = JET
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.cull_mode = BaseMaterial3D.CULL_DISABLED
	water.roughness = 0.1
	_jet.material_override = water
	_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_jet.visible = false
	add_child(_jet)

	_spray = CPUParticles3D.new()
	_spray.amount = 90
	_spray.lifetime = 0.45
	_spray.emitting = false
	_spray.direction = Vector3(0.5, 1.0, 0.0)
	_spray.spread = 55.0
	_spray.initial_velocity_min = 0.6
	_spray.initial_velocity_max = 1.6
	_spray.gravity = Vector3(0.0, -9.8, 0.0)
	var drop: SphereMesh = SphereMesh.new()
	drop.radius = 0.006
	drop.height = 0.012
	drop.radial_segments = 6
	drop.rings = 3
	var wet: StandardMaterial3D = StandardMaterial3D.new()
	wet.albedo_color = Color(0.92, 0.97, 1.0, 0.8)
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = wet
	_spray.mesh = drop
	add_child(_spray)


func _add_round(top: float, bottom: float, height: float, at: Vector3, turned: Basis, look: Material) -> void:
	var round_mesh: CylinderMesh = CylinderMesh.new()
	round_mesh.top_radius = top
	round_mesh.bottom_radius = bottom
	round_mesh.height = height
	round_mesh.radial_segments = 20
	round_mesh.material = look
	var piece: MeshInstance3D = MeshInstance3D.new()
	piece.mesh = round_mesh
	piece.transform = Transform3D(turned, at)
	add_child(piece)
