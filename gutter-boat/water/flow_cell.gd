class_name FlowCell
extends RefCounted
## How one spot in the gutter differs from plain open flow. Obstacles write
## these, the flow field and the water shader read them.

## Multiplies the water depth. Above 1 the water pools, below 1 it runs thin.
var depth_scale: float = 1.0
## Multiplies the current speed. Above 1 is a chute, 0 is blocked, below 0 runs backward.
var speed_scale: float = 1.0
## Extra roughness. 0 is normal, 1 doubles the wave height and shows white water.
var roughness: float = 0.0
## Sideways current as a share of the open-flow speed here. Positive pushes out toward the road.
var side_push: float = 0.0


func reset() -> void:
	depth_scale = 1.0
	speed_scale = 1.0
	roughness = 0.0
	side_push = 0.0
