class_name DebrisSpawner
extends Node3D
## Feeds junk into the gutter. A few pieces are already lying about when the
## day starts. After that the storm brings more: the harder it rains, the
## more often something washes down from the top of the block or slides in
## off the road ahead of the boat. It never keeps more than the limit in the
## tuning resource afloat at once.

@export var tuning: Tuning
@export var street: Street
@export var flow: FlowField
@export var storm: Storm
@export var drain: StormDrain

## The boat the junk is thrown in ahead of. Set by the game loop.
var target: FloatingBody = null

var _pieces: Array[Debris] = []
var _wait: float = 0.0
var _made: int = 0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_random.seed = 77
	drain.swallowed.connect(_on_drain_swallowed)
	_wait = 2.0
	_scatter.call_deferred()


func _physics_process(delta: float) -> void:
	_clear_away()
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = lerpf(tuning.debris_gap_drizzle, tuning.debris_gap_downpour, storm.intensity)
	_wait *= _random.randf_range(0.6, 1.4)
	if _pieces.size() >= tuning.debris_limit:
		return
	var ahead: bool = (
		target != null and is_instance_valid(target)
		and storm.intensity >= tuning.debris_side_storm
		and _random.randf() < tuning.debris_side_share
	)
	if ahead:
		var distance: float = target.course.x + _random.randf_range(
			tuning.debris_ahead_min, tuning.debris_ahead_max
		)
		if distance < street.drain_start() - 2.0:
			# Sliding in off the road, at the shallow edge of the water.
			var depth: float = flow.sample_course(distance, tuning.channel_offset).depth
			var edge: float = tuning.channel_offset + maxf(depth - 0.025, 0.0) / tuning.pan_slope
			_spawn(distance, edge)
			return
	_spawn(_random.randf_range(0.3, 0.9), tuning.channel_offset + _random.randf_range(-0.08, 0.15))


## How many pieces of junk are in the gutter right now.
func count() -> int:
	return _pieces.size()


## The junk lying about before the first boat is launched.
func _scatter() -> void:
	for index: int in tuning.debris_start_count:
		var distance: float = lerpf(
			3.0, street.drain_start() - 3.0, (float(index) + _random.randf()) / float(tuning.debris_start_count)
		)
		_spawn(distance, tuning.channel_offset + _random.randf_range(0.0, 0.5))


## Drops one piece of a chosen kind into the gutter, moving as told on top
## of the water's own speed.
func drop(kind: Debris.Kind, distance: float, offset: float, thrown: Vector3 = Vector3.ZERO) -> Debris:
	var piece: Debris = _spawn(distance, offset, kind)
	piece.linear_velocity += thrown
	return piece


func _spawn(distance: float, offset: float, chosen: int = -1) -> Debris:
	var piece: Debris = Debris.new()
	var roll: float = _random.randf()
	if chosen >= 0:
		piece.kind = chosen as Debris.Kind
	elif roll < tuning.duck_share:
		piece.kind = Debris.Kind.DUCK
	else:
		# What mostly comes down a gutter is what fell off the trees. The rest is what people dropped.
		var pool: Array[Debris.Kind] = [
			Debris.Kind.TWIG, Debris.Kind.TWIG, Debris.Kind.TWIG, Debris.Kind.LEAF, Debris.Kind.LEAF, Debris.Kind.LEAF,
			Debris.Kind.BALL, Debris.Kind.CAN, Debris.Kind.CAN, Debris.Kind.CUP, Debris.Kind.CUP,
			Debris.Kind.BOTTLE, Debris.Kind.BOTTLE, Debris.Kind.CARTON, Debris.Kind.FLIP_FLOP,
			Debris.Kind.CRISP_PACKET, Debris.Kind.CRISP_PACKET, Debris.Kind.FEATHER,
		]
		piece.kind = pool[_random.randi() % pool.size()]
	_made += 1
	piece.variety = _made
	piece.tuning = tuning
	piece.flow = flow
	var water: FlowSample = flow.sample_course(distance, offset)
	var at: Vector3 = street.to_world(distance, offset)
	at.y = maxf(water.surface_y, water.ground_y) + 0.06
	var heading: Basis = Basis.looking_at(street.tangent_at(distance), Vector3.UP).rotated(
		Vector3.UP, _random.randf_range(0.0, TAU)
	)
	piece.transform = Transform3D(heading, at)
	piece.linear_velocity = water.velocity
	add_child(piece)
	piece.reset_physics_interpolation()
	_pieces.append(piece)
	return piece


## Drops pieces that have left the block.
func _clear_away() -> void:
	var lowest: float = street.position_at(street.length).y - 2.0
	for index: int in range(_pieces.size() - 1, -1, -1):
		var piece: Debris = _pieces[index]
		if not is_instance_valid(piece):
			_pieces.remove_at(index)
		elif piece.global_position.y < lowest or not piece.visible:
			piece.queue_free()
			_pieces.remove_at(index)


func _on_drain_swallowed(body: Node3D) -> void:
	var piece: Debris = body as Debris
	if piece != null and not piece.finished:
		piece.go_down_drain(drain.throat())
