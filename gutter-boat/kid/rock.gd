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
	return tuning.rock_reach


func reach_downstream() -> float:
	return tuning.rock_wake + 0.1


func shape_flow(along: float, offset: float, cell: FlowCell) -> void:
	var radius: float = tuning.rock_radius
	var side: float = offset - course.y
	var across: float = absf(side)
	if across > tuning.rock_spread + radius * 4.0:
		return
	# Nothing flows through the rock itself, and a slack wake trails behind it.
	var blocked: float = 1.0 - smoothstep(radius * 0.6, radius * 1.7, sqrt(along * along + side * side))
	var wake: float = (
		ramp(along, 0.0, radius)
		* (1.0 - ramp(along, radius, tuning.rock_wake))
		* (1.0 - smoothstep(radius * 0.8, radius * 2.4, across))
	)
	cell.speed_scale *= lerpf(1.0, 0.08, maxf(blocked, wake * tuning.rock_slack))
	cell.roughness += tuning.rock_roughness * wake
	# What cannot go through goes round, faster, down both flanks.
	var flank: float = bump(along, radius, radius * 4.0) * bump(across, radius * 2.2, radius * 2.0)
	cell.speed_scale *= 1.0 + tuning.rock_squeeze * flank
	# The water parts ahead of the rock and closes in again behind it.
	var near: float = 1.0 - smoothstep(radius, tuning.rock_spread, across)
	var parting: float = ramp(along, -tuning.rock_reach, -radius * 0.5) * (1.0 - ramp(along, 0.0, radius * 2.5))
	var closing: float = ramp(along, radius, radius * 3.0) * (1.0 - ramp(along, radius * 3.0, tuning.rock_wake))
	var away: float = 1.0 if side >= 0.0 else -1.0
	cell.side_push += away * near * tuning.rock_turn * (parting - 0.35 * closing)
	# It piles up a little in front and drops away behind.
	var pile: float = bump(along, -radius * 1.5, radius * 3.0) * (1.0 - smoothstep(radius, radius * 4.0, across))
	cell.depth_scale *= 1.0 + tuning.rock_backup * (pile - 0.6 * wake)
