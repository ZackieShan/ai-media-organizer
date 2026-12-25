class_name DrivewayDip
extends FlowObstacle
## Where a driveway crosses the gutter: the bed humps up gently and then
## breaks off in a short drop. The street builds both into the ground, and
## the water does the rest by itself: it slows and pools on the hump, pours
## over the break as a short waterfall, and stands up in a wave at its foot.


func distance() -> float:
	return tuning.dip_distance


func reach_upstream() -> float:
	return 0.0


func reach_downstream() -> float:
	return 0.0
