class_name FlowPulse
extends RefCounted
## A short-lived disturbance in the water, made by the stick. Either a ring
## spreading out from a poke, or a straight wave front sent by a drag.
## It lifts the surface and pushes the current as it passes, then fades.

## Where it started. Drifts downstream with the water.
var origin: Vector3 = Vector3.ZERO
## Level direction a wave front travels. Zero for a ring.
var direction: Vector3 = Vector3.ZERO
var age: float = 0.0
var life: float = 1.0
## How fast the ring grows or the front travels.
var speed: float = 1.0
## Height of the crest when fresh.
var height: float = 0.01
## How hard the crest pushes the water when fresh, in metres per second.
var push: float = 1.0
## Thickness of the crest.
var thickness: float = 0.07
## Half the length of a wave front. Unused by rings.
var half_length: float = 0.2


func is_ring() -> bool:
	return direction == Vector3.ZERO


## How far the crest has travelled from the origin.
func front() -> float:
	return speed * age


## Strength left, from 1 when fresh to 0 when spent.
func fade() -> float:
	return clampf(1.0 - age / life, 0.0, 1.0)


## How strongly the crest is felt at a world position, from 0 to 1, before fading.
func crest(at: Vector3) -> float:
	var x: float = at.x - origin.x
	var z: float = at.z - origin.z
	if is_ring():
		var miss: float = sqrt(x * x + z * z) - front()
		return exp(-miss * miss / (thickness * thickness))
	var along: float = x * direction.x + z * direction.z
	var across_squared: float = maxf(x * x + z * z - along * along, 0.0)
	var miss_front: float = along - front()
	return (
		exp(-miss_front * miss_front / (thickness * thickness))
		* exp(-across_squared / (half_length * half_length))
	)


## Level direction the crest pushes the water at a world position.
func push_direction(at: Vector3) -> Vector3:
	if not is_ring():
		return direction
	var outward: Vector3 = Vector3(at.x - origin.x, 0.0, at.z - origin.z)
	var distance: float = outward.length()
	return outward / distance if distance > 0.001 else Vector3.ZERO
