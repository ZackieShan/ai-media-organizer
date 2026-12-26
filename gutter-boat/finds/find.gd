class_name Find
extends Node3D
## One boat part caught in the gutter: a cork wedged against the curb, a
## feather stuck to the wet road. It bobs where it is until the kid's boat
## brushes past it or the kid clicks on it, and then it is the kid's for
## good.

## The kid has it now.
signal taken

var tuning: Tuning
var flow: FlowField
var street: Street
var kind: BoatPart
## Where it is caught: x is distance along the gutter, y is offset from the curb.
var course: Vector2 = Vector2.ZERO
## Picks which way round it lies, so the same number gives the same find.
var variety: int = 0

var _age: float = 0.0
var _look: Node3D = null


func _ready() -> void:
	_look = PartLook.build(kind, variety)
	# A sail lies flat on the water. Everything else floats as it would.
	if kind.shape == BoatPart.Shape.SAIL:
		_look.basis = Basis(Vector3.RIGHT, PI * 0.5)
	add_child(_look)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Kid.TOUCHABLE_LAYER
	body.collision_mask = 0
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = tuning.find_reach * 0.6
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = ball
	body.add_child(shape)
	add_child(body)
	_age = float(variety) * 1.7
	_settle()
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_age += delta
	_settle()
	for node: Node in get_tree().get_nodes_in_group(&"player_boat"):
		if (node as Node3D).global_position.distance_to(global_position) <= tuning.find_reach:
			taken.emit()
			return


## A click: the kid picks it out of the water.
func poke(_at: Vector3) -> void:
	taken.emit()


## Rides the water where it is caught, rocking and turning a little.
func _settle() -> void:
	var water: FlowSample = flow.sample_course(course.x, course.y)
	var at: Vector3 = street.to_world(course.x, course.y)
	at.y = maxf(water.surface_y, water.ground_y + kind.height * 0.3) + kind.height * 0.15
	at.y += sin(_age * 2.3) * 0.0015
	var heading: Basis = Basis.looking_at(street.tangent_at(course.x), Vector3.UP)
	heading = heading.rotated(Vector3.UP, float(variety) * 1.3 + sin(_age * 0.7) * 0.25)
	global_transform = Transform3D(heading.rotated(heading.x, sin(_age * 1.9) * 0.06), at)
