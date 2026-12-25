class_name Inflow
extends FlowObstacle
## Water joining the gutter from the curb side. A garden hose somebody left
## running gives the same small stream whatever the weather, so it matters
## most when the rain has nearly stopped. A pipe through the curb carries
## roof water, so it gushes in a downpour and drips in a drizzle. Both make
## the gutter deeper and faster from there on down, and both shove whatever
## floats past out toward the road.

enum Kind { HOSE, CURB_PIPE }

const HOSE_GREEN: Color = Color(0.2, 0.75, 0.3)
const BRASS: Color = Color(0.85, 0.65, 0.2)
const PIPE_DARK: Color = Color(0.02, 0.02, 0.03)
const WATER: Color = Color(0.45, 0.62, 0.72, 0.65)

@export var kind: Kind = Kind.HOSE
@export var storm: Storm

## How hard the water is coming out, from 0 to 1.
var _gush: float = -1.0
var _stream: MeshInstance3D = null
## Where the water leaves the hose or pipe, in this node's own space.
var _mouth: Vector3 = Vector3.ZERO


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var along: Vector3 = street.tangent_at(distance())
	var across: Vector3 = street.road_dir_at(distance())
	# Local X runs out across the gutter, local Z points upstream.
	global_transform = Transform3D(Basis(across, Vector3.UP, -along), street.to_world(distance(), 0.0))
	if kind == Kind.HOSE:
		_build_hose()
	else:
		_build_pipe()
	_stream = MeshInstance3D.new()
	var water: BoxMesh = BoxMesh.new()
	water.size = Vector3.ONE
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = WATER
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	water.material = look
	_stream.mesh = water
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stream)
	_set_gush(_strength())


func _process(_delta: float) -> void:
	var strength: float = _strength()
	if absf(strength - _gush) > 0.04:
		_set_gush(strength)
		flow_changed.emit(self)


func distance() -> float:
	return tuning.hose_distance if kind == Kind.HOSE else tuning.pipe_distance


func reach_upstream() -> float:
	return 0.5


func reach_downstream() -> float:
	return 1.2


func inflow(storm_strength: float) -> float:
	if kind == Kind.HOSE:
		return tuning.hose_depth
	return tuning.pipe_depth * storm_strength


func inflow_mix() -> float:
	return 0.8


func shape_flow(along: float, offset: float, cell: FlowCell) -> void:
	# Where the stream lands it churns the water and shoves it out from the curb.
	var landing: float = (
		bump(along, 0.2, 0.55) * (1.0 - ramp(offset, 0.2, 0.2 + tuning.inflow_throw)) * maxf(_gush, 0.0)
	)
	cell.roughness += tuning.inflow_roughness * landing
	cell.side_push += tuning.inflow_push * landing


func _strength() -> float:
	if kind == Kind.HOSE or storm == null:
		return 1.0
	return storm.intensity


func _set_gush(strength: float) -> void:
	_gush = strength
	_stream.visible = strength > 0.05
	# A slab of falling water from the mouth to where it lands in the gutter.
	var throw: float = tuning.inflow_throw * (0.35 if kind == Kind.HOSE else lerpf(0.3, 1.0, strength))
	var landing: Vector3 = Vector3(_mouth.x + throw, 0.0, _mouth.z)
	var fall: Vector3 = landing - _mouth
	var length: float = fall.length()
	var down: Vector3 = fall / length
	var side: Vector3 = Vector3.BACK
	var thickness: float = 0.022 if kind == Kind.HOSE else lerpf(0.02, 0.05, strength)
	_stream.transform = Transform3D(
		Basis(down.cross(side).normalized() * thickness, down * length, side * thickness * 1.2),
		(_mouth + landing) * 0.5,
	)


## A green hose trailing in from the lawn, across the sidewalk and over the curb.
func _build_hose() -> void:
	var top: float = tuning.curb_height + 0.025
	var route: Array[Vector3] = [
		Vector3(-tuning.sidewalk_width - 1.6, top + 0.06, 0.9),
		Vector3(-tuning.sidewalk_width - 0.2, top, 0.2),
		Vector3(-1.0, top, 0.5),
		Vector3(-0.45, top, -0.1),
		Vector3(-0.02, top, 0.0),
		Vector3(0.09, top - 0.045, 0.0),
	]
	var rubber: StandardMaterial3D = StandardMaterial3D.new()
	rubber.albedo_color = HOSE_GREEN
	rubber.roughness = 0.4
	for index: int in route.size() - 1:
		_add_tube(route[index], route[index + 1], 0.02, rubber)
	var brass: StandardMaterial3D = StandardMaterial3D.new()
	brass.albedo_color = BRASS
	brass.roughness = 0.3
	brass.metallic = 0.6
	_mouth = route[route.size() - 1] + Vector3(0.035, -0.02, 0.0)
	_add_tube(route[route.size() - 1], _mouth, 0.026, brass)


## A round pipe mouth in the face of the curb.
func _build_pipe() -> void:
	var height: float = tuning.curb_height * 0.6
	var dark: StandardMaterial3D = StandardMaterial3D.new()
	dark.albedo_color = PIPE_DARK
	dark.roughness = 1.0
	var rim: StandardMaterial3D = StandardMaterial3D.new()
	rim.albedo_color = Color(0.3, 0.3, 0.34)
	rim.roughness = 0.5
	_add_tube(Vector3(-0.05, height, 0.0), Vector3(0.012, height, 0.0), 0.052, rim)
	_add_tube(Vector3(-0.04, height, 0.0), Vector3(0.016, height, 0.0), 0.04, dark)
	_mouth = Vector3(0.016, height, 0.0)


func _add_tube(from: Vector3, to: Vector3, radius: float, material: StandardMaterial3D) -> void:
	var tube: MeshInstance3D = MeshInstance3D.new()
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = from.distance_to(to) + radius
	mesh.radial_segments = 6
	mesh.rings = 1
	mesh.material = material
	tube.mesh = mesh
	var up: Vector3 = (to - from).normalized()
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
	tube.transform = Transform3D(Basis(side, up, side.cross(up)), (from + to) * 0.5)
	add_child(tube)
