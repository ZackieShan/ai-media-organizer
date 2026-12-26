class_name Find
extends Node3D
## One boat part caught in the gutter: a cork wedged against the curb, a
## feather stuck to the wet road. It bobs where it is until the kid's boat
## brushes past it or the kid clicks on it, and then it is the kid's for
## good.

## The kid has it now.
signal taken

## A torn page: how wide it is, how far its curled edge lifts, and how long it is.
const PAGE_SIZE: Vector3 = Vector3(0.05, 0.008, 0.07)

var tuning: Tuning
var flow: FlowField
var street: Street
var kind: BoatPart
## Set instead of a kind for a torn page of the origami book: the fold it shows.
var page: StringName = &""
## Where it is caught: x is distance along the gutter, y is offset from the curb.
var course: Vector2 = Vector2.ZERO
## Picks which way round it lies, so the same number gives the same find.
var variety: int = 0

var _age: float = 0.0
var _look: Node3D = null


func _ready() -> void:
	if not page.is_empty():
		_look = _torn_page()
	else:
		_look = PartLook.build(kind, variety)
		# A sail lies flat on the water. Everything else floats as it would.
		if kind.shape == BoatPart.Shape.SAIL:
			_look.basis = Basis(Vector3.RIGHT, PI * 0.5)
	add_child(_look)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Kid.TOUCHABLE_LAYER
	body.collision_mask = 0
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = tuning.find_reach * 0.6
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = ball
	body.add_child(shape)
	add_child(body)
	_age = float(variety) * 1.7
	_settle()
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_age += delta
	_settle()
	for node: Node in get_tree().get_nodes_in_group(&"player_boat"):
		if (node as Node3D).global_position.distance_to(global_position) <= tuning.find_reach:
			taken.emit()
			return


## A page torn from a book, lying on the water: one edge ragged, and a fold drawn on it.
func _torn_page() -> Node3D:
	var half: Vector3 = PAGE_SIZE * 0.5
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var teeth: int = 7
	for tooth: int in teeth:
		var from: float = lerpf(-half.z, half.z, float(tooth) / float(teeth))
		var to: float = lerpf(-half.z, half.z, float(tooth + 1) / float(teeth))
		var ragged_from: float = -half.x + half.x * 0.14 * absf(sin(float(tooth + variety) * 2.3))
		var ragged_to: float = -half.x + half.x * 0.14 * absf(sin(float(tooth + 1 + variety) * 2.3))
		# It lies a little curled, its far edge lifted.
		for corner: Vector3 in [
			Vector3(ragged_from, 0.0, from), Vector3(half.x, half.y, from), Vector3(half.x, half.y, to),
			Vector3(ragged_from, 0.0, from), Vector3(half.x, half.y, to), Vector3(ragged_to, 0.0, to),
		]:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(corner)
	var sheet: MeshInstance3D = MeshInstance3D.new()
	sheet.mesh = surface.commit()
	sheet.material_override = PartLook.paper_look(Color(0.96, 0.93, 0.84))
	# The drawing on it: a few dark lines, as a diagram looks from a way off.
	var lines: ImmediateMesh = ImmediateMesh.new()
	var ink: StandardMaterial3D = StandardMaterial3D.new()
	ink.albedo_color = Color(0.2, 0.2, 0.28)
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lines.surface_begin(Mesh.PRIMITIVE_LINES, ink)
	for stroke: Array in [
		[Vector2(-0.3, -0.5), Vector2(0.5, -0.5)], [Vector2(-0.3, -0.5), Vector2(0.1, -0.1)], [Vector2(0.5, -0.5), Vector2(0.1, -0.1)],
		[Vector2(-0.2, 0.2), Vector2(0.5, 0.2)], [Vector2(-0.2, 0.4), Vector2(0.3, 0.4)], [Vector2(-0.2, 0.6), Vector2(0.45, 0.6)],
	]:
		for end: Vector2 in stroke:
			var lifted: float = half.y * (end.x * 0.5 + 0.5) + 0.0006
			lines.surface_add_vertex(Vector3(end.x * half.x, lifted, end.y * half.z))
	lines.surface_end()
	var drawing: MeshInstance3D = MeshInstance3D.new()
	drawing.mesh = lines
	sheet.add_child(drawing)
	return sheet


## A click: the kid picks it out of the water.
func poke(_at: Vector3) -> void:
	taken.emit()


## Rides the water where it is caught, rocking and turning a little.
func _settle() -> void:
	var water: FlowSample = flow.sample_course(course.x, course.y)
	var at: Vector3 = street.to_world(course.x, course.y)
	var high: float = PAGE_SIZE.y if kind == null else kind.height
	at.y = maxf(water.surface_y, water.ground_y + high * 0.3) + high * 0.15
	at.y += sin(_age * 2.3) * 0.0015
	var heading: Basis = Basis.looking_at(street.tangent_at(course.x), Vector3.UP)
	heading = heading.rotated(Vector3.UP, float(variety) * 1.3 + sin(_age * 0.7) * 0.25)
	global_transform = Transform3D(heading.rotated(heading.x, sin(_age * 1.9) * 0.06), at)
