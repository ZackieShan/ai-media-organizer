class_name Pothole
extends FlowObstacle
## A pothole in the gutter. The street cuts the hole into the ground, and
## the water fills it: a slack pool that turns slowly and holds on to
## whatever drifts in. When the gutter runs dry it is the last puddle left.


func distance() -> float:
	return tuning.pothole_distance


func reach_upstream() -> float:
	return 0.0


func reach_downstream() -> float:
	return 0.0
