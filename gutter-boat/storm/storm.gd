class_name Storm
extends Node
## Holds the one storm value, from 0 (drizzle) to 1 (downpour), and is the
## game's clock. The value follows the storm curve in the tuning resource
## over the length of the storm, rising to a downpour and easing off until
## the rain stops. The rain, the water level and the current all read it.

signal intensity_changed(intensity: float)
## The rain has stopped. The day is over.
signal ended

@export var tuning: Tuning

## Seconds since the storm began.
var elapsed: float = 0.0
## False while the storm is held at a fixed strength by the debug keys.
var auto: bool = true

var intensity: float = 0.0:
	set(value):
		var clamped: float = clampf(value, 0.0, 1.0)
		if is_equal_approx(clamped, intensity):
			return
		intensity = clamped
		intensity_changed.emit(intensity)

var _over: bool = false


func _ready() -> void:
	restart()


func _physics_process(delta: float) -> void:
	if not auto or _over:
		return
	elapsed += delta
	intensity = _strength_at(elapsed)
	if elapsed >= tuning.storm_length:
		_over = true
		ended.emit()


## Starts the storm again from the beginning.
func restart() -> void:
	elapsed = 0.0
	_over = false
	auto = true
	intensity = _strength_at(0.0)


## True once the rain has stopped.
func is_over() -> bool:
	return _over


## Debug: steps the storm up or down and holds it there.
func nudge(steps: float) -> void:
	auto = false
	intensity += steps * tuning.storm_key_step


## Debug: switches between following the storm curve and holding still.
func toggle_auto() -> void:
	auto = not auto


func _strength_at(seconds: float) -> float:
	return tuning.storm_curve.sample_baked(clampf(seconds / tuning.storm_length, 0.0, 1.0))
