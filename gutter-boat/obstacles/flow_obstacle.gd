class_name FlowObstacle
extends Node3D
## Something in the gutter that changes the water around it. The base for
## every hazard on the block.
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


## Water this obstacle adds to the gutter from here on downstream, as extra
## depth over the low line at the given storm strength. Negative takes water
## away. A hose adds, a crack leaks.
func inflow(_storm_strength: float) -> float:
	return 0.0


## Distance over which that water spreads into the flow.
func inflow_mix() -> float:
	return 1.0


## Triangles of a patch of gutter bed raised above the street, for collision.
## [param alongs] are metres from [method distance], [param rises] the height
## added at each of them, [param offsets] the distances out from the curb.
func bed_patch(
	alongs: PackedFloat32Array, rises: PackedFloat32Array, offsets: PackedFloat32Array
) -> PackedVector3Array:
	var faces: PackedVector3Array = PackedVector3Array()
	for i: int in alongs.size() - 1:
		for j: int in offsets.size() - 1:
			var a: Vector3 = _bed_point(alongs[i], offsets[j], rises[i])
			var b: Vector3 = _bed_point(alongs[i], offsets[j + 1], rises[i])
			var c: Vector3 = _bed_point(alongs[i + 1], offsets[j + 1], rises[i + 1])
			var d: Vector3 = _bed_point(alongs[i + 1], offsets[j], rises[i + 1])
			faces.append_array(PackedVector3Array([a, c, d, a, b, c]))
	return faces


func _bed_point(along: float, offset: float, rise: float) -> Vector3:
	return street.to_world(distance() + along, offset, street.profile_height(offset) + rise)


## A smooth 0 to 1 ramp as [param value] goes from [param from] to [param to].
static func ramp(value: float, from: float, to: float) -> float:
	return smoothstep(from, to, value)


## A smooth bump that is 1 at [param centre] and fades to 0 [param width] away.
static func bump(value: float, centre: float, width: float) -> float:
	return 1.0 - smoothstep(0.0, width, absf(value - centre))
