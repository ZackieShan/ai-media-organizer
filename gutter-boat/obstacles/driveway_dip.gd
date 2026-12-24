class_name DrivewayDip
extends FlowObstacle
## Where a driveway crosses the gutter: the bed humps up gently and then
## drops away. The street builds the hump and the drop. This shapes the water
## over them: thin and fast down the drop, piled up and rough just below it.


func distance() -> float:
	return tuning.dip_distance


func reach_upstream() -> float:
	return 0.6


func reach_downstream() -> float:
	return tuning.dip_ramp_length + 2.2


func shape_flow(along: float, _offset: float, cell: FlowCell) -> void:
	var ramp_end: float = tuning.dip_ramp_length
	# Down the drop the water speeds up and thins out.
	var on_drop: float = ramp(along, -0.3, 0.0) * (1.0 - ramp(along, ramp_end, ramp_end + 1.2))
	cell.speed_scale *= lerpf(1.0, tuning.dip_speed, on_drop)
	cell.depth_scale *= lerpf(1.0, 0.8, ramp(along, -0.3, 0.0) * (1.0 - ramp(along, ramp_end * 0.5, ramp_end + 0.2)))
	# At the foot of the drop it piles up into standing white water.
	var foot: float = bump(along, ramp_end + 0.35, 0.8)
	cell.depth_scale *= lerpf(1.0, 1.2, foot)
	cell.roughness += tuning.dip_roughness * foot
