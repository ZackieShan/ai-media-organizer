class_name Snag
extends FlowObstacle
## Something the weather has left lying in the gutter a little way out from
## the curb: a limb broken off a tree, a lump of fallen brickwork with loose
## bricks round it, or a garbage can blown over. It is simply in the way.
## The water piles up against it, goes over what is low and squeezes through
## the gap between it and the curb.
##
## Each one is a few solid pieces lying on the bed. A piece is in the water
## twice: as bed raised under it, which is all the water knows of it, and as
## a body a boat can hit.

enum Kind { BRANCH, BRICKS, CAN }

## Which of the three this one is.
@export var kind: Kind = Kind.BRANCH

## A loose brick: its length, its width and how high it lies.
const BRICK: Vector3 = Vector3(0.215, 0.1025, 0.065)
const BRICK_COLORS: Array[Color] = [Color(0.62, 0.27, 0.2), Color(0.55, 0.24, 0.19), Color(0.68, 0.33, 0.24)]
## How much of the limb's length, from its broken end, is solid log. The rest is twigs the water runs through.
const LOG_SHARE: float = 0.5


## One solid piece, seen from above.
class Piece:
	## Its middle: metres out from the curb, and metres downstream of the snag.
	var at: Vector2 = Vector2.ZERO
	## Half its length and half its width.
	var half: Vector2 = Vector2.ZERO
	## How far its length is turned from straight across the gutter toward downstream.
	var turn: float = 0.0
	## How high it stands.
	var high: float = 0.0
	## A log or a can: round, so it meets the bed along a strip down its middle.
	var is_round: bool = false


var _pieces: Array[Piece] = []
var _is_laid_out: bool = false

@onready var _body: StaticBody3D = $Body


func _ready() -> void:
	var gap: float = tuning.snag_gap
	global_transform = Transform3D(
		Basis(street.road_dir_at(distance()), Vector3.UP, -street.tangent_at(distance())),
		street.to_world(distance(), gap, street.profile_height(gap))
	)
	var pieces: Array[Piece] = _lay_out()
	for index: int in pieces.size():
		var piece: Piece = pieces[index]
		var holder: Node3D = Node3D.new()
		_body.add_child(holder)
		holder.global_transform = _resting(piece)
		var collision: CollisionShape3D = CollisionShape3D.new()
		if piece.is_round:
			var tube: CylinderShape3D = CylinderShape3D.new()
			tube.radius = piece.high * 0.5
			tube.height = piece.half.x * 2.0
			collision.shape = tube
			# A cylinder stands along Y, so lay it over along the piece.
			collision.rotation = Vector3(0.0, 0.0, PI * 0.5)
		else:
			var box: BoxShape3D = BoxShape3D.new()
			box.size = Vector3(piece.half.x * 2.0, piece.high, piece.half.y * 2.0)
			collision.shape = box
		_body.add_child(collision)
		collision.global_transform = holder.global_transform * collision.transform
		holder.reparent(self)
		_dress(holder, piece, index)


func distance() -> float:
	match kind:
		Kind.BRICKS:
			return tuning.bricks_distance
		Kind.CAN:
			return tuning.can_distance
	return tuning.branch_distance


func reach_upstream() -> float:
	return _reach()


func reach_downstream() -> float:
	return _reach()


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	for piece: Piece in _lay_out():
		# Where this spot is in the piece's own frame: down its length, and off to its side.
		var from: Vector2 = Vector2(offset, along) - piece.at
		var down: float = from.dot(Vector2.from_angle(piece.turn))
		var off: float = from.dot(Vector2.from_angle(piece.turn + PI * 0.5))
		var ends: float = 1.0 - smoothstep(piece.half.x - 0.02, piece.half.x + 0.02, absf(down))
		# A round thing touches the bed over the middle part of its width only.
		var wide: float = piece.half.y * (0.6 if piece.is_round else 1.0)
		var sides: float = 1.0 - smoothstep(wide * 0.7, wide + 0.015, absf(off))
		cell.rise = maxf(cell.rise, piece.high * ends * sides)


## The pieces this snag is made of. Worked out from the tuning alone, so the
## water can ask before the snag is in the scene.
func _lay_out() -> Array[Piece]:
	if _is_laid_out:
		return _pieces
	_is_laid_out = true
	var gap: float = tuning.snag_gap
	match kind:
		Kind.BRANCH:
			# Its broken end is by the curb. The water has swung the twiggy end round downstream.
			var turn: float = deg_to_rad(tuning.branch_turn)
			var solid: float = tuning.branch_length * LOG_SHARE
			_add_piece(Vector2(gap, 0.0) + Vector2.from_angle(turn) * solid * 0.5, Vector2(solid * 0.5, tuning.branch_thick * 0.5), turn, tuning.branch_thick, true)
		Kind.CAN:
			var turn: float = deg_to_rad(tuning.can_turn)
			_add_piece(Vector2(gap, 0.0) + Vector2.from_angle(turn) * tuning.can_length * 0.5, Vector2(tuning.can_length * 0.5, tuning.can_radius), turn, tuning.can_radius * 2.0, true)
		Kind.BRICKS:
			# A lump of wall that came down in one piece, and the loose ones that came with it.
			var lump: float = tuning.brick_heap_size
			_add_piece(Vector2(gap + lump * 0.5, 0.0), Vector2(lump * 0.5, lump * 0.5), 0.2, lump * 0.9, false)
			var random: RandomNumberGenerator = RandomNumberGenerator.new()
			random.seed = 31
			for brick: int in tuning.brick_count:
				var around: float = TAU * (float(brick) + random.randf_range(0.1, 0.9)) / float(maxi(tuning.brick_count, 1))
				var away: float = lump * 0.5 + BRICK.x + random.randf_range(0.0, 0.18)
				var at: Vector2 = Vector2(gap + lump * 0.5, 0.0) + Vector2.from_angle(around) * away
				# None of them in the chute by the curb.
				at.x = maxf(at.x, gap + BRICK.x * 0.5)
				_add_piece(at, Vector2(BRICK.x * 0.5, BRICK.y * 0.5), random.randf_range(0.0, PI), BRICK.z, false)
	return _pieces


func _add_piece(at: Vector2, half: Vector2, turn: float, high: float, is_round: bool) -> void:
	var piece: Piece = Piece.new()
	piece.at = at
	piece.half = half
	piece.turn = turn
	piece.high = high
	piece.is_round = is_round
	_pieces.append(piece)


func _reach() -> float:
	var far: float = 0.2
	for piece: Piece in _lay_out():
		far = maxf(far, absf(piece.at.y) + piece.half.length() + 0.1)
	return far


## Where a piece lies in the world: its length along X, resting on the bed at both ends.
func _resting(piece: Piece) -> Transform3D:
	var way: Vector2 = Vector2.from_angle(piece.turn) * piece.half.x
	var ends: Array[Vector3] = []
	for end: Vector2 in [piece.at - way, piece.at + way]:
		var point: Vector3 = street.to_world(distance() + end.y, end.x)
		point.y = street.ground_height(distance() + end.y, end.x) + piece.high * 0.5
		ends.append(point)
	var length: Vector3 = (ends[1] - ends[0]).normalized()
	var side: Vector3 = length.cross(Vector3.UP).normalized()
	if kind == Kind.BRANCH:
		# Roll with the crossfall as well as the slope down the trunk.
		var step: Vector2 = Vector2.from_angle(piece.turn - PI * 0.5) * 0.12
		var rise: float = (street.ground_height(distance() + piece.at.y + step.y, piece.at.x + step.x)
			- street.ground_height(distance() + piece.at.y - step.y, piece.at.x - step.x))
		side = (side + Vector3.UP * rise / (2.0 * step.length())).slide(length).normalized()
	return Transform3D(Basis(length, side.cross(length), side), (ends[0] + ends[1]) * 0.5)


## What a piece looks like. [param holder] has its middle at the piece's
## middle and its X down the piece's length.
func _dress(holder: Node3D, piece: Piece, index: int) -> void:
	var floor: Vector3 = Vector3(0.0, -piece.high * 0.5, 0.0)
	match kind:
		Kind.BRANCH when Props.has_generated(&"fallen_branch"):
			# Three low points on the actual mesh (butt, bark and fork)
			# define its resting plane. Its bounding box is not the trunk.
			var heel := Vector3(-0.4757, 0.0159, 0.0756)
			var bark := Vector3(-0.1816, 0.1145, 0.1210)
			var fork := Vector3(0.4405, 0.1506, -0.3166)
			var normal := (bark - heel).cross(fork - heel).normalized()
			var axis := (bark - heel).normalized()
			var align := Basis(axis, normal, axis.cross(normal)).transposed()
			var fit := Vector3(tuning.branch_length / 1.17, piece.high / 0.26, tuning.branch_length / 1.2)
			var limb: MeshInstance3D = Props.instance(&"fallen_branch")
			var contact := floor + Vector3(0.08 * fit.x - piece.half.x, 0.0, 0.0)
			limb.basis = align.scaled(fit)
			limb.position = contact - limb.basis * heel
			holder.add_child(limb)
		Kind.BRANCH:
			_add_tube(holder, Vector3.ZERO, piece.half.x * 2.0, piece.high * 0.5, Color(0.33, 0.26, 0.19), 0.0)
			# Twigs off the far end, which the water runs through.
			for twig: int in 4:
				var lean: float = 0.5 - 0.35 * float(twig)
				_add_tube(holder, Vector3(piece.half.x + 0.2, 0.02 * float(twig), 0.18 * lean), 0.5, 0.012, Color(0.36, 0.29, 0.2), lean)
		Kind.CAN when Props.has_generated(&"garbage_can"):
			# Modelled 0.78 m long with its rubbish, its mouth at +X, lying on its side.
			var can: MeshInstance3D = Props.instance(&"garbage_can")
			can.scale = Vector3.ONE * tuning.can_length / 0.7
			can.position = floor + Vector3(0.04 * tuning.can_length / 0.7, 0.0, 0.0)
			holder.add_child(can)
		Kind.CAN:
			_add_tube(holder, Vector3.ZERO, piece.half.x * 2.0, piece.high * 0.5, Color(0.58, 0.6, 0.62), 0.0)
		Kind.BRICKS when index == 0 and Props.has_generated(&"brick_heap"):
			# Modelled 0.42 m across.
			var heap: MeshInstance3D = Props.instance(&"brick_heap")
			heap.scale = Vector3.ONE * tuning.brick_heap_size / 0.42
			# It did not land square: tipped over onto one edge and sunk in the silt.
			heap.rotation = Vector3(0.2, 0.5, -0.24)
			heap.position = floor + Vector3(0.0, -0.03, 0.0)
			holder.add_child(heap)
		Kind.BRICKS:
			var box: BoxMesh = BoxMesh.new()
			box.size = Vector3(piece.half.x * 2.0, piece.high, piece.half.y * 2.0)
			var clay: StandardMaterial3D = StandardMaterial3D.new()
			clay.albedo_color = BRICK_COLORS[index % BRICK_COLORS.size()].lightened(0.35)
			clay.albedo_texture = Textures.map("red_brick_03/diff")
			clay.uv1_triplanar = true
			clay.uv1_scale = Vector3.ONE * 1.3
			clay.uv1_offset = Vector3(0.37, 0.11, 0.23) * float(index)
			clay.roughness = 0.9
			box.material = clay
			var brick: MeshInstance3D = MeshInstance3D.new()
			brick.mesh = box
			holder.add_child(brick)


func _add_tube(holder: Node3D, at: Vector3, length: float, radius: float, color: Color, lean: float) -> void:
	var tube: CylinderMesh = CylinderMesh.new()
	tube.top_radius = radius * 0.85
	tube.bottom_radius = radius
	tube.height = length
	tube.radial_segments = 12
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = color
	look.roughness = 0.85
	tube.material = look
	var shown: MeshInstance3D = MeshInstance3D.new()
	shown.mesh = tube
	# A cylinder stands along Y: lay it down the piece, then swing it [param lean] to one side.
	shown.transform = Transform3D(Basis(Vector3.UP, lean) * Basis(Vector3.FORWARD, PI * 0.5), at)
	holder.add_child(shown)
