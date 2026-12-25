class_name BedCell
extends RefCounted
## What obstacles do to one cell of the gutter bed. The flow field starts
## each cell off as plain street and lets every obstacle that reaches it
## change these numbers. The water then does whatever the bed makes it do.

## Height added to the bed. A rock, a dam and a tyre are all just bed that
## stands higher than the water.
var rise: float = 0.0
## Manning roughness of the bed. Smooth concrete is 0.016, gravel 0.04.
var roughness: float = 0.016
## Water arriving here whatever the weather, as metres of depth a second.
var source: float = 0.0
## Water arriving here at the height of the storm, as metres of depth a second.
var storm_source: float = 0.0
## Speed of that arriving water: x along the street, y out from the curb.
var push: Vector2 = Vector2.ZERO
## Share of the water here that drains away each second. A crack, a grate.
var drain: float = 0.0


func reset(base_roughness: float) -> void:
	rise = 0.0
	roughness = base_roughness
	source = 0.0
	storm_source = 0.0
	push = Vector2.ZERO
	drain = 0.0
