class_name FoldedGrate
extends FlowObstacle
## An iron grate folded across the bottom of a valley gutter, the kind set
## in the street outside American houses: rows of rounded square holes in a
## rusty plate, bent to lie along both sides of the V. Water going over it
## falls through the holes, though not all of it, and the gutter below runs
## thinner. A boat slides across the bars.

## How many holes there are from one side to the other.
const HOLES_ACROSS: int = 9
## How far the iron stands above the concrete, how thick it is, and how far its frame goes down.
const PROUD: float = 0.004
const THICK: float = 0.02
const FRAME: float = 0.07
## Half a hole's width as a share of its square, and how square its corners are (2 is round).
const HOLE: float = 0.345
const SQUARE: float = 4.5
const SIDES: int = 20
## How deep the pit under it is.
const PIT: float = 0.5

const IRON: Color = Color(0.47, 0.41, 0.37)

## Which of the street's this is.
@export var index: int = 0


func _ready() -> void:
	if not is_wanted():
		return
	global_transform = Transform3D(Basis.IDENTITY, street.to_world(distance(), tuning.channel_offset))
	var from: float = distance() - tuning.folded_long * 0.5
	add_child(plate(self, street, tuning, from, tuning.folded_long, []))
	_build_pit(from)


## False when the street has fewer grates than this one's number.
func is_wanted() -> bool:
	return index < tuning.folded_distances.size()


func distance() -> float:
	return tuning.folded_distances[index] if is_wanted() else -100.0


func reach_upstream() -> float:
	return tuning.folded_long * 0.5 + 0.05


func reach_downstream() -> float:
	return tuning.folded_long * 0.5 + 0.05


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	if absf(along) > tuning.folded_long * 0.5 or absf(offset - tuning.channel_offset) > tuning.folded_half:
		return
	cell.drain += tuning.folded_drain
	cell.roughness = maxf(cell.roughness, 0.03)


## The iron itself, following the V of the gutter, from [param from] metres
## down it. [param gone] lists the holes, as (across, along) counted from
## the curb side and the upstream end, whose bars have broken away.
static func plate(parent: Node3D, on: Street, tuned: Tuning, from: float, long: float, gone: Array[Vector2i]) -> MeshInstance3D:
	var size: float = tuned.folded_half * 2.0 / float(HOLES_ACROSS)
	var rows: int = maxi(int((long - 0.05) / size), 1)
	var rim: float = (long - size * float(rows)) * 0.5
	var near: float = tuned.channel_offset - tuned.folded_half
	var inward: Transform3D = parent.global_transform.affine_inverse()
	# A spot on the iron: metres out from its curb edge, metres down from its upstream edge, and below its face.
	var spot: Callable = func(out: float, along: float, below: float) -> Vector3:
		return inward * on.to_world(from + along, near + out, on.profile_height(near + out) + PROUD - below)
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for row: int in rows:
		for across: int in HOLES_ACROSS:
			if gone.has(Vector2i(across, row)):
				continue
			var middle: Vector2 = Vector2((float(across) + 0.5) * size, rim + (float(row) + 0.5) * size)
			for side: int in SIDES:
				var edges: Array[Vector2] = []
				for turn: int in [side, side + 1]:
					# Started from a corner, so that corners fall on points.
					var way: Vector2 = Vector2.from_angle(TAU * (float(turn) + 0.0) / float(SIDES) + PI * 0.25)
					edges.append(middle + way / maxf(absf(way.x), absf(way.y)) * size * 0.5)
					edges.append(middle + way / pow(pow(absf(way.x), SQUARE) + pow(absf(way.y), SQUARE), 1.0 / SQUARE) * size * HOLE)
				# The face, then the wall of the hole.
				_face(surface, [spot.call(edges[0].x, edges[0].y, 0.0), spot.call(edges[2].x, edges[2].y, 0.0), spot.call(edges[3].x, edges[3].y, 0.0), spot.call(edges[1].x, edges[1].y, 0.0)])
				_face(surface, [spot.call(edges[1].x, edges[1].y, 0.0), spot.call(edges[3].x, edges[3].y, 0.0), spot.call(edges[3].x, edges[3].y, THICK), spot.call(edges[1].x, edges[1].y, THICK)])
			# Where the next one has broken off, the snapped edge shows.
			for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if gone.has(Vector2i(across, row) + step):
					var way: Vector2 = Vector2(step)
					var a: Vector2 = middle + (way + Vector2(-way.y, way.x)) * size * 0.5
					var b: Vector2 = middle + (way - Vector2(-way.y, way.x)) * size * 0.5
					_face(surface, [spot.call(a.x, a.y, 0.0), spot.call(b.x, b.y, 0.0), spot.call(b.x, b.y, THICK), spot.call(a.x, a.y, THICK)])
	# The frame: a strip at each end, and a skirt all the way round.
	var wide: float = tuned.folded_half * 2.0
	for half: Vector2 in [Vector2(0.0, 0.5), Vector2(0.5, 1.0)]:
		var l: float = half.x * wide
		var r: float = half.y * wide
		for strip: Vector2 in [Vector2(0.0, rim), Vector2(long - rim, long)]:
			_face(surface, [spot.call(l, strip.x, 0.0), spot.call(r, strip.x, 0.0), spot.call(r, strip.y, 0.0), spot.call(l, strip.y, 0.0)])
		for end: float in [0.0, rim, long - rim, long]:
			_face(surface, [spot.call(l, end, 0.0), spot.call(r, end, 0.0), spot.call(r, end, FRAME), spot.call(l, end, FRAME)])
	for side: float in [0.0, wide]:
		_face(surface, [spot.call(side, 0.0, 0.0), spot.call(side, long, 0.0), spot.call(side, long, FRAME), spot.call(side, 0.0, FRAME)])
	surface.generate_normals()
	var iron: ShaderMaterial = ShaderMaterial.new()
	iron.shader = preload("res://obstacles/folded_iron.gdshader")
	iron.set_shader_parameter(&"iron_color", IRON)
	Textures.give(iron, "grain", "rust_coarse_01")
	surface.set_material(iron)
	var shown: MeshInstance3D = MeshInstance3D.new()
	shown.mesh = surface.commit()
	return shown


static func _face(surface: SurfaceTool, corners: Array[Vector3]) -> void:
	for corner: int in [0, 1, 2, 0, 2, 3]:
		surface.add_vertex(corners[corner])


## The dark brick box it sits over, with a little water standing in it.
func _build_pit(from: float) -> void:
	var near: float = tuning.channel_offset - tuning.folded_half
	var far: float = tuning.channel_offset + tuning.folded_half
	var to: float = from + tuning.folded_long
	var top: float = -0.004
	var corners: Array[Vector2] = [Vector2(from, near), Vector2(to, near), Vector2(to, far), Vector2(from, far)]
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var at: Callable = func(corner: Vector2, height: float) -> Vector3:
		return to_local(street.to_world(corner.x, corner.y, height))
	for side: int in 4:
		var a: Vector2 = corners[side]
		var b: Vector2 = corners[(side + 1) % 4]
		_face(surface, [at.call(a, top), at.call(b, top), at.call(b, -PIT), at.call(a, -PIT)])
	_face(surface, [at.call(corners[0], -PIT), at.call(corners[1], -PIT), at.call(corners[2], -PIT), at.call(corners[3], -PIT)])
	surface.generate_normals()
	var dark: StandardMaterial3D = StandardMaterial3D.new()
	dark.albedo_texture = Textures.map("red_brick_03/diff")
	dark.albedo_color = Color(0.1, 0.09, 0.09)
	dark.uv1_triplanar = true
	dark.uv1_world_triplanar = true
	dark.roughness = 0.4
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(dark)
	var shown: MeshInstance3D = MeshInstance3D.new()
	shown.mesh = surface.commit()
	add_child(shown)
