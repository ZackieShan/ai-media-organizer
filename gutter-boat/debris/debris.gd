class_name Debris
extends FloatingBody
## A piece of junk riding the gutter: a twig, a lost rubber ball, a drink
## can, a paper cup, a plastic bottle, a big leaf, a flip flop, a juice
## carton, a paper boat somebody else let go of or, now and then, a rubber
## duck. It floats on the same water as the boats and is made of a
## material from the tuning resource, so it bumps, jams, spins and strands by
## the same rules they do.

enum Kind { TWIG, BALL, CAN, CUP, DUCK, BOTTLE, LEAF, FLIP_FLOP, CARTON, PAPER_BOAT, CRISP_PACKET, FEATHER }

static var _paints: Dictionary[String, Material] = {}

const MATERIAL_IDS: Dictionary[Kind, StringName] = {
	Kind.TWIG: &"twig",
	Kind.BALL: &"rubber_ball",
	Kind.CAN: &"soda_can",
	Kind.CUP: &"paper_cup",
	Kind.DUCK: &"rubber_duck",
	Kind.BOTTLE: &"plastic_bottle",
	Kind.LEAF: &"big_leaf",
	Kind.FLIP_FLOP: &"flip_flop",
	Kind.CARTON: &"juice_carton",
	Kind.PAPER_BOAT: &"paper",
	Kind.CRISP_PACKET: &"crisp_packet",
	Kind.FEATHER: &"lost_feather",
}
const BOTTLE_COLORS: Array[Color] = [Color(0.75, 0.9, 0.85), Color(0.3, 0.6, 0.35), Color(0.55, 0.75, 0.95)]
const LEAF_COLORS: Array[Color] = [Color(0.62, 0.36, 0.08), Color(0.55, 0.18, 0.07), Color(0.7, 0.55, 0.1), Color(0.35, 0.42, 0.12)]
const FLOP_COLORS: Array[Color] = [Color(0.95, 0.35, 0.55), Color(0.1, 0.65, 0.7), Color(0.98, 0.6, 0.1)]
const CARTON_COLORS: Array[Color] = [Color(0.9, 0.5, 0.1), Color(0.75, 0.12, 0.2), Color(0.3, 0.6, 0.25)]
const FOLDED_COLORS: Array[Color] = [Color(0.98, 0.85, 0.4), Color(0.95, 0.7, 0.75), Color(0.65, 0.82, 0.95)]
const TWIG_COLORS: Array[Color] = [Color(0.2, 0.14, 0.09), Color(0.15, 0.11, 0.08), Color(0.26, 0.19, 0.12)]
const BALL_COLORS: Array[Color] = [Color(0.7, 0.1, 0.08), Color(0.85, 0.62, 0.08), Color(0.1, 0.36, 0.62)]
const CAN_COLORS: Array[Color] = [Color(0.08, 0.42, 0.4), Color(0.6, 0.08, 0.1), Color(0.8, 0.4, 0.06)]
const CUP_COLORS: Array[Color] = [Color(0.86, 0.84, 0.78), Color(0.65, 0.16, 0.12), Color(0.12, 0.3, 0.5)]
const PACKET_COLORS: Array[Color] = [Color(0.8, 0.1, 0.12), Color(0.1, 0.35, 0.7), Color(0.95, 0.75, 0.1), Color(0.15, 0.55, 0.25)]

## Rounded and smooth (the diorama look) or flat facets (the low-poly look).
static var soft: bool = true

var kind: Kind = Kind.TWIG
## The paper of a paper boat, to show it getting wet.
var _folded: ShaderMaterial = null
## Picks the size and colour, so the same number always gives the same piece.
var variety: int = 0
## For a leaf, a crisp packet or a feather: what the air does to a thin
## light thing (see Flutterer). Null for everything else.
var flutter: Flutterer = null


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
		Kind.BOTTLE:
			_build_bottle(random)
		Kind.LEAF:
			_build_leaf(random)
		Kind.FLIP_FLOP:
			_build_flip_flop()
		Kind.CARTON:
			_build_carton()
		Kind.PAPER_BOAT:
			_build_paper_boat()
		Kind.CRISP_PACKET:
			_build_crisp_packet(random)
		Kind.FEATHER:
			_build_feather()
	super._ready()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	# A leaf left high and dry still feels the wind. One on its way down the drain does not.
	if flutter != null and not freeze:
		flutter.step(self, delta)


func _process(_delta: float) -> void:
	if _folded != null:
		# Somebody else's paper boat goes dark at the waterline and soaks, like yours.
		_folded.set_shader_parameter(&"soak", sogginess)
		_folded.set_shader_parameter(&"water_y", water_level)
		_folded.set_shader_parameter(&"wick_height", sogginess * 0.06)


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
	if Props.has_generated(&"part_twig_a"):
		var stick: StringName = &"part_twig_a" if variety % 2 == 0 else &"part_twig_b"
		_add_model(stick, Vector3(radius * 4.2, radius * 4.0, length), Transform3D.IDENTITY)
		_add_model(
			&"part_twig_b", Vector3(radius * 2.6, radius * 2.4, length * 0.4),
			Transform3D(Basis(Vector3.UP, 0.7), Vector3(length * 0.11, 0.0, length * 0.12)),
		)
	else:
		_build_plain_twig(length, radius, color)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(radius * 2.0, radius * 2.0, length)
	_add_shape(shape, Transform3D.IDENTITY)
	float_depth = radius * 2.0
	volume = PI * radius * radius * length * 0.6
	float_points = PackedVector3Array([
		Vector3(0.0, 0.0, length * 0.45), Vector3(0.0, 0.0, length * 0.15),
		Vector3(0.0, 0.0, -length * 0.15), Vector3(0.0, 0.0, -length * 0.45),
	])


## The crooked, barked twig built in code, and a sprig off it.
func _build_plain_twig(length: float, radius: float, color: Color) -> void:
	var bark: ShaderMaterial = PartLook.look(PartLook.BARK, color)
	var pith: ShaderMaterial = PartLook.look(PartLook.WOOD, PartLook.PITH)
	_add_mesh(PartLook.twig_mesh(length, radius, variety, bark, pith), Transform3D.IDENTITY)
	_add_mesh(
		PartLook.twig_mesh(length * 0.35, radius * 0.55, variety + 1, bark, pith),
		Transform3D(Basis(Vector3.UP, 0.7), Vector3(length * 0.1, 0.0, length * 0.12)),
	)


func _build_ball(random: RandomNumberGenerator) -> void:
	var radius: float = random.randf_range(0.045, 0.06)
	if Props.has_generated(&"junk_ball"):
		_add_model(&"junk_ball", Vector3.ONE * radius * 2.0, Transform3D.IDENTITY, BALL_COLORS[variety % BALL_COLORS.size()], Vector2(-0.2, 0.2), Color(0.93, 0.91, 0.85))
	else:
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


## A plastic drinks bottle with its cap on, lying on its side. It rides
## high and rolls, and it is long enough to jam across a gap.
func _build_bottle(random: RandomNumberGenerator) -> void:
	var radius: float = random.randf_range(0.028, 0.034)
	var tall: float = random.randf_range(0.15, 0.19)
	var color: Color = BOTTLE_COLORS[variety % BOTTLE_COLORS.size()]
	var laid: Basis = Basis(Vector3.RIGHT, PI * 0.5)
	if Props.has_generated(&"junk_bottle"):
		var shown: MeshInstance3D = _add_model(&"junk_bottle", Vector3(radius * 2.0, tall + 0.056, radius * 2.0), Transform3D(laid, Vector3(0.0, 0.0, 0.025)))
		var key: String = "bottle %d" % (variety % 9)
		if not _paints.has(key):
			var clear: ShaderMaterial = ShaderMaterial.new()
			clear.shader = preload("res://boat/bottle.gdshader")
			clear.set_shader_parameter(&"bumps", (shown.mesh.surface_get_material(0) as StandardMaterial3D).normal_texture)
			clear.set_shader_parameter(&"plastic", color)
			clear.set_shader_parameter(&"cap", CARTON_COLORS[variety % CARTON_COLORS.size()])
			clear.set_shader_parameter(&"label", FLOP_COLORS[(variety / 3) % FLOP_COLORS.size()].lerp(Color.WHITE, 0.35))
			_paints[key] = clear
		shown.material_override = _paints[key]
	else:
		_build_plain_bottle(radius, tall, color, laid)
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = radius
	shape.height = tall + 0.05
	_add_shape(shape, Transform3D(laid, Vector3(0.0, 0.0, 0.025)))
	float_depth = radius * 2.0
	volume = PI * radius * radius * tall
	float_points = PackedVector3Array([
		Vector3(radius * 0.5, 0.0, tall * 0.42), Vector3(-radius * 0.5, 0.0, tall * 0.42),
		Vector3(radius * 0.5, 0.0, -tall * 0.42), Vector3(-radius * 0.5, 0.0, -tall * 0.42),
	])


## The bottle built in code: a tube, a shoulder, a cap and a label.
func _build_plain_bottle(radius: float, tall: float, color: Color, laid: Basis) -> void:
	var plastic: StandardMaterial3D = StandardMaterial3D.new()
	plastic.albedo_color = Color(color, 0.32)
	plastic.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	plastic.roughness = 0.06
	plastic.metallic_specular = 0.9
	plastic.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body: CylinderMesh = CylinderMesh.new()
	body.top_radius = radius
	body.bottom_radius = radius
	body.height = tall
	body.radial_segments = 20
	body.material = plastic
	_add_mesh(body, Transform3D(laid, Vector3.ZERO))
	var shoulder: CylinderMesh = CylinderMesh.new()
	shoulder.top_radius = 0.012
	shoulder.bottom_radius = radius
	shoulder.height = 0.04
	shoulder.radial_segments = 20
	shoulder.cap_top = false
	shoulder.cap_bottom = false
	shoulder.material = plastic
	_add_mesh(shoulder, Transform3D(laid, Vector3(0.0, 0.0, tall * 0.5 + 0.02)))
	var cap: CylinderMesh = CylinderMesh.new()
	cap.top_radius = 0.014
	cap.bottom_radius = 0.014
	cap.height = 0.016
	cap.radial_segments = 16
	var cap_look: StandardMaterial3D = StandardMaterial3D.new()
	cap_look.albedo_color = CARTON_COLORS[variety % CARTON_COLORS.size()]
	cap_look.roughness = 0.4
	cap.material = cap_look
	_add_mesh(cap, Transform3D(laid, Vector3(0.0, 0.0, tall * 0.5 + 0.048)))
	# What is left of its label.
	var label: CylinderMesh = CylinderMesh.new()
	label.top_radius = radius + 0.0006
	label.bottom_radius = radius + 0.0006
	label.height = tall * 0.35
	label.radial_segments = 20
	label.cap_top = false
	label.cap_bottom = false
	var label_look: StandardMaterial3D = StandardMaterial3D.new()
	label_look.albedo_color = FLOP_COLORS[variety % FLOP_COLORS.size()].lerp(Color.WHITE, 0.35)
	label_look.roughness = 0.5
	label.material = label_look
	_add_mesh(label, Transform3D(laid, Vector3(0.0, 0.0, -tall * 0.05)))


## A big fallen leaf, lying flat on the water. It weighs next to nothing,
## so the wind and every ripple push it about, and a few of them make a dam.
func _build_leaf(random: RandomNumberGenerator) -> void:
	var tall: float = random.randf_range(0.09, 0.14)
	var half_width: float = tall * random.randf_range(0.32, 0.42)
	var leaf: MeshInstance3D = MeshInstance3D.new()
	leaf.mesh = PartLook.leaf_mesh(half_width, tall, tall * 0.08)
	var look: ShaderMaterial = PartLook.leaf_look(LEAF_COLORS[variety % LEAF_COLORS.size()], 0.2)
	look.render_priority = 0
	leaf.material_override = look
	# The mesh stands up. Lay it down, cupped side up, stalk to the back.
	leaf.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	add_child(leaf)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(half_width * 1.6, 0.006, tall * 0.9)
	_add_shape(shape, Transform3D.IDENTITY)
	float_depth = 0.006
	volume = half_width * 1.5 * tall * 0.003
	windage = half_width * tall * 0.5
	float_points = PackedVector3Array([
		Vector3(half_width * 0.6, 0.0, tall * 0.3), Vector3(-half_width * 0.6, 0.0, tall * 0.3),
		Vector3(half_width * 0.6, 0.0, -tall * 0.3), Vector3(-half_width * 0.6, 0.0, -tall * 0.3),
	])
	flutter = Flutterer.new(tall, half_width * 2.0, 1.0)
	flutter.edge = leaf
	flutter.edge_rest = leaf.transform


## An empty crisp packet: crumpled foil that weighs next to nothing. It
## rides on the skin of the water, shivers in every breath of wind and
## scoots off across the gutter in a gust.
func _build_crisp_packet(random: RandomNumberGenerator) -> void:
	var long: float = random.randf_range(0.13, 0.17)
	var wide: float = long * 0.68
	var color: Color = PACKET_COLORS[variety % PACKET_COLORS.size()]
	var packet: MeshInstance3D = null
	if Props.has_generated(&"junk_packet"):
		packet = _add_model(&"junk_packet", Vector3(wide, long * 0.15, long), Transform3D(Basis.IDENTITY, Vector3(0.0, long * 0.03, 0.0)), color)
	else:
		packet = _build_plain_packet(random, long, wide, color)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(wide * 0.8, 0.008, long * 0.9)
	_add_shape(shape, Transform3D.IDENTITY)
	float_depth = 0.008
	volume = wide * long * 0.004
	windage = wide * long * 0.25
	float_points = PackedVector3Array([
		Vector3(wide * 0.3, 0.0, long * 0.32), Vector3(-wide * 0.3, 0.0, long * 0.32),
		Vector3(wide * 0.3, 0.0, -long * 0.32), Vector3(-wide * 0.3, 0.0, -long * 0.32),
	])
	flutter = Flutterer.new(long, wide, 0.7)
	flutter.fill = 0.85
	flutter.edge = packet
	flutter.edge_rest = packet.transform


## The packet built in code: a creased sheet of foil.
func _build_plain_packet(random: RandomNumberGenerator, long: float, wide: float, color: Color) -> MeshInstance3D:
	# A sheet with a few hard creases in it, printed outside and silver inside.
	var sheet: SurfaceTool = SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across: int = 6
	var along: int = 8
	var heights: PackedFloat32Array = PackedFloat32Array()
	for row: int in along + 1:
		for column: int in across + 1:
			var pinch: float = 1.0 - 0.25 * sin(float(row) / float(along) * PI)
			heights.append(random.randf_range(-0.004, 0.007) + 0.004 * absf(float(column) / float(across) - 0.5) / pinch)
	for row: int in along:
		for column: int in across:
			var corners: Array[Vector3] = []
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var c: int = column + step.x
				var r: int = row + step.y
				var pinch: float = 1.0 - 0.25 * sin(float(r) / float(along) * PI)
				corners.append(Vector3(
					(float(c) / float(across) - 0.5) * wide * pinch, heights[r * (across + 1) + c], (float(r) / float(along) - 0.5) * long
				))
			for triangle: Array in [[0, 2, 1], [0, 3, 2]]:
				var facing: Vector3 = (corners[triangle[2]] - corners[triangle[0]]).cross(corners[triangle[1]] - corners[triangle[0]]).normalized()
				for corner: int in triangle:
					sheet.set_normal(facing)
					sheet.set_color(color if (row > 0 and row < along - 1) else color.lerp(Color(0.85, 0.86, 0.88), 0.7))
					sheet.add_vertex(corners[corner])
	var foil: StandardMaterial3D = StandardMaterial3D.new()
	foil.vertex_color_use_as_albedo = true
	foil.metallic = 0.55
	foil.roughness = 0.28
	foil.cull_mode = BaseMaterial3D.CULL_DISABLED
	sheet.set_material(foil)
	var packet: MeshInstance3D = MeshInstance3D.new()
	packet.mesh = sheet.commit()
	add_child(packet)
	return packet


## A feather a pigeon lost. The lightest thing in the gutter: it lies on
## the water without wetting, lifts in any wind worth the name and comes
## down see-sawing.
func _build_feather() -> void:
	var kind: BoatPart = tuning.parts.get(&"feather") as BoatPart
	var long: float = 0.085
	var wide: float = 0.022
	var shown: Node3D = null
	if kind != null:
		long = kind.height
		# The part stands up, as it does on a boat. Lay it down along the body.
		shown = PartLook.build(kind, variety)
		shown.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.0, long * 0.5))
		add_child(shown)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(wide, 0.004, long)
	_add_shape(shape, Transform3D.IDENTITY)
	float_depth = 0.004
	volume = wide * long * 0.003
	windage = wide * long * 0.5
	float_points = PackedVector3Array([
		Vector3(wide * 0.3, 0.0, long * 0.35), Vector3(-wide * 0.3, 0.0, long * 0.35),
		Vector3(wide * 0.3, 0.0, -long * 0.35), Vector3(-wide * 0.3, 0.0, -long * 0.35),
	])
	flutter = Flutterer.new(long, wide, 0.9)
	if shown != null:
		flutter.edge = shown
		flutter.edge_rest = shown.transform


## Somebody's flip flop: a slab of foam with a strap. It floats flat and
## high, and it is wide enough to block half the gutter.
func _build_flip_flop() -> void:
	var color: Color = FLOP_COLORS[variety % FLOP_COLORS.size()]
	var long: float = 0.2
	var wide: float = 0.08
	var thick: float = 0.016
	if Props.has_generated(&"junk_flip_flop"):
		# The strap is the darker band above the sole.
		_add_model(&"junk_flip_flop", Vector3(wide, 0.06, long), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.021, 0.0)), color, Vector2(-0.004, 0.05), color.darkened(0.5))
	else:
		_build_plain_flip_flop(long, wide, thick, color)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(wide, thick, long)
	_add_shape(shape, Transform3D.IDENTITY)
	float_depth = thick
	volume = wide * thick * long * 0.85
	float_points = PackedVector3Array([
		Vector3(wide * 0.35, 0.0, long * 0.38), Vector3(-wide * 0.35, 0.0, long * 0.38),
		Vector3(wide * 0.35, 0.0, -long * 0.38), Vector3(-wide * 0.35, 0.0, -long * 0.38),
	])


## The flip flop built in code: a squashed capsule and a hoop.
func _build_plain_flip_flop(long: float, wide: float, thick: float, color: Color) -> void:
	var sole: CapsuleMesh = CapsuleMesh.new()
	sole.radius = wide * 0.5
	sole.height = long
	sole.radial_segments = 20
	sole.rings = 6
	var foam: ShaderMaterial = PartLook.look(PartLook.SPONGE, color)
	sole.material = foam
	# A capsule lying along the body, squashed flat.
	_add_mesh(sole, Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3(1.0, thick / wide, 1.0)), Vector3.ZERO))
	var strap: TorusMesh = TorusMesh.new()
	strap.outer_radius = wide * 0.46
	strap.inner_radius = wide * 0.46 - 0.007
	strap.rings = 20
	strap.ring_segments = 8
	var rubber: StandardMaterial3D = StandardMaterial3D.new()
	rubber.albedo_color = color.darkened(0.45)
	rubber.roughness = 0.45
	strap.material = rubber
	# Standing across the toe end, half of it below the sole.
	_add_mesh(strap, Transform3D(Basis(Vector3.RIGHT, PI * 0.5 - 0.5), Vector3(0.0, thick * 0.3, -long * 0.2)))


## An empty juice carton with its folded top. A box that bobs along and
## turns end over end where the water tumbles.
func _build_carton() -> void:
	var color: Color = CARTON_COLORS[variety % CARTON_COLORS.size()]
	var side: float = 0.055
	var tall: float = 0.095
	if Props.has_generated(&"junk_carton"):
		# With its straw still in it.
		_add_model(
			&"junk_carton", Vector3(side, 0.127, side), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, 0.016)),
			color, Vector2(-0.034, 0.0), Color(0.95, 0.94, 0.9), 0.006,
		)
	else:
		_build_plain_carton(side, tall, color)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(side, side, tall + side * 0.3)
	_add_shape(shape, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, side * 0.15)))
	float_depth = side
	volume = side * side * tall * 0.9
	float_points = PackedVector3Array([
		Vector3(side * 0.35, 0.0, tall * 0.4), Vector3(-side * 0.35, 0.0, tall * 0.4),
		Vector3(side * 0.35, 0.0, -tall * 0.4), Vector3(-side * 0.35, 0.0, -tall * 0.4),
	])


## The carton built in code: a box with a folded top.
func _build_plain_carton(side: float, tall: float, color: Color) -> void:
	var card: ShaderMaterial = PartLook.look(PartLook.WAX, color)
	var laid: Basis = Basis(Vector3.RIGHT, PI * 0.5)
	var body: BoxMesh = BoxMesh.new()
	body.size = Vector3(side, tall, side)
	body.material = card
	_add_mesh(body, Transform3D(laid, Vector3.ZERO))
	var band: BoxMesh = BoxMesh.new()
	band.size = Vector3(side + 0.0008, tall * 0.3, side + 0.0008)
	band.material = PartLook.look(PartLook.WAX, Color(0.95, 0.94, 0.9))
	_add_mesh(band, Transform3D(laid, Vector3(0.0, 0.0, tall * 0.1)))
	var top: PrismMesh = PrismMesh.new()
	top.size = Vector3(side, side * 0.45, side)
	top.material = card
	_add_mesh(top, Transform3D(laid, Vector3(0.0, 0.0, tall * 0.5 + side * 0.225)))


## A paper boat somebody further up the street let go of, folded from
## coloured paper. It is made of the same paper as yours: it soaks, and
## in the end it goes under.
func _build_paper_boat() -> void:
	var size: Vector3 = Vector3(0.06, 0.024, 0.13)
	var scene: PackedScene = load("res://art/models/paper_boat.glb") as PackedScene
	var source: Node = scene.instantiate()
	var found: Array[Node] = source.find_children("*", "MeshInstance3D", true, false)
	_folded = PartLook.paper_look(FOLDED_COLORS[variety % FOLDED_COLORS.size()])
	if not found.is_empty():
		var hull: MeshInstance3D = MeshInstance3D.new()
		hull.mesh = (found[0] as MeshInstance3D).mesh
		hull.material_override = _folded
		# The model was made 0.065 wide, 0.026 high and 0.15 long, keel at the origin.
		hull.transform = Transform3D(Basis.from_scale(size / Vector3(0.065, 0.026, 0.15)), Vector3(0.0, -size.y * 0.5, 0.0))
		add_child(hull)
	source.free()
	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		Vector3(0.0, -size.y * 0.5, -size.z * 0.28), Vector3(0.0, -size.y * 0.5, size.z * 0.28),
		Vector3(-size.x * 0.25, -size.y * 0.5, 0.0), Vector3(size.x * 0.25, -size.y * 0.5, 0.0),
		Vector3(0.0, size.y * 0.9, -size.z * 0.5), Vector3(0.0, size.y * 0.9, size.z * 0.5),
		Vector3(-size.x * 0.5, size.y * 0.5, 0.0), Vector3(size.x * 0.5, size.y * 0.5, 0.0),
	])
	_add_shape(shape, Transform3D.IDENTITY)
	float_depth = size.y
	var rim_area: float = size.z * size.x * 0.5
	var bottom_area: float = rim_area * 0.275
	volume = size.y / 3.0 * (rim_area + bottom_area + sqrt(rim_area * bottom_area))
	windage = size.z * size.y * 1.7
	float_points = PackedVector3Array([
		Vector3(0.0, 0.0, -size.z * 0.4), Vector3(0.0, 0.0, size.z * 0.4),
		Vector3(-size.x * 0.42, 0.0, 0.0), Vector3(size.x * 0.42, 0.0, 0.0),
	])


## A can or a cup, lying on its side. [param flooded] is the share of its
## volume that still keeps water out: all of it for a sealed can, little for
## an open cup.
func _build_tube(
	prop: StringName, top_radius: float, bottom_radius: float, height: float, color: Color, flooded: float
) -> void:
	# The model stands upright. Lay it along the body's length, which is Z.
	var laid: Transform3D = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	if Props.has_generated(&"junk_can"):
		if prop == &"soda_can":
			_add_model(&"junk_can", Vector3(0.066, height, 0.066), laid, color, Vector2(-0.016, 0.012), Color(0.93, 0.92, 0.88), 0.013)
		else:
			_add_model(&"junk_cup", Vector3(top_radius * 2.05, height, top_radius * 2.05), laid, color, Vector2(-0.012, 0.012), Color(0.94, 0.93, 0.89))
	else:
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


## Shows a generated model at this size, its plain parts in this colour,
## with a band of a second colour printed round it between two heights.
func _add_model(
	prop: StringName, size: Vector3, placed: Transform3D, color: Color = Color.WHITE,
	band: Vector2 = Vector2.ZERO, second: Color = Color.WHITE, swoop: float = 0.0,
) -> MeshInstance3D:
	var instance: MeshInstance3D = Props.instance(prop)
	var box: AABB = instance.mesh.get_aabb()
	var fit: Basis = Basis.from_scale(size / box.size)
	instance.transform = placed * Transform3D(fit, -(fit * box.get_center()))
	var key: String = "%s %s %s" % [prop, color.to_html(), second.to_html()]
	if not _paints.has(key):
		var paint: ShaderMaterial = PartLook.pictured(prop, color)
		paint.set_shader_parameter(&"band", band)
		paint.set_shader_parameter(&"band_color", second)
		paint.set_shader_parameter(&"swoop", swoop)
		_paints[key] = paint
	instance.material_override = _paints[key]
	add_child(instance)
	return instance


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
