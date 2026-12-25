class_name BoatHandle
extends StaticBody3D
## Something for a click to land on when the boat is too small to hit: a
## ball of nothing around a stranded boat. Clicking it lifts the boat back in.

signal poked

const RADIUS: float = 0.09


func _ready() -> void:
	collision_layer = Kid.TOUCHABLE_LAYER
	collision_mask = 0
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = RADIUS
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = ball
	add_child(shape)


func poke(_at: Vector3) -> void:
	poked.emit()
