class_name PaperBoat
extends FloatingBody
## A folded paper boat. Builds its own hull, sail, collision shape and float
## points from three sizes in the tuning resource, and goes grey and limp as
## it soaks.

const DRY_COLOR: Color = Color(0.97, 0.95, 0.88)
const SOGGY_COLOR: Color = Color(0.52, 0.5, 0.47)
## How much the hull slumps when soaked through.
const SLUMP: float = 0.3

var _paper: StandardMaterial3D = null

@onready var _hull: MeshInstance3D = $Hull
@onready var _collision: CollisionShape3D = $Collision


func _ready() -> void:
	material_id = &"paper"
	float_depth = tuning.paper_boat_side_height
	_build()
	super._ready()


func _process(_delta: float) -> void:
	_paper.albedo_color = DRY_COLOR.lerp(SOGGY_COLOR, sogginess)
	_hull.scale = Vector3(1.0, 1.0 - SLUMP * sogginess, 1.0)


func _build() -> void:
	var half_length: float = tuning.paper_boat_length * 0.5
	var half_beam: float = tuning.paper_boat_beam * 0.5
	var side: float = tuning.paper_boat_side_height
	var bottom: float = -side * 0.5
	var rim: float = side * 0.5

	# Bottom of the hull: a small flat diamond.
	var keel_bow: Vector3 = Vector3(0.0, bottom, -half_length * 0.55)
	var keel_stern: Vector3 = Vector3(0.0, bottom, half_length * 0.55)
	var keel_port: Vector3 = Vector3(-half_beam * 0.5, bottom, 0.0)
	var keel_starboard: Vector3 = Vector3(half_beam * 0.5, bottom, 0.0)
	# Top edge: pointed, raised ends and a wide middle.
	var bow: Vector3 = Vector3(0.0, rim + side * 0.4, -half_length)
	var stern: Vector3 = Vector3(0.0, rim + side * 0.4, half_length)
	var port: Vector3 = Vector3(-half_beam, rim, 0.0)
	var starboard: Vector3 = Vector3(half_beam, rim, 0.0)
	# Inside: a crease along the middle, and the sail standing on it.
	var crease_bow: Vector3 = Vector3(0.0, bottom + side * 0.3, -half_length * 0.5)
	var crease_stern: Vector3 = Vector3(0.0, bottom + side * 0.3, half_length * 0.5)
	var peak: Vector3 = Vector3(0.0, rim + side * 1.3, 0.0)

	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var middle: Vector3 = Vector3.ZERO
	# Outside of the hull, facing away from the middle.
	for quad: Array in [
		[bow, port, keel_port, keel_bow],
		[port, stern, keel_stern, keel_port],
		[stern, starboard, keel_starboard, keel_stern],
		[starboard, bow, keel_bow, keel_starboard],
		[keel_bow, keel_port, keel_stern, keel_starboard],
	]:
		var away: Vector3 = (quad[0] + quad[1] + quad[2] + quad[3]) * 0.25 - middle
		_add_triangle(surface, quad[0], quad[1], quad[2], away)
		_add_triangle(surface, quad[0], quad[2], quad[3], away)
	# Inside of the hull, facing up.
	for triangle: Array in [
		[bow, port, crease_bow], [port, crease_stern, crease_bow], [port, stern, crease_stern],
		[bow, starboard, crease_bow], [starboard, crease_stern, crease_bow],
		[starboard, stern, crease_stern],
	]:
		_add_triangle(surface, triangle[0], triangle[1], triangle[2], Vector3.UP)
	# The sail, one sheet seen from both sides.
	_add_triangle(surface, crease_bow, peak, crease_stern, Vector3.RIGHT)

	_paper = StandardMaterial3D.new()
	_paper.albedo_color = DRY_COLOR
	_paper.roughness = 1.0
	_paper.metallic_specular = 0.0
	_paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(_paper)
	_hull.mesh = surface.commit()

	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		keel_bow, keel_stern, keel_port, keel_starboard, bow, stern, port, starboard,
	])
	_collision.shape = shape

	# The hull is a diamond that widens from its small flat bottom to its rim.
	var rim_area: float = tuning.paper_boat_length * tuning.paper_boat_beam * 0.5
	var bottom_area: float = rim_area * 0.55 * 0.5
	volume = side / 3.0 * (rim_area + bottom_area + sqrt(rim_area * bottom_area))

	# Float points at half the height of the sides: the ends, the sides and the quarters.
	float_points = PackedVector3Array([
		Vector3(0.0, 0.0, -half_length * 0.8),
		Vector3(0.0, 0.0, half_length * 0.8),
		Vector3(-half_beam * 0.85, 0.0, 0.0),
		Vector3(half_beam * 0.85, 0.0, 0.0),
		Vector3(-half_beam * 0.5, 0.0, -half_length * 0.45),
		Vector3(half_beam * 0.5, 0.0, -half_length * 0.45),
		Vector3(-half_beam * 0.5, 0.0, half_length * 0.45),
		Vector3(half_beam * 0.5, 0.0, half_length * 0.45),
	])


## Adds one flat-shaded triangle whose front faces [param facing].
func _add_triangle(surface: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, facing: Vector3) -> void:
	var normal: Vector3 = (p2 - p0).cross(p1 - p0).normalized()
	if normal.dot(facing) < 0.0:
		var swap: Vector3 = p1
		p1 = p2
		p2 = swap
		normal = -normal
	for point: Vector3 in [p0, p1, p2]:
		surface.set_normal(normal)
		surface.add_vertex(point)
