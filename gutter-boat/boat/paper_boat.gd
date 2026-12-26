class_name PaperBoat
extends FloatingBody
## A folded paper boat. Builds its collision shape and float points from
## three sizes in the tuning resource, and goes grey and limp as it soaks.
## What you see is the model made in Blender (art/models/paper_boat.glb),
## stretched to those sizes. Without a model it draws a plain hull in code.

const DRY_COLOR: Color = Color(0.97, 0.95, 0.88)
const SOGGY_COLOR: Color = Color(0.52, 0.5, 0.47)
## How much the hull slumps when soaked through.
const SLUMP: float = 0.3

## Size the Blender model was made at: beam, side height, length.
const MODEL_SIZE: Vector3 = Vector3(0.065, 0.026, 0.15)

## The hull as modelled in Blender. Leave empty to draw the hull in code.
@export var model: PackedScene

var _paper: ShaderMaterial = null
var _hull_scale: Vector3 = Vector3.ONE

@onready var _hull: MeshInstance3D = $Hull
@onready var _collision: CollisionShape3D = $Collision


func _ready() -> void:
	material_id = &"paper"
	float_depth = tuning.paper_boat_side_height
	_build()
	super._ready()


func _process(_delta: float) -> void:
	# It is dark where it sits in the water, and the wet climbs from there as it soaks.
	_paper.set_shader_parameter(&"soak", sogginess)
	_paper.set_shader_parameter(&"water_y", water_level)
	_paper.set_shader_parameter(&"wick_height", sogginess * tuning.paper_boat_side_height * 2.4)
	_hull.scale = _hull_scale * Vector3(1.0, 1.0 - SLUMP * sogginess, 1.0)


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

	_paper = PartLook.paper_look(DRY_COLOR)
	surface.set_material(_paper)
	_hull.mesh = surface.commit()
	_use_model(side)

	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		keel_bow, keel_stern, keel_port, keel_starboard, bow, stern, port, starboard,
	])
	_collision.shape = shape

	# The hull is a diamond that widens from its small flat bottom to its rim.
	var rim_area: float = tuning.paper_boat_length * tuning.paper_boat_beam * 0.5
	var bottom_area: float = rim_area * 0.55 * 0.5
	volume = side / 3.0 * (rim_area + bottom_area + sqrt(rim_area * bottom_area))

	# Side on, the wind sees the hull and the peak standing in it.
	windage = tuning.paper_boat_length * side * 1.7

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


## Swaps the plain hull for the Blender model, stretched to the tuning sizes.
## The model sits with its keel at the origin, the plain hull is centred on
## the middle of its sides.
func _use_model(side: float) -> void:
	if model == null:
		return
	var source: Node = model.instantiate()
	var found: Array[Node] = source.find_children("*", "MeshInstance3D", true, false)
	if not found.is_empty():
		_hull.mesh = (found[0] as MeshInstance3D).mesh
		_hull.material_override = _paper
		_hull.position.y = -side * 0.5
		_hull_scale = Vector3(
			tuning.paper_boat_beam, side, tuning.paper_boat_length
		) / MODEL_SIZE
	source.free()
