class_name Debris
extends FloatingBody
## A piece of junk riding the gutter: a twig, a lost rubber ball, a drink
## can, a paper cup or, now and then, a rubber duck. It floats on the same water as the boats and is made of a
## material from the tuning resource, so it bumps, jams, spins and strands by
## the same rules they do.

enum Kind { TWIG, BALL, CAN, CUP, DUCK }

const MATERIAL_IDS: Dictionary[Kind, StringName] = {
	Kind.TWIG: &"twig",
	Kind.BALL: &"rubber_ball",
	Kind.CAN: &"soda_can",
	Kind.CUP: &"paper_cup",
	Kind.DUCK: &"rubber_duck",
}
const TWIG_COLORS: Array[Color] = [Color(0.3, 0.2, 0.12), Color(0.22, 0.16, 0.1), Color(0.38, 0.27, 0.16)]
const BALL_COLORS: Array[Color] = [Color(0.92, 0.14, 0.12), Color(0.98, 0.78, 0.1), Color(0.15, 0.6, 0.95)]
const CAN_COLORS: Array[Color] = [Color(0.1, 0.65, 0.6), Color(0.85, 0.2, 0.3), Color(0.95, 0.5, 0.1)]
const CUP_COLORS: Array[Color] = [Color(0.9, 0.88, 0.82), Color(0.85, 0.3, 0.25)]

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
			_build_tube(0.033, 0.033, 0.122, CAN_COLORS[variety % CAN_COLORS.size()], 1.0)
		Kind.CUP:
			_build_tube(0.042, 0.028, 0.095, CUP_COLORS[variety % CUP_COLORS.size()], 0.3)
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
	var stem: CylinderMesh = CylinderMesh.new()
	stem.top_radius = radius * 0.55
	stem.bottom_radius = radius
	stem.height = length
	stem.radial_segments = 5
	stem.rings = 1
	# A cylinder stands along Y. Lay it along the body's length, which is Z.
	_add_mesh(shaped(stem, color), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	var sprig: CylinderMesh = CylinderMesh.new()
	sprig.top_radius = radius * 0.3
	sprig.bottom_radius = radius * 0.6
	sprig.height = length * 0.35
	sprig.radial_segments = 4
	sprig.rings = 1
	var lean: Basis = Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, 0.7)
	_add_mesh(shaped(sprig, color), Transform3D(lean, Vector3(length * 0.1, 0.0, length * 0.12)))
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
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 8
	ball.rings = 4
	_add_mesh(shaped(ball, BALL_COLORS[variety % BALL_COLORS.size()]), Transform3D.IDENTITY)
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
	var yellow: Color = Color(1.0, 0.84, 0.1)
	var lump: SphereMesh = SphereMesh.new()
	lump.radius = 1.0
	lump.height = 2.0
	lump.radial_segments = 7
	lump.rings = 4
	# The duck faces down the body's -Z.
	_add_mesh(Debris.shaped(lump, yellow), Transform3D(Basis.from_scale(Vector3(0.036, 0.028, 0.048)), Vector3.ZERO))
	_add_mesh(Debris.shaped(lump, yellow), Transform3D(Basis.from_scale(Vector3.ONE * 0.022), Vector3(0.0, 0.038, -0.03)))
	_add_mesh(Debris.shaped(lump, yellow), Transform3D(Basis.from_scale(Vector3(0.02, 0.012, 0.016)), Vector3(0.0, 0.018, 0.045)))
	_add_mesh(Debris.shaped(lump, Color(1.0, 0.45, 0.1)), Transform3D(Basis.from_scale(Vector3(0.012, 0.006, 0.014)), Vector3(0.0, 0.034, -0.054)))
	for side: float in [-1.0, 1.0]:
		_add_mesh(Debris.shaped(lump, Color(0.05, 0.05, 0.05)), Transform3D(Basis.from_scale(Vector3.ONE * 0.004), Vector3(side * 0.016, 0.046, -0.044)))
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
	top_radius: float, bottom_radius: float, height: float, color: Color, flooded: float
) -> void:
	var tube: CylinderMesh = CylinderMesh.new()
	tube.top_radius = top_radius
	tube.bottom_radius = bottom_radius
	tube.height = height
	tube.radial_segments = 8
	tube.rings = 1
	var laid: Transform3D = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	_add_mesh(shaped(tube, color), laid)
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


func _add_mesh(mesh: ArrayMesh, placed: Transform3D) -> void:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.transform = placed
	add_child(instance)


func _add_shape(shape: Shape3D, placed: Transform3D) -> void:
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	collision.transform = placed
	add_child(collision)
