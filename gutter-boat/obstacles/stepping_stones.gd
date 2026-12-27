class_name SteppingStones
extends FlowObstacle
## A row of raised blocks across the road for people to cross dry-shod, with
## gaps left for cartwheels, as at Pompeii. All the water has to squeeze
## through the gaps, so it heaps up above the row and races through it.

## How squared-off a block is seen from above: 2 is an oval, more is squarer.
const SQUARENESS: float = 3.0
const SIDES: int = 14

## Which row of the street's this is.
@export var index: int = 0

@onready var _body: StaticBody3D = $Body


func _ready() -> void:
	if not is_wanted():
		return
	var half: Vector2 = Vector2(tuning.stepping_long, tuning.stepping_wide) * 0.5
	var along: Vector3 = street.tangent_at(distance())
	for middle: float in _middles():
		# Its base is sunk in the road, so that it never stands clear of an uneven stone.
		var foot: Transform3D = Transform3D(
			Basis(along, Vector3.UP, along.cross(Vector3.UP)).orthonormalized(),
			street.to_world(distance(), middle, street.profile_height(middle))
		)
		var corners: PackedVector3Array = PackedVector3Array()
		for side: int in SIDES:
			var angle: float = TAU * float(side) / float(SIDES)
			var spot: Vector2 = _rim(angle) * half
			corners.append(Vector3(spot.x, -0.08, spot.y))
			corners.append(Vector3(spot.x, tuning.stepping_high * 0.75, spot.y))
			corners.append(Vector3(spot.x * 0.88, tuning.stepping_high, spot.y * 0.88))
		var hull: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		hull.points = corners
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = hull
		_body.add_child(collision)
		collision.global_transform = foot
		_dress(foot, half, middle)


## False when the street has fewer rows than this one's number.
func is_wanted() -> bool:
	return index < tuning.stepping_distances.size()


func distance() -> float:
	return tuning.stepping_distances[index] if is_wanted() else -100.0


func reach_upstream() -> float:
	return tuning.stepping_long * 0.5 + 0.06


func reach_downstream() -> float:
	return tuning.stepping_long * 0.5 + 0.06


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	var half: Vector2 = Vector2(tuning.stepping_long, tuning.stepping_wide) * 0.5
	for middle: float in _middles():
		var x: float = absf(along) / half.x
		var y: float = absf(offset - middle) / half.y
		if x > 1.3 or y > 1.3:
			continue
		var out: float = pow(pow(x, SQUARENESS) + pow(y, SQUARENESS), 1.0 / SQUARENESS)
		cell.rise = maxf(cell.rise, tuning.stepping_high * (1.0 - smoothstep(0.88, 1.1, out)))


## How far out from the curb the middle of each block is.
func _middles() -> PackedFloat32Array:
	var middles: PackedFloat32Array = PackedFloat32Array()
	var at: float = tuning.stepping_gap + tuning.stepping_wide * 0.5
	while at + tuning.stepping_wide * 0.5 < tuning.road_width - 0.1:
		middles.append(at)
		at += tuning.stepping_wide + tuning.stepping_gap
	return middles


func _rim(angle: float) -> Vector2:
	var way: Vector2 = Vector2.from_angle(angle)
	return way / pow(pow(absf(way.x), SQUARENESS) + pow(absf(way.y), SQUARENESS), 1.0 / SQUARENESS)


func _dress(foot: Transform3D, half: Vector2, middle: float) -> void:
	var shown: MeshInstance3D
	if Props.has_generated(&"stepping_stone"):
		shown = Props.instance(&"stepping_stone")
		# Its own shape and bumps, in the colour of the paving round it.
		var rock: StandardMaterial3D = Props.tinted(&"stepping_stone", tuning.stone_color.darkened(0.15))
		rock.albedo_texture = null
		shown.set_surface_override_material(0, rock)
		var box: AABB = shown.mesh.get_aabb()
		# Half of them the other way round, so they are not all one stone.
		var turn: float = PI if int(middle * 10.0) % 2 == 0 else 0.0
		var fit: Vector3 = Vector3(half.x * 2.0 / box.size.x, (tuning.stepping_high + 0.06) / box.size.y, half.y * 2.0 / box.size.z)
		foot.origin.y -= 0.06
		foot.basis = foot.basis * Basis(Vector3.UP, turn) * Basis.from_scale(fit)
	else:
		var block: CylinderMesh = CylinderMesh.new()
		block.top_radius = 0.9
		block.bottom_radius = 1.0
		block.height = 1.0
		var rock: StandardMaterial3D = StandardMaterial3D.new()
		rock.albedo_color = tuning.stone_color
		rock.roughness = 0.8
		block.material = rock
		shown = MeshInstance3D.new()
		shown.mesh = block
		foot.origin.y += tuning.stepping_high * 0.5 - 0.03
		foot.basis = foot.basis * Basis.from_scale(Vector3(half.x, tuning.stepping_high + 0.06, half.y))
	add_child(shown)
	shown.global_transform = foot
