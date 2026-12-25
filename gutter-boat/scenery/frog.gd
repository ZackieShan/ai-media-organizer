class_name Frog
extends Node3D
## A frog sitting on the curb. When the boat comes close it jumps into the
## gutter just ahead of it with a plop that pushes the water about, rides
## the current for a moment, then hops back out onto the curb further down.

enum State { SITTING, JUMPING_IN, SWIMMING, JUMPING_OUT }

const GREEN: Color = Color(0.3, 0.72, 0.22)
const BELLY: Color = Color(0.95, 0.92, 0.55)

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
		State.SWIMMING:
			_swim(delta)
		State.JUMPING_OUT:
			if _hop():
				_state = State.SITTING
				_rest = tuning.frog_rest
				_face(street.road_dir_at(_course.x))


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
	var water: FlowSample = flow.sample_course(_course.x, _course.y)
	var drift: Vector3 = water.velocity * delta
	_course.x = minf(_course.x + drift.dot(street.tangent_at(_course.x)), street.drain_start() - 0.5)
	var at: Vector3 = street.to_world(_course.x, _course.y)
	at.y = maxf(water.surface_y, water.ground_y) - 0.008 + 0.004 * sin(_clock * 9.0)
	global_position = at
	_face(street.tangent_at(_course.x))
	if _clock >= tuning.frog_swim_time:
		_course = Vector2(_course.x + 0.4, -0.07)
		_start_hop(street.to_world(_course.x, _course.y, tuning.curb_height), State.JUMPING_OUT)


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
	return along >= 1.0


func _go_home() -> void:
	_course = Vector2(_home(), -0.07)
	_state = State.SITTING
	global_position = street.to_world(_course.x, _course.y, tuning.curb_height)
	_face(street.road_dir_at(_course.x))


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
	var lump: SphereMesh = SphereMesh.new()
	lump.radius = 1.0
	lump.height = 2.0
	lump.radial_segments = 6
	lump.rings = 3
	_add_part(Debris.shaped(lump, GREEN), Vector3(0.0, 0.02, 0.0), Vector3(0.028, 0.02, 0.036))
	_add_part(Debris.shaped(lump, BELLY), Vector3(0.0, 0.012, -0.012), Vector3(0.022, 0.012, 0.024))
	for side: float in [-1.0, 1.0]:
		_add_part(Debris.shaped(lump, BELLY), Vector3(side * 0.014, 0.038, -0.02), Vector3.ONE * 0.008)
		_add_part(Debris.shaped(lump, Color(0.05, 0.05, 0.05)), Vector3(side * 0.016, 0.04, -0.025), Vector3.ONE * 0.004)
		_add_part(Debris.shaped(lump, GREEN), Vector3(side * 0.03, 0.01, 0.02), Vector3(0.012, 0.009, 0.024))


func _add_part(mesh: ArrayMesh, at: Vector3, size: Vector3) -> void:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.transform = Transform3D(Basis.from_scale(size), at)
	add_child(part)
