class_name Debris
extends FloatingBody
## A piece of junk riding the gutter: a twig, a lost rubber ball, a drink
## can, a paper cup or, now and then, a rubber duck. It floats on the same water as the boats and is made of a
## material from the tuning resource, so it bumps, jams, spins and strands by
## the same rules they do.

enum Kind { TWIG, BALL, CAN, CUP, DUCK }

static var _paints: Dictionary[String, StandardMaterial3D] = {}

const MATERIAL_IDS: Dictionary[Kind, StringName] = {
	Kind.TWIG: &"twig",
	Kind.BALL: &"rubber_ball",
	Kind.CAN: &"soda_can",
	Kind.CUP: &"paper_cup",
	Kind.DUCK: &"rubber_duck",
}
const TWIG_COLORS: Array[Color] = [Color(0.2, 0.14, 0.09), Color(0.15, 0.11, 0.08), Color(0.26, 0.19, 0.12)]
const BALL_COLORS: Array[Color] = [Color(0.7, 0.1, 0.08), Color(0.85, 0.62, 0.08), Color(0.1, 0.36, 0.62)]
const CAN_COLORS: Array[Color] = [Color(0.08, 0.42, 0.4), Color(0.6, 0.08, 0.1), Color(0.8, 0.4, 0.06)]
const CUP_COLORS: Array[Color] = [Color(0.86, 0.84, 0.78), Color(0.65, 0.16, 0.12), Color(0.12, 0.3, 0.5)]

## Rounded and smooth (the diorama look) or flat facets (the low-poly look).
static var soft: bool = true

var kind: Kind = Kind.TWIG
## Picks the size and colour, so the same number always gives the same piece.
var variety: int = 0


func _ready() -> void:
	material_id = MATERIAL_IDS[kind]
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = variety
	match kind:
		Kind.TWIG:
			_build_twig(random)
		Kind.BALL:
			_build_ball(random)
		Kind.CAN:
			_build_tube(&"soda_can", 0.033, 0.033, 0.122, CAN_COLORS[variety % CAN_COLORS.size()], 1.0)
		Kind.CUP:
			_build_tube(&"paper_cup", 0.042, 0.028, 0.095, CUP_COLORS[variety % CUP_COLORS.size()], 0.3)
		Kind.DUCK:
			_build_duck()
	super._ready()


## Turns a built-in shape into a mesh in the game's look. With [member soft]
## it is rounded, smooth and a little glossy, like painted clay. Without, it
## is shaded one flat facet at a time.
static func shaped(source: PrimitiveMesh, color: Color) -> ArrayMesh:
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = color
	if soft:
		var ball: SphereMesh = source as SphereMesh
		if ball != null:
			ball.radial_segments = maxi(ball.radial_segments, 16)
			ball.rings = maxi(ball.rings, 8)
		var drum: CylinderMesh = source as CylinderMesh
		if drum != null:
			drum.radial_segments = maxi(drum.radial_segments, 14)
		var smooth: ArrayMesh = ArrayMesh.new()
		smooth.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.get_mesh_arrays())
		look.roughness = 0.35
		smooth.surface_set_material(0, look)
		return smooth
	var arrays: Array = source.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: int in range(0, indices.size(), 3):
		var p0: Vector3 = points[indices[corner]]
		var p1: Vector3 = points[indices[corner + 1]]
		var p2: Vector3 = points[indices[corner + 2]]
		var normal: Vector3 = (p2 - p0).cross(p1 - p0).normalized()
		for point: Vector3 in [p0, p1, p2]:
			surface.set_normal(normal)
			surface.add_vertex(point)
	look.roughness = 0.45
	surface.set_material(look)
	return surface.commit()


func _build_twig(random: RandomNumberGenerator) -> void:
	var length: float = random.randf_range(0.18, 0.34)
	var radius: float = random.randf_range(0.005, 0.008)
	var color: Color = TWIG_COLORS[variety % TWIG_COLORS.size()]
	# The same crooked, barked twig the boats are built from, and a sprig off it.
	var bark: ShaderMaterial = PartLook.look(PartLook.BARK, color)
	var pith: ShaderMaterial = PartLook.look(PartLook.WOOD, PartLook.PITH)
	_add_mesh(PartLook.twig_mesh(length, radius, variety, bark, pith), Transform3D.IDENTITY)
	_add_mesh(
		PartLook.twig_mesh(length * 0.35, radius * 0.55, variety + 1, bark, pith),
		Transform3D(Basis(Vector3.UP, 0.7), Vector3(length * 0.1, 0.0, length * 0.12)),
	)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(radius * 2.0, radius * 2.0, length)
	_add_shape(shape, Transform3D.IDENTITY)
	float_depth = radius * 2.0
	volume = PI * radius * radius * length * 0.6
	float_points = PackedVector3Array([
		Vector3(0.0, 0.0, length * 0.45), Vector3(0.0, 0.0, length * 0.15),
		Vector3(0.0, 0.0, -length * 0.15), Vector3(0.0, 0.0, -length * 0.45),
	])


func _build_ball(random: RandomNumberGenerator) -> void:
	var radius: float = random.randf_range(0.045, 0.06)
	_add_prop(&"rubber_ball", Transform3D(Basis.from_scale(Vector3.ONE * radius), Vector3.ZERO), BALL_COLORS[variety % BALL_COLORS.size()])
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = radius
	_add_shape(shape, Transform3D.IDENTITY)
	var bounce: PhysicsMaterial = PhysicsMaterial.new()
	bounce.bounce = 0.5
	bounce.friction = 0.6
	physics_material_override = bounce
	float_depth = radius
	volume = 4.0 / 3.0 * PI * radius * radius * radius
	var reach: float = radius * 0.5
	float_points = PackedVector3Array([
		Vector3(reach, 0.0, 0.0), Vector3(-reach, 0.0, 0.0), Vector3(0.0, reach, 0.0),
		Vector3(0.0, -reach, 0.0), Vector3(0.0, 0.0, reach), Vector3(0.0, 0.0, -reach),
	])


func _build_duck() -> void:
	# Modelled in Blender. The duck faces down the body's -Z.
	_add_mesh(Props.mesh(&"rubber_duck"), Transform3D.IDENTITY)
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = 0.034
	_add_shape(shape, Transform3D.IDENTITY)
	float_depth = 0.05
	volume = 0.0001
	float_points = PackedVector3Array([
		Vector3(0.022, -0.012, 0.03), Vector3(-0.022, -0.012, 0.03),
		Vector3(0.022, -0.012, -0.03), Vector3(-0.022, -0.012, -0.03),
	])


## A can or a cup, lying on its side. [param flooded] is the share of its
## volume that still keeps water out: all of it for a sealed can, little for
## an open cup.
func _build_tube(
	prop: StringName, top_radius: float, bottom_radius: float, height: float, color: Color, flooded: float
) -> void:
	# The model stands upright. Lay it along the body's length, which is Z.
	var laid: Transform3D = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	_add_prop(prop, laid, color)
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = maxf(top_radius, bottom_radius)
	shape.height = height
	_add_shape(shape, laid)
	var radius: float = maxf(top_radius, bottom_radius)
	float_depth = radius * 2.0
	volume = PI * radius * radius * height * flooded
	float_points = PackedVector3Array([
		Vector3(radius * 0.5, 0.0, height * 0.4), Vector3(-radius * 0.5, 0.0, height * 0.4),
		Vector3(radius * 0.5, 0.0, -height * 0.4), Vector3(-radius * 0.5, 0.0, -height * 0.4),
	])


## Shows one of the Blender models with its "paint" surface in this colour.
func _add_prop(prop: StringName, placed: Transform3D, color: Color) -> void:
	var instance: MeshInstance3D = Props.instance(prop)
	instance.transform = placed
	# One paint for every piece of the same kind and colour, kept for good.
	# (A paint that went when its piece did would leave the renderer
	# looking for it for a frame, and saying so.)
	var key: String = "%s %s" % [prop, color.to_html()]
	if not _paints.has(key):
		var paint: StandardMaterial3D = Props.material(prop, "paint")
		paint.albedo_color = color
		_paints[key] = paint
	Props.paint(instance, "paint", _paints[key])
	add_child(instance)


func _add_mesh(mesh: Mesh, placed: Transform3D) -> void:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.transform = placed
	add_child(instance)


func _add_shape(shape: Shape3D, placed: Transform3D) -> void:
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	collision.transform = placed
	add_child(collision)
