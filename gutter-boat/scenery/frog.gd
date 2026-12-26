class_name Frog
extends Node3D
## A frog sitting on the curb. When the boat comes close it jumps into the
## gutter just ahead of it with a plop that pushes the water about, swims
## off down the current with a few kicks of its back legs, then hops back
## out onto the curb further down.
##
## Its back legs are jointed at the hip, knee and ankle. Sitting, they are
## folded up beside it. In a jump they trail out straight. Swimming, they
## draw up slowly, kick out hard with the feet spread, and trail while it
## glides. Each kick drives the frog forward and shoves water back.

## How far out from straight ahead the thigh, shin and foot point, in
## degrees: folded up to sit, and stretched out behind.
const FOLDED: Vector3 = Vector3(32.0, 176.0, 18.0)
const STRETCHED: Vector3 = Vector3(164.0, 177.0, 186.0)
const THIGH_LENGTH: float = 0.03
const SHIN_LENGTH: float = 0.032
## The share of each stroke spent drawing the legs up, and kicking.
const DRAW_UP: float = 0.34
const KICK: float = 0.16

enum State { SITTING, JUMPING_IN, SWIMMING, JUMPING_OUT }


@export var tuning: Tuning
@export var street: Street
@export var flow: FlowField
## Which entry of the tuning resource's frog distances this frog sits at.
@export var index: int = 0

var _state: State = State.SITTING
## Where the frog is on the course: distance along the gutter and offset from the curb.
var _course: Vector2 = Vector2.ZERO
var _from: Vector3 = Vector3.ZERO
var _to: Vector3 = Vector3.ZERO
var _clock: float = 0.0
var _rest: float = 0.0
var _body: Node3D = null
var _hips: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _ankles: Array[Node3D] = []
## Speed through the water left over from the last kick.
var _glide: float = 0.0
var _kicked: bool = false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build()
	_go_home()


func _process(delta: float) -> void:
	_clock += delta
	match _state:
		State.SITTING:
			_sit(delta)
		State.JUMPING_IN:
			if _hop():
				# Plop. The ring it makes shoves whatever is floating nearby.
				flow.splash(_to, 0.06, 0.008)
				_state = State.SWIMMING
				_clock = 0.0
				_glide = 0.0
				_kicked = false
		State.SWIMMING:
			_swim(delta)
		State.JUMPING_OUT:
			if _hop():
				_state = State.SITTING
				_rest = tuning.frog_rest
				_face(street.road_dir_at(_course.x))
				_pose(1.0, 0.0)


func _sit(delta: float) -> void:
	_rest = maxf(_rest - delta, 0.0)
	var boat: FloatingBody = get_tree().get_first_node_in_group(&"player_boat") as FloatingBody
	if boat == null or boat.finished:
		return
	var ahead: float = _course.x - boat.course.x
	if _rest <= 0.0 and ahead > 0.0 and ahead < tuning.frog_notice:
		_course = Vector2(_course.x + 0.25, tuning.channel_offset + 0.06)
		var water: FlowSample = flow.sample_course(_course.x, _course.y)
		_start_hop(Vector3(
			0.0, maxf(water.surface_y, water.ground_y), 0.0
		) + _level(street.to_world(_course.x, _course.y)), State.JUMPING_IN)
	elif absf(ahead) > 12.0 and _course.x != _home():
		# Nobody is looking. Back to the usual spot.
		_go_home()


func _swim(delta: float) -> void:
	# One stroke: draw the legs up, kick, glide.
	var stroke: float = fmod(_clock, tuning.frog_kick_time) / tuning.frog_kick_time
	var fold: float = 0.0
	if stroke < DRAW_UP:
		fold = smoothstep(0.0, DRAW_UP, stroke)
		_kicked = false
	elif stroke < DRAW_UP + KICK:
		fold = 1.0 - smoothstep(DRAW_UP, DRAW_UP + KICK, stroke)
		if not _kicked:
			# The kick: the frog shoots ahead and the water is shoved back.
			_kicked = true
			_glide = tuning.frog_kick_speed
			var behind: Vector2 = Vector2(_course.x - 0.05, _course.y)
			flow.disturb(behind, Vector2(0.07, 0.06), 0.0, Vector2(-tuning.frog_kick_speed, 0.0), 30.0)
			flow.splash(street.to_world(behind.x, behind.y), 0.035, 0.002)
	_pose(fold, 0.0)
	_glide *= exp(-delta / 0.35)
	var water: FlowSample = flow.sample_course(_course.x, _course.y)
	var drift: float = water.velocity.dot(street.tangent_at(_course.x)) + _glide
	_course.x = minf(_course.x + drift * delta, street.drain_start() - 0.5)
	var at: Vector3 = street.to_world(_course.x, _course.y)
	at.y = maxf(water.surface_y, water.ground_y) - 0.012 + 0.003 * sin(_clock * 9.0)
	global_position = at
	_face(street.tangent_at(_course.x))
	# Flat in the water, nose just up.
	_body.rotation.x = -0.24
	if _clock >= tuning.frog_swim_time:
		_course = Vector2(_course.x + 0.4, -0.07)
		_start_hop(street.to_world(_course.x, _course.y, tuning.curb_height), State.JUMPING_OUT)


## Sets the back legs somewhere between folded up (1) and stretched out
## behind (0). On the ground the shins slope down to feet flat on it.
func _pose(fold: float, in_air: float) -> void:
	var angles: Vector3 = STRETCHED.lerp(FOLDED, fold)
	var slope: float = -0.26 * fold * (1.0 - in_air)
	for index: int in 2:
		var side: float = -1.0 if index == 0 else 1.0
		_hips[index].rotation = Vector3(0.0, -side * deg_to_rad(angles.x), 0.0)
		_knees[index].rotation = Vector3(slope, -side * deg_to_rad(angles.y - angles.x), 0.0)
		_ankles[index].rotation = Vector3(-slope, -side * deg_to_rad(angles.z - angles.y), 0.0)


func _start_hop(to: Vector3, state: State) -> void:
	_from = global_position
	_to = to
	_clock = 0.0
	_state = state
	_face(to - _from)


## Moves along the hop. Returns true once it has landed.
func _hop() -> bool:
	var along: float = clampf(_clock / tuning.frog_hop_time, 0.0, 1.0)
	var at: Vector3 = _from.lerp(_to, along)
	at.y += tuning.frog_hop_height * 4.0 * along * (1.0 - along)
	global_position = at
	# The legs shove off, trail out straight in the air and come up to land.
	var in_air: float = sin(along * PI)
	_pose(1.0 - in_air, in_air)
	_body.rotation.x = 0.35 * cos(along * PI) * in_air
	return along >= 1.0


func _go_home() -> void:
	_course = Vector2(_home(), -0.07)
	_state = State.SITTING
	global_position = street.to_world(_course.x, _course.y, tuning.curb_height)
	_face(street.road_dir_at(_course.x))
	_body.rotation.x = 0.0
	_pose(1.0, 0.0)


func _home() -> float:
	if index < tuning.frog_distances.size():
		return tuning.frog_distances[index]
	return 5.0


func _face(direction: Vector3) -> void:
	var level: Vector3 = _level(direction)
	if level.length() > 0.001:
		global_basis = Basis.looking_at(level.normalized(), Vector3.UP)


func _level(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)


func _build() -> void:
	# Modelled in Blender, sitting, facing -Z, with the back legs as three
	# loose pieces each, lying along -Z from the joint they turn on.
	_body = Node3D.new()
	add_child(_body)
	_body.add_child(Props.instance(&"frog"))
	for side: float in [-1.0, 1.0]:
		var hip: Node3D = Node3D.new()
		hip.position = Vector3(side * 0.017, 0.0115, 0.021)
		_body.add_child(hip)
		hip.add_child(Props.instance(&"frog_thigh"))
		var knee: Node3D = Node3D.new()
		knee.position = Vector3(0.0, 0.0, -THIGH_LENGTH)
		hip.add_child(knee)
		knee.add_child(Props.instance(&"frog_shin"))
		var ankle: Node3D = Node3D.new()
		ankle.position = Vector3(0.0, 0.0, -SHIN_LENGTH)
		knee.add_child(ankle)
		ankle.add_child(Props.instance(&"frog_foot"))
		_hips.append(hip)
		_knees.append(knee)
		_ankles.append(ankle)
