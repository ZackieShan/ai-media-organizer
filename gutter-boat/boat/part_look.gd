class_name PartLook
extends RefCounted
## Builds what a boat part looks like, out of plain shapes. Used by the
## boat in the water and by the build bench, so a part looks the same in
## both. Every part is built lying along -Z with its middle at the origin.

const MATCH_HEAD: Color = Color(0.75, 0.12, 0.1)
const SOAKED: Color = Color(0.3, 0.22, 0.17)


static func build(kind: BoatPart) -> Node3D:
	var root: Node3D = Node3D.new()
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = kind.color
	look.roughness = 0.75
	root.set_meta(&"look", look)
	root.set_meta(&"dry", kind.color)
	match kind.shape:
		BoatPart.Shape.STICK:
			_add(root, _rod(kind.width * 0.5, kind.length, look), Basis(Vector3.RIGHT, PI * 0.5))
			if kind.width < 0.004:
				# A matchstick has a head.
				var head: SphereMesh = SphereMesh.new()
				head.radius = kind.width * 0.8
				head.height = kind.width * 1.9
				head.radial_segments = 8
				head.rings = 4
				var red: StandardMaterial3D = StandardMaterial3D.new()
				red.albedo_color = MATCH_HEAD
				head.material = red
				_add(root, head, Basis.IDENTITY, Vector3(0.0, 0.0, -kind.length * 0.5))
		BoatPart.Shape.PLANK:
			var strip: BoxMesh = BoxMesh.new()
			strip.size = Vector3(kind.width, kind.height, kind.length - kind.width)
			strip.material = look
			_add(root, strip)
			for end: float in [-1.0, 1.0]:
				_add(
					root, _rod(kind.width * 0.5, kind.height, look), Basis.IDENTITY,
					Vector3(0.0, 0.0, end * (kind.length - kind.width) * 0.5),
				)
		BoatPart.Shape.CAP:
			look.roughness = 0.3
			var wall: CylinderMesh = CylinderMesh.new()
			wall.top_radius = kind.width * 0.5
			wall.bottom_radius = kind.width * 0.47
			wall.height = kind.height
			wall.radial_segments = 24
			wall.cap_top = false
			wall.material = look
			look.cull_mode = BaseMaterial3D.CULL_DISABLED
			_add(root, wall)
		BoatPart.Shape.CORK:
			_add(root, _rod(kind.width * 0.5, kind.length, look), Basis(Vector3.RIGHT, PI * 0.5))
		BoatPart.Shape.SAIL:
			var mast_look: StandardMaterial3D = StandardMaterial3D.new()
			mast_look.albedo_color = Color(0.9, 0.8, 0.58)
			_add(root, _rod(0.0011, kind.height, mast_look))
			# A leaf: a pointed oval, cupped a little, standing across the boat.
			var leaf: SurfaceTool = SurfaceTool.new()
			leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
			var half_width: float = sqrt(kind.sail_area) * 0.42
			var tall: float = kind.height * 0.82
			var rim: PackedVector3Array = PackedVector3Array()
			for step: int in 13:
				var along: float = float(step) / 12.0
				var bulge: float = sin(along * PI) * (1.0 - 0.35 * along)
				rim.append(Vector3(half_width * bulge, (along - 0.5) * tall, 0.004 * sin(along * PI)))
			for step: int in 12:
				for side: float in [-1.0, 1.0]:
					var a: Vector3 = Vector3(0.0, rim[step].y, -0.003)
					var b: Vector3 = Vector3(0.0, rim[step + 1].y, -0.003)
					var c: Vector3 = Vector3(side * rim[step].x, rim[step].y, rim[step].z)
					var d: Vector3 = Vector3(side * rim[step + 1].x, rim[step + 1].y, rim[step + 1].z)
					for corner: Vector3 in [a, c, d, a, d, b] if side > 0.0 else [a, d, c, a, b, d]:
						leaf.add_vertex(corner)
			leaf.generate_normals()
			look.cull_mode = BaseMaterial3D.CULL_DISABLED
			leaf.set_material(look)
			_add(root, leaf.commit(), Basis.IDENTITY, Vector3(0.0, kind.height * 0.08, 0.0))
	return root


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
	var look: StandardMaterial3D = part.get_meta(&"look")
	var dry: Color = part.get_meta(&"dry")
	look.albedo_color = dry.lerp(SOAKED, soak * 0.7)


## Tints a part, for the build bench: what is being held, what cannot go there.
static func tint(part: Node3D, with: Color, amount: float) -> void:
	var look: StandardMaterial3D = part.get_meta(&"look")
	var dry: Color = part.get_meta(&"dry")
	look.albedo_color = dry.lerp(with, amount)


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
