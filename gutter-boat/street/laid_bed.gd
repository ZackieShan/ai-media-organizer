class_name LaidBed
extends RefCounted
## Ground that is not the street's own smooth shape: a road of stones, or
## the bed of a stream. The water, the things that hit the ground and the
## picture all ask the same one, so what looks proud is what the water has
## to go round.


## How much higher or lower than the street's smooth shape the ground is here.
func height(_distance: float, _offset: float) -> float:
	return 0.0


## Draws the ground and gives back its triangles for things to hit, in [param _parent]'s own space.
func build(_street: Street, _parent: Node3D) -> PackedVector3Array:
	return PackedVector3Array()
