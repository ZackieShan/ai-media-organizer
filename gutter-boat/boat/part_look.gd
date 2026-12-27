class_name PartLook
extends RefCounted
## Builds what a boat part looks like: its shape, and what it is made of. Used by the
## boat in the water and by the build bench, so a part looks the same in
## both. Every part is built lying along -Z with its middle at the origin.

const SURFACE: Shader = preload("res://boat/part_surface.gdshader")
const PAPER_SURFACE: Shader = preload("res://boat/paper.gdshader")
const GENERATED_SURFACE: Shader = preload("res://boat/generated_part.gdshader")
const LEAF_SURFACE: Shader = preload("res://boat/leaf.gdshader")
const LEAF_SHEET: Texture2D = preload("res://art/textures/leaves.png")
const ICE_SURFACE: Shader = preload("res://boat/ice.gdshader")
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
const SUGAR: int = 6
const SPONGE: int = 7
const FOIL: int = 8
const WAX: int = 9
const SOAP: int = 10
const METAL: int = 11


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


## The look of one part. [param lights] is true for a part on a boat in
## the water, whose candle or glow stick should light what is round it.
static func build(kind: BoatPart, variety: int = 0, lights: bool = false) -> Node3D:
	var root: Node3D = Node3D.new()
	var looks: Array[ShaderMaterial] = []
	root.set_meta(&"looks", looks)
	var generated: StringName = model_of(kind, variety)
	if Props.has_generated(generated):
		_build_generated(root, looks, kind, generated, lights)
		return root
	match kind.shape:
		BoatPart.Shape.STICK when kind.look == &"glow":
			_build_glow_stick(root, kind, lights)
		BoatPart.Shape.PLANK when kind.look == &"bark":
			_add(root, bark_mesh(kind, variety, _stuff(looks, BARK, kind.color)))
		BoatPart.Shape.CAP when kind.look == &"tealight":
			_build_tea_light(root, looks, kind, lights)
		BoatPart.Shape.CORK when kind.look == &"marble":
			_build_marble(root, looks, kind)
		BoatPart.Shape.CORK when kind.look == &"balloon":
			# A party balloon, blown up small, with its knot at the back.
			var rubber: ShaderMaterial = _stuff(looks, PLASTIC, kind.color)
			_blob(root, Vector3(kind.width, kind.height * 0.96, kind.length * 0.94), rubber)
			_limb(root, Vector3(0.0, 0.0, kind.length * 0.46), Vector3(0.0, 0.0, kind.length * 0.53), 0.004, rubber, 0.0015)
			_blob(root, Vector3(0.005, 0.005, 0.003), rubber, Vector3(0.0, 0.0, kind.length * 0.535))
		BoatPart.Shape.FIGURE when Props.has_generated(kind.look):
			# A generated model, fitted to this part's size and facing down -Z.
			_add(root, Props.mesh(kind.look))
		BoatPart.Shape.FIGURE:
			match kind.look:
				&"candle":
					_build_candle(root, looks, kind, lights)
				&"soldier":
					_build_soldier(root, looks, kind)
				&"dinosaur":
					_build_dinosaur(root, looks, kind)
				&"snail":
					_build_snail(root, looks, kind)
				&"ladybird":
					_build_ladybird(root, looks, kind)
				_:
					var block: BoxMesh = BoxMesh.new()
					block.size = Vector3(kind.width, kind.height, kind.length)
					block.material = _stuff(looks, PLASTIC, kind.color)
					_add(root, block)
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
			elif kind.look == &"crayon":
				# A wax crayon: a paper wrapper round its middle and a worn point.
				var wax: ShaderMaterial = _stuff(looks, WAX, kind.color)
				var stub: CylinderMesh = _rod(kind.width * 0.5, kind.length * 0.86, wax)
				stub.radial_segments = 20
				_add(root, stub, Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, kind.length * 0.07))
				var point: CylinderMesh = _rod(kind.width * 0.5, kind.length * 0.14, wax)
				point.radial_segments = 20
				point.bottom_radius = kind.width * 0.16
				_add(root, point, Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, -kind.length * 0.43))
				var wrapper: CylinderMesh = _rod(kind.width * 0.5 + 0.00015, kind.length * 0.6, _paper(looks, kind.color.lerp(Color.WHITE, 0.55)))
				wrapper.radial_segments = 20
				wrapper.cap_top = false
				wrapper.cap_bottom = false
				_add(root, wrapper, Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, kind.length * 0.1))
			elif kind.look == &"pencil":
				# A pencil: six sides of yellow paint, a cut point, a band of tin and a rubber.
				var paint: ShaderMaterial = _stuff(looks, WAX, kind.color)
				var barrel: CylinderMesh = _rod(kind.width * 0.5, kind.length * 0.8, paint)
				barrel.radial_segments = 6
				_add(root, barrel, Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, kind.length * 0.02))
				var cut: CylinderMesh = _rod(kind.width * 0.5, kind.length * 0.1, _stuff(looks, WOOD, Color(0.86, 0.7, 0.5)))
				cut.radial_segments = 6
				cut.bottom_radius = kind.width * 0.14
				_add(root, cut, Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, -kind.length * 0.43))
				var lead: CylinderMesh = _rod(kind.width * 0.14, kind.length * 0.025, _stuff(looks, MATCH, Color(0.12, 0.12, 0.13)))
				lead.bottom_radius = 0.0002
				_add(root, lead, Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, -kind.length * 0.49))
				var band: CylinderMesh = _rod(kind.width * 0.52, kind.length * 0.05, _stuff(looks, METAL, Color(0.75, 0.72, 0.6)))
				_add(root, band, Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, kind.length * 0.44))
				var rubber: CylinderMesh = _rod(kind.width * 0.48, kind.length * 0.04, _stuff(looks, SOAP, Color(0.9, 0.55, 0.55)))
				_add(root, rubber, Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, kind.length * 0.48))
			else:
				_add(root, twig_mesh(kind.length, kind.width * 0.5, variety, _stuff(looks, BARK, kind.color), _stuff(looks, WOOD, PITH)))
		BoatPart.Shape.PLANK when kind.look == &"paper" or kind.look == &"tissue":
			# A sheet lying flat. It is drawn a little thicker than it is, or it would not show.
			var sheet: BoxMesh = BoxMesh.new()
			sheet.size = Vector3(kind.width, maxf(kind.height * 0.5, 0.0004), kind.length)
			sheet.subdivide_width = 6
			sheet.subdivide_depth = 6
			var paper: ShaderMaterial = _paper(looks, kind.color)
			paper.set_shader_parameter(&"lies_flat", 1.0)
			paper.set_shader_parameter(&"half_size", Vector3(kind.width, kind.height, kind.length) * 0.5)
			paper.set_shader_parameter(&"tissue", 1.0 if kind.look == &"tissue" else 0.0)
			sheet.material = paper
			_add(root, sheet)
		BoatPart.Shape.PLANK when kind.look == &"ice":
			var cube: BoxMesh = BoxMesh.new()
			cube.size = Vector3(kind.width, kind.height, kind.length)
			var ice: ShaderMaterial = ShaderMaterial.new()
			ice.shader = ICE_SURFACE
			ice.set_shader_parameter(&"color", kind.color)
			ice.set_shader_parameter(&"half_size", cube.size * 0.5)
			looks.append(ice)
			cube.material = ice
			_add(root, cube)
		BoatPart.Shape.PLANK when kind.look == &"sugar" or kind.look == &"sponge":
			var block: BoxMesh = BoxMesh.new()
			block.size = Vector3(kind.width, kind.height, kind.length)
			block.material = _stuff(looks, SUGAR if kind.look == &"sugar" else SPONGE, kind.color)
			_add(root, block)
		BoatPart.Shape.PLANK when kind.look == &"soap":
			# A worn sliver of soap: all its corners gone.
			var sliver: SphereMesh = SphereMesh.new()
			sliver.radius = 0.5
			sliver.height = 1.0
			sliver.radial_segments = 24
			sliver.rings = 12
			sliver.material = _stuff(looks, SOAP, kind.color)
			_add(root, sliver, Basis.from_scale(Vector3(kind.width, kind.height, kind.length)))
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
			# Open side up, the way it floats. Plastic for a bottle cap, pressed
			# foil for a dish with flared sides, tin for a jar lid.
			var stuff: int = PLASTIC
			var flare: float = 0.96
			if kind.look == &"foil":
				stuff = FOIL
				flare = 0.7
			elif kind.look == &"lid":
				stuff = METAL
			var plastic: ShaderMaterial = _stuff(looks, stuff, kind.color)
			var wall: CylinderMesh = CylinderMesh.new()
			wall.top_radius = kind.width * 0.5
			wall.bottom_radius = kind.width * 0.5 * flare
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
		BoatPart.Shape.CORK when kind.look == &"ball":
			# A table tennis ball.
			var ball: SphereMesh = SphereMesh.new()
			ball.radius = kind.width * 0.5
			ball.height = kind.width
			ball.radial_segments = 32
			ball.rings = 16
			ball.material = _stuff(looks, WAX, kind.color)
			_add(root, ball)
		BoatPart.Shape.SAIL when kind.look == &"paper" or kind.look == &"umbrella":
			_add(root, _rod(0.0011, kind.height, _stuff(looks, WOOD, Color(0.9, 0.8, 0.58), true)))
			var paper: ShaderMaterial = _paper(looks, kind.color)
			if kind.look == &"umbrella":
				# A paper parasol off a drink: a shallow cone on a cocktail stick.
				var top: CylinderMesh = CylinderMesh.new()
				top.top_radius = 0.0006
				top.bottom_radius = sqrt(kind.sail_area / PI) * 1.15
				top.height = kind.height * 0.22
				top.radial_segments = 16
				top.cap_bottom = false
				top.material = paper
				_add(root, top, Basis.IDENTITY, Vector3(0.0, kind.height * 0.36, 0.0))
				_call_last(root, PartMotion.CLOTH)
			else:
				# A square of paper on a stick, bellied a little by the wind.
				var across: float = sqrt(kind.sail_area) * 0.9
				var tall: float = kind.sail_area / across
				var cloth: SurfaceTool = SurfaceTool.new()
				cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
				var steps: int = 8
				for row: int in steps:
					for column: int in steps:
						var corners: Array[Vector3] = []
						for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
							var u: float = float(column + corner.x) / float(steps)
							var v: float = float(row + corner.y) / float(steps)
							corners.append(Vector3((u - 0.5) * across, (v - 0.5) * tall, -0.006 * sin(u * PI) * sin(v * PI) - 0.0015))
						for index: int in [0, 1, 2, 0, 2, 3]:
							cloth.set_smooth_group(0)
							cloth.add_vertex(corners[index])
				cloth.generate_normals()
				cloth.set_material(paper)
				_add(root, cloth.commit(), Basis.IDENTITY, Vector3(0.0, kind.height * 0.5 - tall * 0.5 - 0.002, 0.0))
				_call_last(root, PartMotion.CLOTH)
		BoatPart.Shape.CORK:
			var cork: CylinderMesh = _rod(kind.width * 0.5, kind.length, _stuff(looks, CORK, kind.color))
			cork.radial_segments = 28
			cork.top_radius = kind.width * 0.47
			_add(root, cork, Basis(Vector3.RIGHT, PI * 0.5))
		BoatPart.Shape.SAIL:
			_add(root, _rod(0.0011, kind.height, _stuff(looks, WOOD, Color(0.9, 0.8, 0.58), true)))
			# A leaf, cupped a little, standing across the boat.
			var leaf: ArrayMesh = leaf_mesh(sqrt(kind.sail_area) * 0.42, kind.height * 0.86, 0.006)
			var green: ShaderMaterial = leaf_look(kind.color)
			looks.append(green)
			leaf.surface_set_material(0, green)
			_add(root, leaf, Basis.IDENTITY, Vector3(0.0, kind.height * 0.08, -0.002))
			_call_last(root, PartMotion.CLOTH)
	return root


## A birthday candle: a thin stick of coloured wax with a pale stripe
## wound up it, a wick, and a flame.
static func _build_candle(root: Node3D, looks: Array[ShaderMaterial], kind: BoatPart, lights: bool) -> void:
	var floor: float = -kind.height * 0.5
	var wax: ShaderMaterial = _stuff(looks, WAX, kind.color)
	var pale: ShaderMaterial = _stuff(looks, WAX, kind.color.lerp(Color.WHITE, 0.8))
	var stick: CylinderMesh = _rod(kind.width * 0.5, kind.height * 0.82, wax)
	stick.radial_segments = 16
	_add(root, stick, Basis.IDENTITY, Vector3(0.0, floor + kind.height * 0.41, 0.0))
	for band: int in 6:
		var ring: CylinderMesh = _rod(kind.width * 0.5 + 0.00012, kind.height * 0.045, pale)
		ring.radial_segments = 16
		ring.cap_top = false
		ring.cap_bottom = false
		_add(root, ring, Basis.IDENTITY, Vector3(0.0, floor + kind.height * (0.09 + 0.125 * float(band)), 0.0))
	_add(root, _rod(0.00035, kind.height * 0.05, _stuff(looks, MATCH, Color(0.05, 0.05, 0.05))), Basis.IDENTITY, Vector3(0.0, floor + kind.height * 0.845, 0.0))
	var flame: Flame = Flame.new(0.011, lights)
	flame.position = Vector3(0.0, floor + kind.height * 0.86, 0.0)
	root.add_child(flame)


## A tea light: a foil cup of white wax, a wick, and a flame.
static func _build_tea_light(root: Node3D, looks: Array[ShaderMaterial], kind: BoatPart, lights: bool) -> void:
	var half: float = kind.height * 0.5
	var foil: ShaderMaterial = _stuff(looks, FOIL, Color(0.8, 0.81, 0.83))
	var cup: CylinderMesh = _rod(kind.width * 0.5, kind.height, foil)
	cup.radial_segments = 28
	_add(root, cup)
	var rim: TorusMesh = TorusMesh.new()
	rim.outer_radius = kind.width * 0.5
	rim.inner_radius = kind.width * 0.5 - 0.0012
	rim.rings = 28
	rim.ring_segments = 6
	rim.material = foil
	_add(root, rim, Basis.IDENTITY, Vector3(0.0, half, 0.0))
	var wax: CylinderMesh = _rod(kind.width * 0.5 - 0.0009, 0.0006, _stuff(looks, WAX, kind.color))
	wax.radial_segments = 28
	_add(root, wax, Basis.IDENTITY, Vector3(0.0, half + 0.0001, 0.0))
	_add(root, _rod(0.0004, 0.003, _stuff(looks, MATCH, Color(0.05, 0.05, 0.05))), Basis.IDENTITY, Vector3(0.0, half + 0.0015, 0.0))
	var flame: Flame = Flame.new(0.012, lights)
	flame.position = Vector3(0.0, half + 0.002, 0.0)
	root.add_child(flame)


## A glass marble with a twist of colour inside it.
static func _build_marble(root: Node3D, looks: Array[ShaderMaterial], kind: BoatPart) -> void:
	var twist: ShaderMaterial = _stuff(looks, PLASTIC, kind.color)
	for turn: int in 3:
		_blob(
			root, Vector3(kind.width * 0.62, kind.width * 0.1, kind.width * 0.3), twist, Vector3.ZERO,
			Basis(Vector3(0.3, 1.0, 0.2).normalized(), float(turn) * PI / 3.0) * Basis(Vector3.RIGHT, 0.5),
		)
	var glass: StandardMaterial3D = StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.78, 0.92, 0.95, 0.3)
	glass.roughness = 0.03
	glass.metallic_specular = 1.0
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = kind.width * 0.5
	ball.height = kind.width
	ball.radial_segments = 28
	ball.rings = 14
	ball.material = glass
	_add(root, ball)


## A glow stick: a plastic tube that shines green by itself.
static func _build_glow_stick(root: Node3D, kind: BoatPart, lights: bool) -> void:
	var shine: StandardMaterial3D = StandardMaterial3D.new()
	# Mostly its own light: little of a candle's comes back off it, so it stays green beside one.
	shine.albedo_color = kind.color.darkened(0.45)
	shine.emission_enabled = true
	shine.emission = kind.color
	shine.emission_energy_multiplier = Flame.glow_shine
	shine.roughness = 0.25
	var tube: CylinderMesh = _rod(kind.width * 0.5, kind.length - kind.width, shine)
	tube.radial_segments = 16
	_add(root, tube, Basis(Vector3.RIGHT, PI * 0.5))
	for end: float in [-1.0, 1.0]:
		_blob(root, Vector3.ONE * kind.width, shine, Vector3(0.0, 0.0, end * (kind.length - kind.width) * 0.5))
	if not lights:
		return
	# Its light is dim by day and shows after dark and under the culvert, as a candle's does.
	var light: Flame = Flame.glow_of(kind.color)
	root.add_child(light)


## A green plastic army man on his base, rifle across his chest.
static func _build_soldier(root: Node3D, looks: Array[ShaderMaterial], kind: BoatPart) -> void:
	var floor: float = -kind.height * 0.5
	var tall: float = kind.height
	var green: ShaderMaterial = _stuff(looks, PLASTIC, kind.color)
	var base: CylinderMesh = _rod(0.5, 0.0015, green)
	base.radial_segments = 20
	_add(root, base, Basis.from_scale(Vector3(kind.width, 1.0, kind.length * 1.1)), Vector3(0.0, floor + 0.00075, 0.0))
	var hip: float = floor + tall * 0.44
	_limb(root, Vector3(-0.0055, floor + 0.001, -0.003), Vector3(-0.003, hip, 0.0), 0.0026, green)
	_limb(root, Vector3(0.0055, floor + 0.001, 0.003), Vector3(0.003, hip, 0.0), 0.0026, green)
	_blob(root, Vector3(0.0105, 0.004, 0.006), green, Vector3(-0.0055, floor + 0.0028, -0.0045))
	_blob(root, Vector3(0.0105, 0.004, 0.006), green, Vector3(0.0055, floor + 0.0028, 0.0015))
	_blob(root, Vector3(0.0125, tall * 0.36, 0.0082), green, Vector3(0.0, floor + tall * 0.6, 0.0))
	_blob(root, Vector3(0.0072, 0.0078, 0.0074), green, Vector3(0.0, floor + tall * 0.845, -0.0004))
	_blob(root, Vector3(0.0102, 0.0056, 0.0108), green, Vector3(0.0, floor + tall * 0.895, 0.0))
	var shoulder: float = floor + tall * 0.72
	_limb(root, Vector3(0.0064, shoulder, 0.0), Vector3(0.0036, floor + tall * 0.58, -0.0062), 0.0019, green)
	_limb(root, Vector3(-0.0064, shoulder, 0.0), Vector3(-0.002, floor + tall * 0.66, -0.0086), 0.0019, green)
	_limb(root, Vector3(0.0048, floor + tall * 0.54, -0.003), Vector3(-0.0036, floor + tall * 0.74, -0.0135), 0.0011, green)


## A plastic long-necked dinosaur.
static func _build_dinosaur(root: Node3D, looks: Array[ShaderMaterial], kind: BoatPart) -> void:
	var floor: float = -kind.height * 0.5
	var tall: float = kind.height
	var long: float = kind.length
	var hide: ShaderMaterial = _stuff(looks, PLASTIC, kind.color)
	var belly: ShaderMaterial = _stuff(looks, PLASTIC, kind.color.lerp(Color(1.0, 0.95, 0.7), 0.45))
	_blob(root, Vector3(kind.width * 0.95, tall * 0.42, long * 0.44), hide, Vector3(0.0, floor + tall * 0.5, long * 0.02))
	_blob(root, Vector3(kind.width * 0.7, tall * 0.2, long * 0.36), belly, Vector3(0.0, floor + tall * 0.36, long * 0.02))
	for side: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			_limb(
				root, Vector3(side * kind.width * 0.36, floor, end * long * 0.13 + long * 0.02),
				Vector3(side * kind.width * 0.28, floor + tall * 0.45, end * long * 0.11 + long * 0.02), 0.0031, hide,
			)
	_limb(root, Vector3(0.0, floor + tall * 0.58, -long * 0.14), Vector3(0.0, floor + tall * 0.95, -long * 0.37), 0.0034, hide, 0.0022)
	_blob(root, Vector3(0.006, 0.0052, 0.0098), hide, Vector3(0.0, floor + tall * 0.97, -long * 0.415))
	_limb(root, Vector3(0.0, floor + tall * 0.52, long * 0.18), Vector3(0.0, floor + tall * 0.28, long * 0.5), 0.0042, hide, 0.0004)
	var black: ShaderMaterial = _stuff(looks, PLASTIC, Color(0.03, 0.03, 0.03))
	for side: float in [-1.0, 1.0]:
		_blob(root, Vector3.ONE * 0.0013, black, Vector3(side * 0.0025, floor + tall * 1.0, -long * 0.43))


## A garden snail: a coiled shell on a soft foot, eyes out on stalks.
static func _build_snail(root: Node3D, looks: Array[ShaderMaterial], kind: BoatPart) -> void:
	var floor: float = -kind.height * 0.5
	var tall: float = kind.height
	var long: float = kind.length
	var soft: ShaderMaterial = _stuff(looks, SOAP, Color(0.6, 0.53, 0.4))
	var shell: ShaderMaterial = _stuff(looks, WAX, kind.color)
	var band: ShaderMaterial = _stuff(looks, WAX, kind.color.darkened(0.45))
	_blob(root, Vector3(kind.width * 0.5, tall * 0.3, long), soft, Vector3(0.0, floor + tall * 0.15, 0.0))
	_blob(root, Vector3(kind.width * 0.36, tall * 0.3, long * 0.3), soft, Vector3(0.0, floor + tall * 0.3, -long * 0.36))
	var middle: Vector3 = Vector3(0.0, floor + tall * 0.56, long * 0.1)
	_blob(root, Vector3(kind.width * 0.74, tall * 0.84, tall * 0.9), shell, middle)
	# The coil shows as rings on both cheeks of the shell.
	for step: int in 2:
		var coil: TorusMesh = TorusMesh.new()
		coil.outer_radius = tall * (0.4 - 0.17 * float(step))
		coil.inner_radius = coil.outer_radius - tall * 0.07
		coil.rings = 20
		coil.ring_segments = 6
		coil.material = band
		_add(root, coil, Basis(Vector3.FORWARD, PI * 0.5) * Basis.from_scale(Vector3(1.0, kind.width * 0.8 / (tall * 0.14), 1.0)), middle)
	for side: float in [-1.0, 1.0]:
		var tip: Vector3 = Vector3(side * 0.003, floor + tall * 0.82, -long * 0.56)
		_limb(root, Vector3(side * 0.0016, floor + tall * 0.4, -long * 0.45), tip, 0.00045, soft)
		_blob(root, Vector3.ONE * 0.0012, _stuff(looks, PLASTIC, Color(0.04, 0.04, 0.04)), tip)


## A ladybird: a red dome with black spots.
static func _build_ladybird(root: Node3D, looks: Array[ShaderMaterial], kind: BoatPart) -> void:
	var floor: float = -kind.height * 0.5
	var red: ShaderMaterial = _stuff(looks, PLASTIC, kind.color)
	var black: ShaderMaterial = _stuff(looks, PLASTIC, Color(0.03, 0.03, 0.03))
	_blob(root, Vector3(kind.width, kind.height * 2.0, kind.length), red, Vector3(0.0, floor, kind.length * 0.06))
	_blob(root, Vector3(kind.width * 0.58, kind.height * 1.1, kind.length * 0.34), black, Vector3(0.0, floor + kind.height * 0.1, -kind.length * 0.44))
	for spot: Vector2 in [Vector2(0.27, -0.12), Vector2(-0.27, -0.12), Vector2(0.3, 0.24), Vector2(-0.3, 0.24), Vector2(0.0, 0.1), Vector2(0.0, 0.4)]:
		var rise: float = sqrt(maxf(1.0 - pow(spot.x * 2.0, 2.0) - pow(spot.y * 2.0, 2.0), 0.0))
		_blob(
			root, Vector3(kind.width * 0.2, kind.height * 0.16, kind.width * 0.2), black,
			Vector3(spot.x * kind.width, floor + kind.height * rise, spot.y * kind.length + kind.length * 0.06),
		)


## A chip of bark the shape of a boat: thick in the middle, tapered to both
## ends, rough on top. No two are alike.
static func bark_mesh(kind: BoatPart, variety: int, look: Material) -> ArrayMesh:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 77 + variety * 131
	var sections: int = 14
	var around: int = 12
	var rings: Array[PackedVector3Array] = []
	for section: int in sections + 1:
		var along: float = float(section) / float(sections)
		var taper: float = pow(maxf(1.0 - pow(absf(along * 2.0 - 1.0), 2.6), 0.0), 0.55)
		var half: float = kind.width * 0.5 * taper * random.randf_range(0.88, 1.0)
		var ring: PackedVector3Array = PackedVector3Array()
		for step: int in around:
			var angle: float = TAU * float(step) / float(around)
			var high: float = sin(angle) * kind.height * 0.5 * sqrt(taper)
			if high > 0.0:
				# The top is ridged and furrowed.
				high *= random.randf_range(0.6, 1.0)
			ring.append(Vector3(cos(angle) * half, high, (along - 0.5) * kind.length))
		rings.append(ring)
	var chip: SurfaceTool = SurfaceTool.new()
	chip.begin(Mesh.PRIMITIVE_TRIANGLES)
	chip.set_smooth_group(0)
	for section: int in sections:
		for step: int in around:
			var next: int = (step + 1) % around
			var a: Vector3 = rings[section][step]
			var b: Vector3 = rings[section][next]
			var c: Vector3 = rings[section + 1][step]
			var d: Vector3 = rings[section + 1][next]
			for corner: Vector3 in [a, b, c, b, d, c]:
				chip.add_vertex(corner)
	chip.generate_normals()
	chip.set_material(look)
	return chip.commit()


## A ball, an egg or a bean: [param size] is how far across it is each way.
static func _blob(root: Node3D, size: Vector3, look: Material, at: Vector3 = Vector3.ZERO, turned: Basis = Basis.IDENTITY) -> void:
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 16
	ball.rings = 8
	ball.material = look
	_add(root, ball, turned * Basis.from_scale(size), at)


## A round limb from one point to another. [param tip] is its radius at the far end, if it tapers.
static func _limb(root: Node3D, from: Vector3, to: Vector3, radius: float, look: Material, tip: float = -1.0) -> void:
	var rod: CylinderMesh = _rod(radius, from.distance_to(to), look)
	rod.radial_segments = 10
	if tip >= 0.0:
		rod.top_radius = tip
	var up: Vector3 = (to - from).normalized()
	var side: Vector3 = up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	_add(root, rod, Basis(side, up, side.cross(up)), (from + to) * 0.5)


## Names the piece of a part that was added last, so that it can be found and moved.
static func _call_last(root: Node3D, called: StringName) -> void:
	root.get_child(root.get_child_count() - 1).name = called


## What is left on the stick of a paper sail or a parasol that the wind has
## torn: a few ragged strips hanging from where the paper was fixed. Hangs
## them on the part and gives them back, so that they can be blown about.
static func tatters(part: Node3D, kind: BoatPart) -> Node3D:
	var hung: Node3D = Node3D.new()
	hung.name = PartMotion.TATTERS
	var paper: Material = null
	var cloth: MeshInstance3D = part.get_node_or_null(NodePath(PartMotion.CLOTH)) as MeshInstance3D
	if kind.look == &"umbrella":
		paper = paper_look(kind.color)
	if cloth != null and cloth.mesh != null:
		paper = cloth.mesh.surface_get_material(0)
	var strips: SurfaceTool = SurfaceTool.new()
	strips.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(kind.display_name)
	var long: float = sqrt(kind.sail_area) * 0.55
	for strip: int in 5:
		var around: float = TAU * (float(strip) + random.randf() * 0.6) / 5.0
		var out: Vector3 = Vector3(cos(around), 0.0, sin(around))
		var side: Vector3 = Vector3(-out.z, 0.0, out.x) * long * random.randf_range(0.1, 0.2)
		var reach: float = long * random.randf_range(0.45, 1.0)
		var end: Vector3 = out * reach * 0.55 + Vector3.DOWN * reach * 0.8
		var middle: Vector3 = end * 0.5 + out * reach * 0.12
		# Each strip is torn to a point, with a kink in it.
		for corner: Vector3 in [-side * 0.5, side * 0.5, middle + side * 0.4, -side * 0.5, middle + side * 0.4, middle - side * 0.4, middle - side * 0.4, middle + side * 0.4, end]:
			strips.set_smooth_group(0)
			strips.add_vertex(corner)
	strips.generate_normals()
	strips.set_material(paper)
	var rags: MeshInstance3D = MeshInstance3D.new()
	rags.mesh = strips.commit()
	hung.add_child(rags)
	# A parasol was fixed at the top of its stick. A sail hung from just under the top of its mast.
	hung.position = Vector3(0.0, kind.height * (0.47 if kind.look == &"umbrella" else 0.42), 0.0)
	part.add_child(hung)
	return hung


## Lights a part's candle flame, or puts it out.
static func show_flame(part: Node3D, lit: bool) -> void:
	var flame: Node3D = part.get_node_or_null(^"Flame") as Node3D
	if flame != null:
		flame.visible = lit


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


## A leaf lying in the XY plane with its stalk at the bottom: a thin sheet,
## cupped along its midrib and curled at the tip, that a picture of a leaf
## is printed on. For fallen leaves anywhere in the game.
static func leaf_mesh(half_width: float, tall: float, cup: float) -> ArrayMesh:
	var leaf: SurfaceTool = SurfaceTool.new()
	leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across: int = 4
	var along: int = 6
	# The pictures fill their squares only at a leaf's widest, so the sheet is a little wider than the leaf.
	var half: float = half_width * 1.2
	for row: int in along + 1:
		for column: int in across + 1:
			var u: float = float(column) / float(across)
			var v: float = float(row) / float(along)
			var out: float = absf(u * 2.0 - 1.0)
			var rise: float = cup * (sin(v * PI) * 0.4 + out * out * 1.1 * sin(v * PI) + smoothstep(0.6, 1.0, v) * 0.7)
			leaf.set_uv(Vector2(u, 1.0 - v))
			leaf.add_vertex(Vector3((u * 2.0 - 1.0) * half, (v - 0.5) * tall, rise))
	for row: int in along:
		for column: int in across:
			var corner: int = row * (across + 1) + column
			for index: int in [corner, corner + across + 1, corner + 1, corner + 1, corner + across + 1, corner + across + 2]:
				leaf.add_index(index)
	leaf.generate_normals()
	return leaf.commit()


## What a fallen leaf of this colour is made of. Each colour is a leaf off its own kind of tree.
static func leaf_look(color: Color, soak: float = 0.0) -> ShaderMaterial:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = LEAF_SURFACE
	look.set_shader_parameter(&"sheet", LEAF_SHEET)
	look.set_shader_parameter(&"color", color)
	look.set_shader_parameter(&"sort", (color.r8 + color.g8 * 3 + color.b8) % 3)
	look.set_shader_parameter(&"soak", soak)
	return look


## What a crowd of leaves is made of: each its own colour, and one of three kinds of tree.
static func leaves_look() -> ShaderMaterial:
	var look: ShaderMaterial = leaf_look(Color.WHITE)
	look.set_shader_parameter(&"sort", -1)
	look.set_shader_parameter(&"own_color", 1.0)
	return look


## Which generated model shows a part of this kind, or nothing if it is
## built here in code: paper, ice, glass and what glows.
static func model_of(kind: BoatPart, variety: int) -> StringName:
	var named: StringName = StringName("part_" + String(kind.look))
	match kind.shape:
		BoatPart.Shape.STICK when kind.look == &"":
			if kind.width < 0.004:
				return &"part_match"
			return &"part_twig_a" if variety % 2 == 0 else &"part_twig_b"
		BoatPart.Shape.PLANK when kind.look == &"":
			return &"part_lolly" if kind.width < 0.02 else &"part_balsa"
		BoatPart.Shape.CAP when kind.look == &"":
			return &"part_cap"
		BoatPart.Shape.CORK when kind.look == &"":
			return &"part_cork"
		BoatPart.Shape.SAIL when kind.look == &"umbrella":
			return &"part_umbrella_top"
	return named


## A generated model stretched to [param size] about the middle of its box,
## in its own pictures. Where they are plain and pale they take
## [param paint]. The material can be soaked and tinted like the rest.
static func model(prop: StringName, size: Vector3, looks: Array[ShaderMaterial], paint: Color = Color.WHITE, drinks: bool = true) -> MeshInstance3D:
	var piece: MeshInstance3D = Props.instance(prop)
	var box: AABB = piece.mesh.get_aabb()
	var fit: Basis = Basis.from_scale(size / box.size)
	piece.transform = Transform3D(fit, -(fit * box.get_center()))
	var look: ShaderMaterial = pictured(prop, paint)
	look.set_shader_parameter(&"takes_water", 1.0 if drinks else 0.0)
	looks.append(look)
	piece.material_override = look
	return piece


## The pictures a generated model came with, as something that can be painted, soaked and tinted.
static func pictured(prop: StringName, paint: Color = Color.WHITE) -> ShaderMaterial:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = GENERATED_SURFACE
	var from: StandardMaterial3D = Props.mesh(prop).surface_get_material(0) as StandardMaterial3D
	if from != null:
		look.set_shader_parameter(&"picture", from.albedo_texture)
		look.set_shader_parameter(&"bumps", from.normal_texture)
		look.set_shader_parameter(&"rough_metal", from.roughness_texture)
	look.set_shader_parameter(&"paint", paint)
	return look


## Builds a part out of its generated model.
static func _build_generated(root: Node3D, looks: Array[ShaderMaterial], kind: BoatPart, prop: StringName, lights: bool) -> void:
	var size: Vector3 = Vector3(kind.width, kind.height, kind.length)
	var floor: float = -kind.height * 0.5
	match prop:
		&"part_twig_a", &"part_twig_b":
			# The box is round the knots and the stub, and the stick itself is as thick as it says.
			root.add_child(model(prop, size * Vector3(2.3, 2.1, 1.0), looks))
			looks[-1].set_shader_parameter(&"gain", 1.7)
		&"part_match":
			root.add_child(model(prop, size * Vector3(1.6, 1.6, 1.04), looks))
		&"part_cap", &"part_balloon":
			root.add_child(model(prop, size, looks, kind.color, false))
		&"part_straw", &"part_crayon", &"part_pencil", &"part_foil", &"part_lid", &"part_soap":
			root.add_child(model(prop, size, looks, Color.WHITE, false))
		&"part_tealight":
			# A third as high again with its wick, which stands above the cup.
			var cup: MeshInstance3D = model(prop, size * Vector3(1.0, 1.33, 1.0), looks, Color.WHITE, false)
			cup.position.y += kind.height * 0.165
			root.add_child(cup)
			var flame: Flame = Flame.new(0.012, lights)
			flame.position = Vector3(0.0, kind.height * 0.5 + 0.0035, 0.0)
			root.add_child(flame)
		&"part_candle":
			var stick: MeshInstance3D = model(prop, size * Vector3(1.0, 0.88, 1.0), looks, Color.WHITE, false)
			stick.position.y -= kind.height * 0.06
			root.add_child(stick)
			var flame: Flame = Flame.new(0.011, lights)
			flame.position = Vector3(0.0, floor + kind.height * 0.87, 0.0)
			root.add_child(flame)
		&"part_feather":
			# Its own quill is its mast. A sliver of it stays when the wind has stripped the rest.
			_add(root, _rod(0.0005, kind.height, _stuff(looks, WOOD, Color(0.93, 0.91, 0.84), true)))
			var box: Vector3 = Props.mesh(prop).get_aabb().size
			root.add_child(model(prop, box * (kind.height / box.y), looks, kind.color))
			_call_last(root, PartMotion.CLOTH)
		&"part_umbrella_top":
			var stick_box: Vector3 = Props.mesh(&"part_umbrella_stick").get_aabb().size
			root.add_child(model(&"part_umbrella_stick", stick_box * (kind.height / stick_box.y), looks))
			var wide: float = sqrt(kind.sail_area / PI) * 2.3
			var top: MeshInstance3D = model(prop, Vector3(wide, kind.height * 0.24, wide), looks)
			# The wind turns and flips the top about its own middle, so that is where its node is.
			var turns: Node3D = Node3D.new()
			turns.position = Vector3(0.0, kind.height * 0.36, 0.0)
			turns.add_child(top)
			root.add_child(turns)
			_call_last(root, PartMotion.CLOTH)
		_:
			root.add_child(model(prop, size, looks))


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


## Paper, remembered so it can be soaked and tinted like the rest.
static func _paper(looks: Array[ShaderMaterial], color: Color) -> ShaderMaterial:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = PAPER_SURFACE
	look.set_shader_parameter(&"color", color)
	looks.append(look)
	return look


## Paper on its own, for anything else made of it.
static func paper_look(color: Color) -> ShaderMaterial:
	return _paper([], color)


## Tells a part's paper where the water is, and how far the wet has climbed above it.
static func show_water(part: Node3D, water_y: float, climbed: float) -> void:
	var looks: Array[ShaderMaterial] = part.get_meta(&"looks")
	for look: ShaderMaterial in looks:
		if look.shader == PAPER_SURFACE:
			look.set_shader_parameter(&"water_y", water_y)
			look.set_shader_parameter(&"wick_height", climbed)


## Shrinks a part as it melts or dissolves. [param left] is how much of it there still is.
static func show_melt(part: Node3D, left: float) -> void:
	part.scale = Vector3.ONE * maxf(pow(clampf(left, 0.0, 1.0), 1.0 / 3.0), 0.05)


## Turns a sheet of tissue into the sodden clump it falls into.
static func show_clumped(part: Node3D, kind: BoatPart) -> void:
	if part.has_node(^"Clump"):
		return
	for child: Node in part.get_children():
		child.queue_free()
	var looks: Array[ShaderMaterial] = part.get_meta(&"looks")
	var sodden: ShaderMaterial = _paper(looks, kind.color)
	sodden.set_shader_parameter(&"soak", 1.0)
	sodden.set_shader_parameter(&"tissue", 1.0)
	var lump: SphereMesh = SphereMesh.new()
	lump.radius = 0.5
	lump.height = 1.0
	lump.radial_segments = 14
	lump.rings = 7
	lump.material = sodden
	var clump: MeshInstance3D = MeshInstance3D.new()
	clump.name = &"Clump"
	clump.mesh = lump
	var across: float = minf(kind.width, kind.length) * 0.32
	clump.scale = Vector3(across, across * 0.45, across * 1.2)
	part.add_child(clump)


## A lashing: a wrap of string, a strip of tape, or a blob of glue.
static func lashing(tie: Binder) -> Node3D:
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = tie.color if tie != null else Color(0.85, 0.82, 0.75)
	var wrap: MeshInstance3D = MeshInstance3D.new()
	if tie != null and tie.peels:
		# A short strip of clear tape laid across the join.
		var strip: BoxMesh = BoxMesh.new()
		strip.size = Vector3(0.011, 0.0007, 0.0055)
		look.roughness = 0.2
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.albedo_color.a = 0.8
		strip.material = look
		wrap.mesh = strip
	elif tie != null and tie.brittle:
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
	part.transform = askew(home, variety, lean) if loose else home


## Where a part that has worked loose hangs, given where it sat when it was tight.
static func askew(home: Transform3D, variety: int, lean: float) -> Transform3D:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = variety * 7919 + 13
	var side: float = 1.0 if random.randf() < 0.5 else -1.0
	var skew: Basis = Basis(Vector3.UP, side * lean * random.randf_range(0.7, 1.3))
	skew = skew.rotated(Vector3.RIGHT, lean * random.randf_range(-0.35, 0.35))
	return Transform3D(home.basis * skew, home.origin + home.basis.y * 0.0006)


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
## What a part bumps with. [param shrunk] is its size against new, for something that has melted.
static func shape(kind: BoatPart, shrunk: float = 1.0) -> Shape3D:
	if kind.shape == BoatPart.Shape.CAP:
		var round_shape: CylinderShape3D = CylinderShape3D.new()
		round_shape.radius = kind.width * 0.5 * shrunk
		round_shape.height = kind.height * shrunk
		return round_shape
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(kind.width, kind.height, kind.length) * shrunk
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
