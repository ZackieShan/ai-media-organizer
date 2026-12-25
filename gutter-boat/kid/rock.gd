class_name Rock
extends FlowObstacle
## A rock the kid has set down in the gutter. The water parts around it:
## it is pushed aside ahead of the rock, runs faster down both flanks, and
## leaves a slack, rough wake behind. A click picks it back up.

## The kid clicked on the rock to pick it up.
signal taken

## Where it sits: x is distance along the gutter, y is offset from the curb.
var course: Vector2 = Vector2.ZERO


func _ready() -> void:
	var radius: float = tuning.rock_radius
	var ground: float = street.profile_height(course.y) - street.pit_depth(course.x, course.y)
	global_transform = Transform3D(
		Basis(Vector3.UP, hash(course) % 628 * 0.01),
		street.to_world(course.x, course.y, ground + radius * 0.5),
	)
	var stone: SphereMesh = SphereMesh.new()
	stone.radius = radius
	stone.height = radius * 2.0
	stone.radial_segments = 14
	stone.rings = 7
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = Color(0.5, 0.49, 0.53)
	look.roughness = 0.35
	stone.material = look
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.mesh = stone
	mesh.scale = Vector3(1.15, 0.75, 0.9)
	add_child(mesh)

	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1 | Kid.TOUCHABLE_LAYER
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = radius * 0.9
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


## Called by the kid when the rock is clicked.
func poke(_at: Vector3) -> void:
	taken.emit()


func distance() -> float:
	return course.x


func reach_upstream() -> float:
	return tuning.rock_radius * 2.0


func reach_downstream() -> float:
	return tuning.rock_radius * 2.0


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	var side: float = offset - course.y
	var from_middle: float = sqrt(along * along + side * side) / (tuning.rock_radius * 1.15)
	if from_middle < 1.0:
		cell.rise += tuning.rock_radius * 1.3 * (1.0 - from_middle * from_middle)
