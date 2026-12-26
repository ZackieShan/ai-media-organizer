class_name Happenings
extends Node
## The things that just happen on a wet street while a boat is out: a car
## goes by, somebody empties a bucket upstream, the rain comes down in a
## sheet, a gust throws twigs into the gutter, a ball gets away from
## someone, a duck turns up, the hydrant lets go. Which one, and when, is
## down to chance, so no two runs are the same. How often, and how likely
## each is, are in the tuning resource, and a street can have its own.
##
## Each one is real: it goes through the same water, wind and junk as
## everything else, and what it does to the boat is whatever that does.

## Something has started. [param words] is a short line to tell the kid.
signal happened(words: String)

@export var tuning: Tuning
@export var street: Street
@export var flow: FlowField
@export var storm: Storm

## Set by the game loop. Any of these may be missing on a street.
var car: Car = null
var hydrant: Hydrant = null
var debris: DebrisSpawner = null
var wind: Wind = null
## The boat things happen around. Nothing happens while there is none.
var target: FloatingBody = null

var _wait: float = 0.0
var _last: StringName = &""
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
## A wave on its way: how long it has left to pour, and where.
var _wave_left: float = 0.0
var _wave_at: Vector2 = Vector2.ZERO


func _ready() -> void:
	_random.randomize()
	_wait = tuning.happening_first_wait
	if car != null:
		car.coming.connect(func() -> void: happened.emit("A car is coming."))
	if hydrant != null:
		hydrant.burst.connect(func() -> void: happened.emit("The hydrant has burst."))


## Starts the wait again, for a new boat.
func restart() -> void:
	_wait = tuning.happening_first_wait
	_wave_left = 0.0


func _physics_process(delta: float) -> void:
	if _wave_left > 0.0:
		_wave_left -= delta
		# Litres over the time, onto the patch, as metres of depth a second.
		var patch: Vector2 = Vector2(tuning.wave_reach, tuning.wave_reach * 0.6)
		var rate: float = tuning.wave_water * 0.001 / tuning.wave_time / (patch.x * patch.y * 4.0)
		flow.disturb(_wave_at, patch, rate, Vector2(tuning.wave_speed, 0.0), tuning.wave_shove)
	if target == null or not is_instance_valid(target) or target.finished or tuning.happening_gap_max <= 0.0:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	# Things come thicker in a downpour.
	var calm: float = lerpf(1.3, 0.7, storm.intensity)
	_wait = _random.randf_range(tuning.happening_gap_min, tuning.happening_gap_max) * calm
	var pick: StringName = _pick()
	if pick != &"":
		start(pick)


## Makes one thing happen now. False if it cannot on this street right now.
func start(what: StringName) -> bool:
	if not _can(what):
		return false
	_last = what
	var along: float = target.course.x if target != null and is_instance_valid(target) else tuning.launch_distance
	match what:
		&"car":
			# The car says it is coming itself.
			car.drive_by(_random.randf_range(tuning.car_wheel_near, tuning.car_wheel_far))
		&"wave":
			_wave_at = Vector2(maxf(along - tuning.wave_behind, 0.6), tuning.channel_offset + 0.12)
			_wave_left = tuning.wave_time
			happened.emit("Here comes a wave.")
		&"cloudburst":
			storm.surge(tuning.cloudburst_gain, tuning.cloudburst_time)
			happened.emit("It is pouring.")
		&"flurry":
			wind.gust(_random.randf() * TAU, tuning.flurry_gust)
			for index: int in tuning.flurry_twigs:
				var ahead: float = along + _random.randf_range(tuning.flurry_ahead * 0.4, tuning.flurry_ahead)
				if ahead < street.drain_start() - 1.5:
					debris.drop(Debris.Kind.TWIG, ahead, tuning.channel_offset + _random.randf_range(0.0, 0.35))
			happened.emit("The wind is up.")
		&"ball":
			# It rolls in off the road, across the water toward the curb.
			var ahead: float = minf(along + tuning.ball_ahead, street.drain_start() - 1.5)
			var roll: Vector3 = -street.road_dir_at(ahead) * tuning.ball_speed + street.tangent_at(ahead) * 0.3
			debris.drop(Debris.Kind.BALL, ahead, tuning.ball_from, roll)
			happened.emit("A ball got away.")
		&"duck":
			var ahead: float = minf(along + tuning.ball_ahead, street.drain_start() - 1.5)
			debris.drop(Debris.Kind.DUCK, ahead, tuning.channel_offset + 0.2)
			happened.emit("Look, a duck.")
		&"hydrant":
			# The hydrant says so itself.
			hydrant.open(tuning.hydrant_burst_length * 0.5)
	return true


## Picks what happens next by its chances, among what can happen here and
## now, and never the same thing twice running.
func _pick() -> StringName:
	var names: Array[StringName] = []
	var chances: PackedFloat32Array = PackedFloat32Array()
	for what: StringName in tuning.happening_chances:
		var chance: float = tuning.happening_chances[what]
		if chance > 0.0 and what != _last and _can(what):
			names.append(what)
			chances.append(chance)
	if names.is_empty():
		return &""
	return names[_random.rand_weighted(chances)]


func _can(what: StringName) -> bool:
	match what:
		&"car":
			return car != null and not car.is_driving()
		&"wave":
			return _wave_left <= 0.0
		&"cloudburst":
			return storm.auto and not storm.is_over()
		&"flurry":
			return wind != null and debris != null
		&"ball", &"duck":
			return debris != null and debris.count() < tuning.debris_limit + 2
		&"hydrant":
			return hydrant != null and not hydrant.is_open
	return false
