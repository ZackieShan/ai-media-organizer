class_name Storm
extends Node
## Holds the one storm value, from 0 (drizzle) to 1 (downpour).
##
## The rain, the water level and the current all read this. For now it only
## changes when something sets it. The rise and fall over a run arrives with
## the storm cycle step.

signal intensity_changed(intensity: float)

@export var tuning: Tuning

var intensity: float = 0.0:
	set(value):
		var clamped: float = clampf(value, 0.0, 1.0)
		if is_equal_approx(clamped, intensity):
			return
		intensity = clamped
		intensity_changed.emit(intensity)


func _ready() -> void:
	intensity = tuning.storm_start


func nudge(steps: float) -> void:
	intensity += steps * tuning.storm_key_step
