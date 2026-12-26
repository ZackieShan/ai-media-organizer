class_name PartLook
extends RefCounted
## Builds what a boat part looks like: its shape, and what it is made of. Used by the
## boat in the water and by the build bench, so a part looks the same in
## both. Every part is built lying along -Z with its middle at the origin.

const SURFACE: Shader = preload("res://boat/part_surface.gdshader")
const MATCH_HEAD: Color = Color(0.55, 0.08, 0.07)
## The pale wood at a twig's broken end.
const PITH: Color = Color(0.78, 0.68, 0.5)
## What a part is made of, as the shader numbers them.
const BARK: int = 0
const WOOD: int = 1
const CORK: int = 2
const PLASTIC: int = 3
const LEAF: int = 4
const MATCH: int = 5


## A whole boat as it lies on the bench: every part and every lashing.
static func build_design(design: BoatDesign) -> Node3D:
	var root: Node3D = Node3D.new()
	for index: int in design.count():
		var part: Node3D = build(design.kinds[index], index)
		part.transform = Transform3D(design.basis(index), design.middle(index))
		root.add_child(part)
	for index: int in design.lashings.size():
		var wrap: Node3D = lashing(design.lashing_ties[index])
		wrap.position = design.lashing_spot(index)
		root.add_child(wrap)
	return root


static func build(kind: BoatPart, variety: int = 0) -> Node3D:
	var root: Node3D = Node3D.new()
	var looks: Array[ShaderMaterial] = []
	root.set_meta(&"looks", looks)
	match kind.shape:
		BoatPart.Shape.STICK:
			if kind.look == &"straw":
				# A drinking straw: a thin plastic tube with a stripe wound round it.
				var tube: CylinderMesh = _rod(kind.width * 0.5, kind.length, _stuff(looks, PLASTIC, kind.color))
				tube.radial_segments = 20
				_add(root, tube, Basis(Vector3.RIGHT, PI * 0.5))
				var stripes: int = 9
				for stripe: int in stripes:
					var band: CylinderMesh = _rod(
						kind.width * 0.5 + 0.00012, kind.length / float(stripes) * 0.42, _stuff(looks, PLASTIC, Color(0.95, 0.95, 0.93))
					)
					band.radial_segments = 20
					band.cap_top = false
					band.cap_bottom = false
					_add(
						root, band, Basis(Vector3.RIGHT, PI * 0.5),
						Vector3(0.0, 0.0, (float(stripe) + 0.5) / float(stripes) * kind.length - kind.length * 0.5),
					)
			elif kind.width < 0.004:
				# A matchstick: a square splint with a head.
				var splint: BoxMesh = BoxMesh.new()
				splint.size = Vector3(kind.width, kind.height, kind.length)
				splint.material = _stuff(looks, WOOD, kind.color)
				_add(root, splint)
				var head: SphereMesh = SphereMesh.new()
				head.radius = kind.width * 0.85
				head.height = kind.width * 2.6
				head.radial_segments = 12
				head.rings = 6
				head.material = _stuff(looks, MATCH, MATCH_HEAD)
				_add(root, head, Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, -kind.length * 0.5))
			else:
				_add(root, twig_mesh(kind.length, kind.width * 0.5, variety, _stuff(looks, BARK, kind.color), _stuff(looks, WOOD, PITH)))
		BoatPart.Shape.PLANK:
			var wood: ShaderMaterial = _stuff(looks, WOOD, kind.color)
			var strip: BoxMesh = BoxMesh.new()
			strip.size = Vector3(kind.width, kind.height, kind.length - kind.width)
			strip.material = wood
			_add(root, strip)
			for end: float in [-1.0, 1.0]:
				_add(
					root, _rod(kind.width * 0.5, kind.height, wood), Basis.IDENTITY,
					Vector3(0.0, 0.0, end * (kind.length - kind.width) * 0.5),
				)
		BoatPart.Shape.CAP when kind.look == &"walnut":
			# Half a walnut shell, hollow side up: a ridged bowl with a pale inside.
			var outside: SphereMesh = SphereMesh.new()
			outside.radius = kind.width * 0.5
			outside.height = kind.height
			outside.is_hemisphere = true
			outside.radial_segments = 28
			outside.rings = 10
			outside.material = _stuff(looks, BARK, kind.color)
			var upside_down: Basis = Basis(Vector3.RIGHT, PI).scaled(Vector3(0.86, 1.0, 1.0))
			_add(root, outside, upside_down, Vector3(0.0, kind.height * 0.5, 0.0))
			var inside: SphereMesh = outside.duplicate() as SphereMesh
			inside.radius = kind.width * 0.5 - 0.0015
			inside.height = kind.height - 0.0015
			inside.flip_faces = true
			inside.material = _stuff(looks, WOOD, kind.color.lightened(0.45))
			_add(root, inside, upside_down, Vector3(0.0, kind.height * 0.5, 0.0))
		BoatPart.Shape.CAP:
			# Open side up, the way it floats.
			var plastic: ShaderMaterial = _stuff(looks, PLASTIC, kind.color)
			var wall: CylinderMesh = CylinderMesh.new()
			wall.top_radius = kind.width * 0.5
			wall.bottom_radius = kind.width * 0.48
			wall.height = kind.height
			wall.radial_segments = 48
			wall.cap_top = false
			wall.material = plastic
			_add(root, wall)
			var lip: TorusMesh = TorusMesh.new()
			lip.outer_radius = kind.width * 0.5 + 0.0004
			lip.inner_radius = kind.width * 0.5 - 0.0008
			lip.rings = 48
			lip.ring_segments = 8
			lip.material = plastic
			_add(root, lip, Basis.IDENTITY, Vector3(0.0, kind.height * 0.5, 0.0))
		BoatPart.Shape.CORK:
			var cork: CylinderMesh = _rod(kind.width * 0.5, kind.length, _stuff(looks, CORK, kind.color))
			cork.radial_segments = 28
			cork.top_radius = kind.width * 0.47
			_add(root, cork, Basis(Vector3.RIGHT, PI * 0.5))
		BoatPart.Shape.SAIL:
			_add(root, _rod(0.0011, kind.height, _stuff(looks, WOOD, Color(0.9, 0.8, 0.58), true)))
			# A leaf: a pointed oval, cupped a little, standing across the boat.
			var leaf: SurfaceTool = SurfaceTool.new()
			leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
			var feather: bool = kind.look == &"feather"
			var half_width: float = sqrt(kind.sail_area) * (0.3 if feather else 0.42)
			var tall: float = kind.height * (0.9 if feather else 0.82)
			var rim: PackedVector3Array = PackedVector3Array()
			for step: int in 25:
				var along: float = float(step) / 24.0
				var bulge: float = pow(sin(along * PI), 0.8) * (1.0 - 0.45 * along)
				if feather:
					# A feather is widest a third of the way up and comes to a soft point.
					bulge = pow(sin(pow(along, 0.7) * PI), 0.5) * (1.0 - 0.3 * along)
				rim.append(Vector3(half_width * bulge, (along - 0.5) * tall, 0.005 * sin(along * PI)))
			for step: int in 24:
				for side: float in [-1.0, 1.0]:
					var a: Vector3 = Vector3(0.0, rim[step].y, -0.003)
					var b: Vector3 = Vector3(0.0, rim[step + 1].y, -0.003)
					var c: Vector3 = Vector3(side * rim[step].x, rim[step].y, rim[step].z)
					var d: Vector3 = Vector3(side * rim[step + 1].x, rim[step + 1].y, rim[step + 1].z)
					for corner: Vector3 in [a, c, d, a, d, b] if side > 0.0 else [a, d, c, a, b, d]:
						leaf.set_smooth_group(0)
						leaf.add_vertex(corner)
			leaf.generate_normals()
			leaf.set_material(_stuff(looks, LEAF, kind.color))
			_add(root, leaf.commit(), Basis.IDENTITY, Vector3(0.0, kind.height * 0.08, 0.0))
	return root


## A twig: not straight, not round, not the same thickness all along, with
## a pale broken end. No two are alike.
static func twig_mesh(length: float, radius: float, variety: int, bark: Material, pith: Material) -> ArrayMesh:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 1000 + variety * 37
	var rings: int = 14
	var sides: int = 10
	var bend: Vector2 = Vector2(random.randf_range(-1.0, 1.0), random.randf_range(-0.3, 0.3)) * radius * 0.35
	var knot_at: float = random.randf_range(0.25, 0.75)
	var middles: PackedVector3Array = PackedVector3Array()
	var widths: PackedFloat32Array = PackedFloat32Array()
	for ring: int in rings + 1:
		var along: float = float(ring) / float(rings)
		var sway: float = sin(along * PI)
		middles.append(Vector3(bend.x * sway, bend.y * sway, (along - 0.5) * length))
		var knot: float = exp(-pow((along - knot_at) * 14.0, 2.0)) * 0.22
		widths.append(radius * (lerpf(1.0, 0.8, along) + knot + random.randf_range(-0.05, 0.05)))
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: int in rings:
		for side: int in sides:
			var corners: Array[Vector3] = []
			var normals: Array[Vector3] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var angle: float = TAU * float(side + corner.x) / float(sides)
				var out: Vector3 = Vector3(cos(angle), sin(angle), 0.0)
				corners.append(middles[ring + corner.y] + out * widths[ring + corner.y])
				normals.append(out)
			for index: int in [0, 1, 2, 0, 2, 3]:
				surface.set_normal(normals[index])
				surface.add_vertex(corners[index])
	surface.set_material(bark)
	var mesh: ArrayMesh = surface.commit()
	# The broken ends.
	var ends: SurfaceTool = SurfaceTool.new()
	ends.begin(Mesh.PRIMITIVE_TRIANGLES)
	for end: int in [0, rings]:
		var facing: Vector3 = Vector3(0.0, 0.0, -1.0 if end == 0 else 1.0)
		for side: int in sides:
			var from: float = TAU * float(side) / float(sides)
			var to: float = TAU * float(side + 1) / float(sides)
			var a: Vector3 = middles[end] + Vector3(cos(from), sin(from), 0.0) * widths[end]
			var b: Vector3 = middles[end] + Vector3(cos(to), sin(to), 0.0) * widths[end]
			for corner: Vector3 in [middles[end], a, b] if end == 0 else [middles[end], b, a]:
				ends.set_normal(facing)
				ends.add_vertex(corner)
	ends.set_material(pith)
	ends.commit(mesh)
	return mesh


## A leaf lying in the XY plane with its stem at the bottom: a pointed
## oval, cupped along its midrib. For fallen leaves anywhere in the game.
static func leaf_mesh(half_width: float, tall: float, cup: float) -> ArrayMesh:
	var leaf: SurfaceTool = SurfaceTool.new()
	leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim: PackedVector3Array = PackedVector3Array()
	for step: int in 17:
		var along: float = float(step) / 16.0
		var bulge: float = pow(sin(along * PI), 0.8) * (1.0 - 0.45 * along)
		rim.append(Vector3(half_width * bulge, (along - 0.5) * tall, cup * sin(along * PI)))
	for step: int in 16:
		for side: float in [-1.0, 1.0]:
			var a: Vector3 = Vector3(0.0, rim[step].y, 0.0)
			var b: Vector3 = Vector3(0.0, rim[step + 1].y, 0.0)
			var c: Vector3 = Vector3(side * rim[step].x, rim[step].y, rim[step].z)
			var d: Vector3 = Vector3(side * rim[step + 1].x, rim[step + 1].y, rim[step + 1].z)
			for corner: Vector3 in [a, c, d, a, d, b] if side > 0.0 else [a, d, c, a, b, d]:
				leaf.set_smooth_group(0)
				leaf.add_vertex(corner)
	leaf.generate_normals()
	return leaf.commit()


## What a fallen leaf of this colour is made of.
static func leaf_look(color: Color, soak: float = 0.0) -> ShaderMaterial:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SURFACE
	look.set_shader_parameter(&"stuff", LEAF)
	look.set_shader_parameter(&"color", color)
	look.set_shader_parameter(&"soak", soak)
	return look


## One of the things parts are made of (BARK, WOOD and so on) in a colour,
## for anything else in the game made of the same stuff.
static func look(stuff: int, color: Color) -> ShaderMaterial:
	return _stuff([], stuff, color)


## One of the materials parts are made of, remembered so it can be soaked and tinted.
static func _stuff(looks: Array[ShaderMaterial], stuff: int, color: Color, upright: bool = false) -> ShaderMaterial:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SURFACE
	look.set_shader_parameter(&"stuff", stuff)
	look.set_shader_parameter(&"color", color)
	look.set_shader_parameter(&"upright", 1.0 if upright else 0.0)
	looks.append(look)
	return look


## A lashing: a wrap of string, or a blob of glue.
static func lashing(tie: Binder) -> Node3D:
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = tie.color if tie != null else Color(0.85, 0.82, 0.75)
	var wrap: MeshInstance3D = MeshInstance3D.new()
	if tie != null and tie.brittle:
		var blob: SphereMesh = SphereMesh.new()
		blob.radius = 0.0028
		blob.height = 0.003
		blob.radial_segments = 10
		blob.rings = 5
		look.roughness = 0.08
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.albedo_color.a = 0.75
		blob.material = look
		wrap.mesh = blob
	else:
		var turns: TorusMesh = TorusMesh.new()
		turns.inner_radius = 0.0022
		turns.outer_radius = 0.0036
		turns.rings = 12
		turns.ring_segments = 6
		look.roughness = 0.9
		turns.material = look
		wrap.mesh = turns
		wrap.scale = Vector3(1.0, 0.8, 1.0)
	wrap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return wrap


## Darkens a part as it soaks.
static func show_soak(part: Node3D, soak: float) -> void:
	var looks: Array[ShaderMaterial] = part.get_meta(&"looks")
	for look: ShaderMaterial in looks:
		look.set_shader_parameter(&"soak", soak)


## Hangs a part askew, the way one does that has worked loose in its
## lashings. Each part goes its own way. Pass false to set it straight.
static func show_loose(part: Node3D, home: Transform3D, loose: bool, variety: int, lean: float) -> void:
	if not loose:
		part.transform = home
		return
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = variety * 7919 + 13
	var side: float = 1.0 if random.randf() < 0.5 else -1.0
	var skew: Basis = Basis(Vector3.UP, side * lean * random.randf_range(0.7, 1.3))
	skew = skew.rotated(Vector3.RIGHT, lean * random.randf_range(-0.35, 0.35))
	part.transform = Transform3D(home.basis * skew, home.origin + home.basis.y * 0.0006)


## Fills a swamped cap with water, or empties it again.
static func show_flooded(part: Node3D, kind: BoatPart, flooded: bool) -> void:
	var pool: MeshInstance3D = part.get_node_or_null(^"Pool") as MeshInstance3D
	if not flooded:
		if pool != null:
			pool.queue_free()
		return
	if pool != null:
		return
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = kind.width * 0.46
	disc.bottom_radius = kind.width * 0.44
	disc.height = kind.height * 0.8
	disc.radial_segments = 24
	var water: StandardMaterial3D = StandardMaterial3D.new()
	water.albedo_color = Color(0.24, 0.3, 0.32, 0.82)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.04
	water.metallic_specular = 0.9
	disc.material = water
	pool = MeshInstance3D.new()
	pool.name = &"Pool"
	pool.mesh = disc
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.add_child(pool)


## Tints a part, for the build bench: what is being held, what cannot go there.
static func tint(part: Node3D, with: Color, amount: float) -> void:
	var looks: Array[ShaderMaterial] = part.get_meta(&"looks")
	for look: ShaderMaterial in looks:
		look.set_shader_parameter(&"tint", with)
		look.set_shader_parameter(&"tint_amount", amount)


## The solid shape of a part, for bumping into things.
static func shape(kind: BoatPart) -> Shape3D:
	if kind.shape == BoatPart.Shape.CAP:
		var round_shape: CylinderShape3D = CylinderShape3D.new()
		round_shape.radius = kind.width * 0.5
		round_shape.height = kind.height
		return round_shape
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(kind.width, kind.height, kind.length)
	return box


static func _rod(radius: float, length: float, look: Material) -> CylinderMesh:
	var rod: CylinderMesh = CylinderMesh.new()
	rod.top_radius = radius
	rod.bottom_radius = radius
	rod.height = length
	rod.radial_segments = 12
	rod.rings = 1
	rod.material = look
	return rod


static func _add(root: Node3D, mesh: Mesh, turned: Basis = Basis.IDENTITY, at: Vector3 = Vector3.ZERO) -> void:
	var piece: MeshInstance3D = MeshInstance3D.new()
	piece.mesh = mesh
	piece.transform = Transform3D(turned, at)
	root.add_child(piece)
