class_name Storm
extends Node
## Holds the one storm value, from 0 (drizzle) to 1 (downpour), and is the
## game's clock. The value follows the storm curve in the tuning resource
## over the length of the storm, rising to a downpour and easing off until
## the rain stops. The rain, the water level and the current all read it.

signal intensity_changed(intensity: float)
## The rain has stopped. The day is over.
signal ended

## What sort of day it turned out to be. No two sails get quite the same storm.
enum Kind {
	## Rain that keeps on much the same.
	STEADY,
	## Squalls, with lulls between them.
	SQUALLY,
	## Fewer, bigger squalls, a stronger wind and a lot of lightning.
	THUNDERSTORM,
}

@export var tuning: Tuning

## Seconds since the storm began.
var elapsed: float = 0.0
## What sort of storm this one is.
var kind: Kind = Kind.STEADY
## False while the storm is held at a fixed strength by the debug keys.
var auto: bool = true

## How hard it is raining right now, for anything that has no storm to ask.
static var now: float = 0.0

var intensity: float = 0.0:
	set(value):
		var clamped: float = clampf(value, 0.0, 1.0)
		if is_equal_approx(clamped, intensity):
			return
		intensity = clamped
		now = clamped
		intensity_changed.emit(intensity)

var _over: bool = false
## How heavy this storm is against the street's usual one.
var _weight: float = 1.0
## Where its squalls come from.
var _bands: FastNoiseLite = FastNoiseLite.new()
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
## A cloudburst on top of the storm curve: how much, for how long, and how long is left.
var _surge: float = 0.0
var _surge_time: float = 1.0
var _surge_left: float = 0.0


func _ready() -> void:
	_random.randomize()
	_bands.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_bands.frequency = 1.0
	restart()


func _physics_process(delta: float) -> void:
	if not auto or _over:
		return
	elapsed += delta
	_surge_left = maxf(_surge_left - delta, 0.0)
	# A cloudburst comes on fast and eases off.
	var burst: float = _surge * sin(PI * pow(1.0 - _surge_left / _surge_time, 0.6)) if _surge_left > 0.0 else 0.0
	intensity = maxf(_strength_at(elapsed) + burst, 0.0)
	if elapsed >= tuning.storm_length:
		_over = true
		ended.emit()


## Starts the storm again from the beginning.
func restart() -> void:
	elapsed = 0.0
	_over = false
	_surge_left = 0.0
	auto = true
	_draw_day()
	intensity = _strength_at(0.0)


## True once the rain has stopped.
func is_over() -> bool:
	return _over


## A cloudburst: the rain comes down this much harder for a while, on top
## of whatever the storm is doing. A minus amount is a break in the clouds.
func surge(amount: float, seconds: float) -> void:
	_surge = amount
	_surge_time = maxf(seconds, 0.1)
	_surge_left = _surge_time


## Debug: steps the storm up or down and holds it there.
func nudge(steps: float) -> void:
	auto = false
	intensity += steps * tuning.storm_key_step


## Debug: switches between following the storm curve and holding still.
func toggle_auto() -> void:
	auto = not auto


## How hard it will be raining in so many seconds, as far as the sky can tell.
func coming(seconds: float) -> float:
	return clampf(_strength_at(elapsed + seconds), 0.0, 1.0) if auto and not _over else intensity


## What the sky says about today, in words. Empty when there is nothing to say.
func forecast() -> String:
	if tuning.storm_strength < 0.5 or tuning.storm_squalls <= 0.0:
		return ""
	match kind:
		Kind.SQUALLY:
			return "Squalls today. It comes in bursts, so pick your moment."
		Kind.THUNDERSTORM:
			return "A thunderstorm today. Watch the sky."
	return "Steady rain today."


## How much lightning this storm has against the usual.
func lightning_share() -> float:
	return [0.35, 0.8, 2.0][kind]


## How hard this storm blows against the usual.
func wind_share() -> float:
	return [0.85, 1.1, 1.2][kind]


## Picks what sort of storm it is this time.
func _draw_day() -> void:
	_bands.seed = _random.randi_range(1, 1000000)
	kind = _random.rand_weighted(tuning.storm_kinds) as Kind
	_weight = _random.randf_range(1.0 - tuning.storm_luck, 1.0 + tuning.storm_luck)


## The street's own storm, with squalls and lulls crossing over it.
func _strength_at(seconds: float) -> float:
	var steady: float = tuning.storm_strength * tuning.storm_curve.sample_baked(clampf(seconds / tuning.storm_length, 0.0, 1.0))
	if steady <= 0.0:
		return 0.0
	var gap: float = tuning.storm_squall_gap * [1.0, 0.7, 1.4][kind]
	# Squalls come on fast and are over sooner than the lulls between them.
	var band: float = clampf(_bands.get_noise_1d(seconds * 0.55 / gap) * 1.9, -1.0, 1.0)
	var swing: float = tuning.storm_squalls * [0.35, 1.0, 1.2][kind] * band
	# Not in the first few seconds, so nobody sets off into the worst of it.
	return steady * maxf(_weight * [1.0, 0.88, 0.85][kind] + swing * smoothstep(3.0, 15.0, seconds), 0.15)
