class_name StormDrain
extends FlowObstacle
## The storm drain at the end of the block: an opening in the curb that
## swallows the water, and any boat that reaches it. The street builds the
## opening. This pulls the water in toward it and reports what goes down.

## A floating body has reached the opening.
signal swallowed(body: Node3D)

@onready var _mouth: Area3D = $Mouth
@onready var _mouth_shape: CollisionShape3D = $Mouth/Shape


func _ready() -> void:
	var span: float = street.drain_end() - street.drain_start()
	var middle_distance: float = street.drain_start() + span * 0.5
	var along: Vector3 = street.tangent_at(middle_distance)
	var across: Vector3 = street.road_dir_at(middle_distance)
	var middle: Vector3 = street.to_world(middle_distance, tuning.drain_catch_width * 0.5, 0.15)
	global_transform = Transform3D(Basis(across, Vector3.UP, -along), middle)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(tuning.drain_catch_width, 0.4, span * 0.9)
	_mouth_shape.shape = box
	_mouth.body_entered.connect(_on_mouth_body_entered)


## Where something swallowed by the drain ends up: inside the curb, out of sight.
func throat() -> Vector3:
	var middle_distance: float = (street.drain_start() + street.drain_end()) * 0.5
	return street.to_world(middle_distance, -0.3, 0.0)


func distance() -> float:
	return street.drain_start()


func reach_upstream() -> float:
	return 0.5


func reach_downstream() -> float:
	return street.length - street.drain_start() + 0.5


func shape_flow(along: float, _offset: float, cell: FlowCell) -> void:
	var span: float = street.drain_end() - street.drain_start()
	# Everything is drawn in toward the curb, harder the closer it gets.
	var slowed: float = lerpf(1.0, 0.3, ramp(along, 0.0, span))
	cell.side_push -= tuning.drain_pull * ramp(along, -0.4, span * 0.5) * slowed
	if along <= 0.0:
		return
	# Across the opening the water pours away: slower, thinner, churning.
	cell.speed_scale *= slowed
	cell.depth_scale *= 1.0 - ramp(along, span * 0.35, span)
	cell.roughness += 0.6 * bump(along, span * 0.4, span * 0.5)


func _on_mouth_body_entered(body: Node3D) -> void:
	swallowed.emit(body)
