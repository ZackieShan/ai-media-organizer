class_name Inflow
extends FlowObstacle
## Water joining the gutter from the curb side. A garden hose somebody left
## running gives the same small stream whatever the weather, so it matters
## most when the rain has nearly stopped. A pipe through the curb carries
## roof water, so it gushes in a downpour and drips in a drizzle. Both are
## real water poured into the gutter where the stream lands: it spreads,
## pushes out from the curb, and makes the gutter deeper from there on down.

enum Kind { HOSE, CURB_PIPE }

const HOSE_GREEN: Color = Color(0.08, 0.3, 0.12)
## A garden hose is about an inch across.
const HOSE_RADIUS: float = 0.012
const HOSE_SIDES: int = 12
const HOSE_STEPS: int = 10
const BRASS: Color = Color(0.7, 0.52, 0.2)
const PIPE_DARK: Color = Color(0.02, 0.02, 0.03)
const WATER: Color = Color(0.82, 0.9, 0.94, 0.55)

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
	# A round rope of water, one unit long and one across, stretched to fit.
	var water: CylinderMesh = CylinderMesh.new()
	water.top_radius = 0.5
	water.bottom_radius = 0.62
	water.height = 1.0
	water.radial_segments = 12
	water.rings = 1
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = WATER
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.roughness = 0.08
	water.material = look
	_stream.mesh = water
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stream)
	_set_gush(_strength())


func _process(_delta: float) -> void:
	var strength: float = _strength()
	if absf(strength - _gush) > 0.04:
		_set_gush(strength)


func distance() -> float:
	return tuning.hose_distance if kind == Kind.HOSE else tuning.pipe_distance


func reach_upstream() -> float:
	return 0.1


func reach_downstream() -> float:
	return 0.5


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	# The patch of gutter the stream lands on.
	var throw: float = tuning.inflow_throw * (0.35 if kind == Kind.HOSE else 1.0)
	if along < 0.05 or along > 0.25 or offset < 0.02 or offset > 0.02 + throw:
		return
	var area: float = 0.2 * throw
	if kind == Kind.HOSE:
		cell.source += tuning.hose_flow * 0.001 / area
		cell.push = Vector2(0.0, tuning.inflow_push * 0.4)
	else:
		cell.storm_source += tuning.pipe_flow * 0.001 / area
		cell.push = Vector2(0.0, tuning.inflow_push)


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
	var thickness: float = 0.014 if kind == Kind.HOSE else lerpf(0.02, 0.05, strength)
	_stream.transform = Transform3D(
		Basis(down.cross(side).normalized() * thickness, down * length, side * thickness * 1.2),
		(_mouth + landing) * 0.5,
	)


## A green hose trailing in from the lawn, across the sidewalk and over the curb.
func _build_hose() -> void:
	var top: float = tuning.curb_height + HOSE_RADIUS
	var route: Array[Vector3] = [
		Vector3(-tuning.sidewalk_width - 1.6, top + 0.06, 0.9),
		Vector3(-tuning.sidewalk_width - 0.2, top, 0.2),
		Vector3(-1.0, top, 0.5),
		Vector3(-0.45, top, -0.1),
		Vector3(-0.02, top - 0.012, 0.0),
		Vector3(0.07, top - 0.05, 0.0),
	]
	var rubber: StandardMaterial3D = StandardMaterial3D.new()
	rubber.albedo_color = HOSE_GREEN
	rubber.roughness = 0.45
	_add_hose(route, HOSE_RADIUS, rubber)
	# The brass end: a collar crimped on the hose, a nut and the threaded mouth.
	var brass: StandardMaterial3D = StandardMaterial3D.new()
	brass.albedo_color = BRASS
	brass.roughness = 0.35
	brass.metallic = 0.85
	var end: Vector3 = route[route.size() - 1]
	var out: Vector3 = (end - route[route.size() - 2]).normalized()
	_add_tube(end - out * 0.02, end + out * 0.008, HOSE_RADIUS + 0.002, brass)
	_add_tube(end + out * 0.008, end + out * 0.018, HOSE_RADIUS + 0.005, brass, 6)
	_add_tube(end + out * 0.018, end + out * 0.034, HOSE_RADIUS + 0.001, brass)
	_mouth = end + out * 0.034


## A round pipe mouth in the face of the curb.
func _build_pipe() -> void:
	var height: float = tuning.curb_height * 0.6
	var dark: StandardMaterial3D = StandardMaterial3D.new()
	dark.albedo_color = PIPE_DARK
	dark.roughness = 1.0
	var rim: StandardMaterial3D = StandardMaterial3D.new()
	rim.albedo_color = Color(0.3, 0.3, 0.34)
	rim.roughness = 0.5
	_add_tube(Vector3(-0.07, height, 0.0), Vector3(0.012, height, 0.0), 0.052, rim)
	_add_tube(Vector3(-0.06, height, 0.0), Vector3(0.016, height, 0.0), 0.04, dark)
	_mouth = Vector3(0.016, height, 0.0)


## One smooth length of hose laid through the points of [param route].
func _add_hose(route: Array[Vector3], radius: float, material: StandardMaterial3D) -> void:
	var line: PackedVector3Array = PackedVector3Array()
	for index: int in route.size() - 1:
		var before: Vector3 = route[maxi(index - 1, 0)]
		var after: Vector3 = route[mini(index + 2, route.size() - 1)]
		for step: int in HOSE_STEPS:
			var along: float = float(step) / float(HOSE_STEPS)
			line.append(route[index].cubic_interpolate(route[index + 1], before, after, along))
	line.append(route[route.size() - 1])
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	var outs: Array[PackedVector3Array] = []
	for index: int in line.size():
		var ahead: Vector3 = (line[mini(index + 1, line.size() - 1)] - line[maxi(index - 1, 0)]).normalized()
		var side: Vector3 = ahead.cross(Vector3.UP).normalized()
		var up: Vector3 = side.cross(ahead)
		var ring: PackedVector3Array = PackedVector3Array()
		var out: PackedVector3Array = PackedVector3Array()
		for step: int in HOSE_SIDES:
			var angle: float = TAU * float(step) / float(HOSE_SIDES)
			out.append(side * cos(angle) + up * sin(angle))
			ring.append(line[index] + out[step] * radius)
		rings.append(ring)
		outs.append(out)
	for index: int in rings.size() - 1:
		for step: int in HOSE_SIDES:
			var next: int = (step + 1) % HOSE_SIDES
			for corner: Vector2i in [
				Vector2i(index, step), Vector2i(index + 1, step), Vector2i(index + 1, next),
				Vector2i(index, step), Vector2i(index + 1, next), Vector2i(index, next),
			]:
				surface.set_normal(outs[corner.x][corner.y])
				surface.add_vertex(rings[corner.x][corner.y])
	surface.set_material(material)
	var hose: MeshInstance3D = MeshInstance3D.new()
	hose.mesh = surface.commit()
	add_child(hose)


func _add_tube(from: Vector3, to: Vector3, radius: float, material: StandardMaterial3D, sides: int = 20) -> void:
	var tube: MeshInstance3D = MeshInstance3D.new()
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = from.distance_to(to)
	mesh.radial_segments = sides
	mesh.rings = 1
	mesh.material = material
	tube.mesh = mesh
	var up: Vector3 = (to - from).normalized()
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
	tube.transform = Transform3D(Basis(side, up, side.cross(up)), (from + to) * 0.5)
	add_child(tube)
