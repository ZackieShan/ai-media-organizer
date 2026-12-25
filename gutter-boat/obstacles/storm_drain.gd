class_name StormDrain
extends FlowObstacle
## The storm drain at the end of the block: an opening in the curb that
## swallows the water, and any boat that reaches it. The bed falls away into
## the opening, so the water turns in and pours down it, and this reports
## what goes down with it.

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
	return 0.1


func reach_downstream() -> float:
	return street.drain_end() - street.drain_start() + 0.1


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	var span: float = street.drain_end() - street.drain_start()
	if along < 0.0 or along > span or offset >= 0.0:
		return
	# Inside the curb the ground drops into the throat of the drain.
	cell.rise -= tuning.curb_height + tuning.drain_throat_drop
	cell.drain += tuning.drain_rate


func _on_mouth_body_entered(body: Node3D) -> void:
	swallowed.emit(body)
