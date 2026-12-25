class_name Pothole
extends FlowObstacle
## A pothole in the gutter. The street cuts the hole itself. This is what the
## hole does to the water: a slack, slowly turning pool that holds on to
## whatever drifts in, with a boil where the current climbs back out. When
## the gutter runs dry it is the last puddle left.


func distance() -> float:
	return tuning.pothole_distance


func reach_upstream() -> float:
	return tuning.pothole_length


func reach_downstream() -> float:
	return tuning.pothole_length * 1.6


func shape_flow(along: float, offset: float, cell: FlowCell) -> void:
	var forward: float = along / (tuning.pothole_length * 0.5)
	var sideways: float = (offset - tuning.pothole_offset) / (tuning.pothole_width * 0.5)
	var from_middle: float = sqrt(forward * forward + sideways * sideways)
	var inside: float = 1.0 - smoothstep(0.5, 1.25, from_middle)
	cell.speed_scale *= lerpf(1.0, tuning.pothole_slack, inside)
	# The pool turns slowly on itself.
	cell.side_push += tuning.pothole_turn * forward * inside
	cell.speed_scale -= tuning.pothole_turn * sideways * inside
	# Where the current climbs out over the downstream rim it boils.
	var rim: float = bump(forward, 1.2, 0.9) * (1.0 - smoothstep(0.6, 1.5, absf(sideways)))
	cell.roughness += tuning.pothole_boil * rim
