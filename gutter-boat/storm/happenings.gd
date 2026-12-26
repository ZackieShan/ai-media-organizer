class_name Happenings
extends Node
## The things that just happen on a wet street while a boat is out: a car
## goes by, somebody empties a bucket upstream, the rain comes down in a
## sheet, a gust throws twigs into the gutter, a ball gets away from
## someone, a duck turns up, the hydrant lets go, somebody else's paper
## boat comes alongside, a tree drops its leaves, thunder, hail, a bottle,
## a lost flip flop, the sun coming out. Which one, and when, is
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
## Hail: how long it has left, and how much of a stone is owed.
var _hail_left: float = 0.0
var _hail_owed: float = 0.0
var _hailstones: GPUParticles3D = null
## Lightning, and the gust on its way behind the thunder.
var _lightning: DirectionalLight3D = null
var _gust_in: float = 0.0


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
	_hail_left = 0.0
	_gust_in = 0.0
	if _hailstones != null:
		_hailstones.emitting = false


func _physics_process(delta: float) -> void:
	if _wave_left > 0.0:
		_wave_left -= delta
		# Litres over the time, onto the patch, as metres of depth a second.
		var patch: Vector2 = Vector2(tuning.wave_reach, tuning.wave_reach * 0.6)
		var rate: float = tuning.wave_water * 0.001 / tuning.wave_time / (patch.x * patch.y * 4.0)
		flow.disturb(_wave_at, patch, rate, Vector2(tuning.wave_speed, 0.0), tuning.wave_shove)
	if _gust_in > 0.0:
		_gust_in -= delta
		if _gust_in <= 0.0 and wind != null:
			wind.gust(_random.randf() * TAU, tuning.thunder_gust)
	_hail(delta)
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
		&"rival":
			# Let go a little way behind, in the quick water, so it comes up alongside.
			var behind: float = maxf(along - tuning.rival_behind, 0.5)
			debris.drop(Debris.Kind.PAPER_BOAT, behind, tuning.channel_offset + 0.16)
			happened.emit("Somebody let a paper boat go. Race it.")
		&"leaves":
			for index: int in tuning.leaf_fall_count:
				var ahead: float = along + _random.randf_range(0.4, tuning.leaf_fall_reach)
				if ahead < street.drain_start() - 1.0:
					# Let go by the tree overhead: each comes down through the wind on its own.
					var leaf: Debris = debris.drop(Debris.Kind.LEAF, ahead, tuning.channel_offset + _random.randf_range(-0.05, 0.45))
					leaf.global_position.y += _random.randf_range(tuning.leaf_fall_from_min, tuning.leaf_fall_from_max)
					leaf.global_basis = Basis.from_euler(Vector3(_random.randf_range(-1.0, 1.0), _random.randf() * TAU, _random.randf_range(-1.0, 1.0)))
					leaf.linear_velocity = Vector3.ZERO
					leaf.reset_physics_interpolation()
			happened.emit("Leaves are coming down.")
		&"thunder":
			_flash()
			_gust_in = tuning.thunder_delay
			storm.surge(tuning.thunder_gain, tuning.thunder_time)
			happened.emit("Thunder. Here comes the wind.")
		&"bottle":
			var behind: float = maxf(along - tuning.bottle_behind, 0.5)
			debris.drop(
				Debris.Kind.BOTTLE, behind, tuning.channel_offset + 0.12, street.tangent_at(behind) * tuning.bottle_speed
			)
			happened.emit("A bottle is coming down behind you.")
		&"hail":
			_hail_left = tuning.hail_time
			happened.emit("Hail. Look at it bounce.")
		&"flip_flop":
			var ahead: float = minf(along + tuning.ball_ahead, street.drain_start() - 1.5)
			var slide: Vector3 = -street.road_dir_at(ahead) * tuning.ball_speed * 0.5
			debris.drop(Debris.Kind.FLIP_FLOP, ahead, tuning.ball_from * 0.7, slide)
			happened.emit("Somebody lost a flip flop.")
		&"sun":
			storm.surge(-tuning.sun_ease, tuning.sun_time)
			happened.emit("The sun is out. Look for the rainbow.")
	return true


## Hailstones come down round the boat: each throws up a little water, and
## the ones that land on the boat knock it.
func _hail(delta: float) -> void:
	if _hail_left <= 0.0:
		return
	_hail_left -= delta
	if target == null or not is_instance_valid(target) or target.finished:
		_hail_left = 0.0
	if _hailstones == null:
		_hailstones = Spray.drops(160, 0.42, 0.009)
		var fall: ParticleProcessMaterial = Spray.flight(_hailstones)
		fall.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		fall.direction = Vector3.DOWN
		fall.spread = 4.0
		fall.initial_velocity_min = 2.5
		fall.initial_velocity_max = 3.5
		_hailstones.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_hailstones)
	if _hail_left <= 0.0:
		_hailstones.emitting = false
		return
	var fall_from: ParticleProcessMaterial = Spray.flight(_hailstones)
	fall_from.emission_box_extents = Vector3(tuning.hail_reach, 0.05, tuning.hail_reach)
	_hailstones.global_position = target.global_position + Vector3.UP * 1.1
	_hailstones.emitting = true
	_hail_owed += tuning.hail_rate * delta
	while _hail_owed >= 1.0:
		_hail_owed -= 1.0
		var away: Vector3 = Vector3(
			_random.randf_range(-1.0, 1.0), 0.0, _random.randf_range(-1.0, 1.0)
		) * tuning.hail_reach
		flow.splash(target.global_position + away, 0.025, tuning.hail_splash)
		# One in a few lands on the boat itself.
		if away.length() < tuning.hail_reach * 0.35:
			target.apply_impulse(Vector3.DOWN * tuning.hail_knock, away * 0.3)


## Lightning: the whole street goes white for a blink, twice.
func _flash() -> void:
	if _lightning == null:
		_lightning = DirectionalLight3D.new()
		_lightning.light_color = Color(0.85, 0.9, 1.0)
		_lightning.shadow_enabled = false
		_lightning.light_energy = 0.0
		_lightning.rotation = Vector3(-1.0, 0.6, 0.0)
		add_child(_lightning)
	var blink: Tween = create_tween()
	blink.tween_property(_lightning, ^"light_energy", tuning.lightning_energy, 0.04)
	blink.tween_property(_lightning, ^"light_energy", 0.0, 0.1)
	blink.tween_interval(0.09)
	blink.tween_property(_lightning, ^"light_energy", tuning.lightning_energy * 0.6, 0.03)
	blink.tween_property(_lightning, ^"light_energy", 0.0, 0.3)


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
		&"ball", &"duck", &"bottle", &"flip_flop", &"rival":
			return debris != null and debris.count() < tuning.debris_limit + 2
		&"leaves":
			return debris != null and debris.count() < tuning.debris_limit + 4
		&"thunder":
			return storm.intensity > 0.45 and _gust_in <= 0.0
		&"hail":
			return storm.intensity > 0.4 and _hail_left <= 0.0
		&"sun":
			return storm.auto and not storm.is_over() and storm.intensity > 0.3
		&"hydrant":
			return hydrant != null and not hydrant.is_open
	return false
