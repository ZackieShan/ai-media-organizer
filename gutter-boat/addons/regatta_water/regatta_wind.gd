class_name RegattaWind
extends RefCounted
## Horizontal wind in world space, in m/s at a reference height of 2 m.
## Advance once per simulation tick. Queries have no side effects.

const REFERENCE_HEIGHT := 2.0
var steady := Vector3.ZERO
var gustiness := 0.2
var flurry_size := 2.5
var front := Vector3.ZERO
var spread := 1.0
var remaining := 0.0
var peak := Vector3.ZERO
var _velocity := Vector3.ZERO
var _duration := 1.0
var _time := 0.0
var _carried := Vector3.ZERO
var _noise := FastNoiseLite.new()


func _init(noise_seed: int = 5) -> void:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.seed = noise_seed


## A moving Gaussian front crosses target halfway through the gust.
func gust(target: Vector3, velocity: Vector3, duration: float) -> void:
	_velocity = Vector3(velocity.x, 0.0, velocity.z)
	_duration = maxf(duration, 0.001)
	remaining = _duration
	spread = maxf(_velocity.length() * _duration / 5.0, 0.001)
	front = target - _velocity * (_duration * 0.5)
	peak = Vector3.ZERO


func advance(delta: float) -> void:
	_time += delta
	# Advect the noise with the mean flow. Sampling the field from a
	# different camera must never change the next simulation step.
	_carried += steady * delta
	if remaining > 0.0:
		front += _velocity * minf(delta, remaining)
		remaining = maxf(remaining - delta, 0.0)
		# Ease the front in and out even at points far from its target.
		peak = _velocity * smoothstep(0.0, 0.12, minf(remaining, _duration - remaining) / _duration)


func overhead(spot: Vector3) -> Vector3:
	var blowing := steady
	if remaining > 0.0:
		var behind := (spot - front).dot(_velocity.normalized()) / spread
		blowing += peak * exp(-0.5 * behind * behind)
	if gustiness > 0.0:
		var pos := (spot - _carried) / maxf(flurry_size, 0.001)
		var amplitude := blowing.length() * gustiness * 3.4
		blowing.x += amplitude * _noise.get_noise_3d(pos.x, pos.z, _time * 0.35)
		blowing.z += amplitude * _noise.get_noise_3d(pos.x + 71.3, pos.z - 19.7, _time * 0.35)
	return blowing


static func height_factor(height: float, roughness: float) -> float:
	var z0 := maxf(roughness, 0.000001)
	return log(1.0 + maxf(height, 0.0) / z0) / log(1.0 + REFERENCE_HEIGHT / z0)


## Fraction of the normal wind component left beside a wall. Positive
## crosswind blows from the wall toward the sample.
static func shelter_factor(crosswind: float, offset: float, height: float,
		wall: float, lee_reach: float, residual: float) -> float:
	if wall <= 0.0 or offset < 0.0:
		return 1.0
	if crosswind > 0.0:
		var reach := wall * lee_reach
		if offset >= reach:
			return 1.0
		var top := wall * (1.0 - offset / reach)
		var inside := 1.0 - smoothstep(top * 0.5, top + wall * 0.5, height)
		return lerpf(1.0, residual, inside * (1.0 - smoothstep(reach * 0.6, reach, offset)))
	var stopped := (1.0 - smoothstep(0.0, wall * 2.0, offset)) * (1.0 - smoothstep(wall * 0.7, wall * 1.5, height))
	return lerpf(1.0, residual, stopped)
