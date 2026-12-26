class_name Fall
extends RefCounted
## Water arriving in the gutter with force behind it: the jet from a
## hydrant, a pipe emptying through the curb, a hose, a main welling up
## through the road. The solver is given the water itself and the speed it
## arrives at. This is the other half: the same stream striking whatever is
## floating where it lands. A hull under it is shoved the way the water is
## going, pushed down by what falls on it, and drenched.
##
## Whoever pours the water keeps one of these, hands it to the flow field
## (FlowField.add_fall) and keeps its numbers up to date.

## Where it lands: x is distance along the gutter, y is offset from the curb.
var centre: Vector2 = Vector2.ZERO
## How far the landing reaches along the street and across it.
var reach: Vector2 = Vector2(0.1, 0.1)
## The water's velocity as it arrives, in the world.
var velocity: Vector3 = Vector3.ZERO
## How much water, in cubic metres a second.
var flow: float = 0.0
## From 0 (shut off) to 1 (full on).
var strength: float = 1.0


## How much of the stream reaches a spot: 1 at the middle of the landing,
## fading to nothing at its edge.
func hit(distance: float, offset: float) -> float:
	if strength <= 0.0 or flow <= 0.0:
		return 0.0
	var from_centre: Vector2 = (Vector2(distance, offset) - centre) / reach
	var inside: float = maxf(1.0 - from_centre.length_squared(), 0.0)
	return inside * inside * strength


## How fast water piles on to whatever lies in the middle of the landing,
## in metres of depth a second. The landing fades toward its edge, so its
## middle takes three times its share.
func flux() -> float:
	return flow * 3.0 / (PI * reach.x * reach.y)
