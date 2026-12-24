class_name FlowObstacle
extends Node3D
## Something in the gutter that changes the water around it. The base for the
## leaf dam, the tire and the driveway dip.
##
## An obstacle says where it is, how far its effect reaches, and how it bends
## the flow at any spot inside that reach. The flow field bakes that into its
## grid, and bakes it again whenever the obstacle emits [signal flow_changed].

## Every obstacle joins this group so the flow field can find it.
const GROUP: StringName = &"flow_obstacles"

## The obstacle's effect on the water has changed and needs baking again.
signal flow_changed(obstacle: FlowObstacle)

@export var tuning: Tuning
@export var street: Street


func _enter_tree() -> void:
	add_to_group(GROUP)


## Distance along the gutter where the obstacle sits.
func distance() -> float:
	return 0.0


## How far upstream of [method distance] the obstacle changes the water.
func reach_upstream() -> float:
	return 1.0


## How far downstream of [method distance] the obstacle changes the water.
func reach_downstream() -> float:
	return 1.0


## Bends the flow at one spot. [param along] is metres downstream of the
## obstacle (negative is upstream), [param offset] is metres out from the curb.
func shape_flow(_along: float, _offset: float, _cell: FlowCell) -> void:
	pass


## A smooth 0 to 1 ramp as [param value] goes from [param from] to [param to].
static func ramp(value: float, from: float, to: float) -> float:
	return smoothstep(from, to, value)


## A smooth bump that is 1 at [param centre] and fades to 0 [param width] away.
static func bump(value: float, centre: float, width: float) -> float:
	return 1.0 - smoothstep(0.0, width, absf(value - centre))
