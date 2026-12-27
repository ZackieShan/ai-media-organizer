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

## The same for the generated frog, whose skin is hung on bones (see
## art/tripo/fit_frog.py): which way the thigh, the shin and the foot of its
## right leg point, sitting, and stretched out. Out to its side, up, and -Z ahead.
const SITTING: Array[Vector3] = [Vector3(0.72, -0.1, -0.66), Vector3(-0.1, -0.36, 1.0), Vector3(0.5, 0.0, -0.9)]
const TRAILING: Array[Vector3] = [Vector3(0.3, -0.05, 1.0), Vector3(0.06, -0.08, 1.0), Vector3(0.16, -0.1, 1.0)]
const BONES: Array[String] = ["thigh", "shin", "foot", "toe"]
## Straight up out of the back of each foot as it was made, so that it can be
## laid flat: the left one and the right one.
const SOLES: Array[Vector3] = [Vector3(-0.442, 0.891, -0.104), Vector3(0.493, 0.87, 0.012)]
## How steeply it sits up on its front legs, nose in the air.
const SITS_UP: float = 0.7
## Which way its right arm lies while it swims: swept back along its side.
const ARM_BACK: Vector3 = Vector3(0.42, -0.2, 1.0)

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
var _bones: Skeleton3D = null
## The generated frog, tipped up when it sits, inside the body.
var _skin: Node3D = null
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
	_body.rotation.x = 0.06 if _bones != null else -0.24
	if _clock >= tuning.frog_swim_time:
		_course = Vector2(_course.x + 0.4, -0.07)
		_start_hop(street.to_world(_course.x, _course.y, _bank()), State.JUMPING_OUT)


## Sets the back legs somewhere between folded up (1) and stretched out
## behind (0). On the ground the shins slope down to feet flat on it.
func _pose(fold: float, in_air: float) -> void:
	if _bones != null:
		_pose_bones(fold, in_air)
		return
	var angles: Vector3 = STRETCHED.lerp(FOLDED, fold)
	var slope: float = -0.26 * fold * (1.0 - in_air)
	for index: int in 2:
		var side: float = -1.0 if index == 0 else 1.0
		_hips[index].rotation = Vector3(0.0, -side * deg_to_rad(angles.x), 0.0)
		_knees[index].rotation = Vector3(slope, -side * deg_to_rad(angles.y - angles.x), 0.0)
		_ankles[index].rotation = Vector3(-slope, -side * deg_to_rad(angles.z - angles.y), 0.0)


## Points every bone of the generated frog's back legs, and tips its body:
## up on its front legs to sit, and flat along the water to swim.
func _pose_bones(fold: float, in_air: float) -> void:
	var swimming: bool = _state == State.SWIMMING
	_skin.rotation.x = 0.0 if swimming else SITS_UP * (1.0 - in_air * 0.8)
	# In the water it floats with little more than its back and its eyes out.
	_skin.position.y = -0.013 if swimming else 0.0055
	# The legs are posed level with the ground, whatever the body does.
	var level: Basis = _skin.basis.inverse()
	var body: Basis = _bones.get_bone_global_rest(_bones.find_bone("body")).basis
	for side: float in [-1.0, 1.0]:
		var end: String = "_R" if side > 0.0 else "_L"
		var above: Basis = body
		for joint: int in 3:
			# Swinging through straight out to the side, not through the body.
			var out: Vector3 = Vector3(1.0, 0.0, 0.0) * sin(fold * PI) * (0.9 if joint == 0 else 0.35)
			var way: Vector3 = TRAILING[joint].normalized().lerp(SITTING[joint].normalized(), fold) + out
			if swimming:
				way.y = -0.06
			# Its right shin was made a little longer, so it lies a little flatter.
			if joint == 1 and side > 0.0:
				way.y += 0.15 * fold
			way.x *= side
			above = _point(BONES[joint] + end, BONES[joint + 1] + end, level * way, level * Vector3.UP, above,
				SOLES[int(side > 0.0)] if joint == 2 else Vector3.UP)
		# On land its arms prop it up as they were made. Swimming, they lie back along its sides.
		var arm: int = _bones.find_bone("arm" + end)
		if swimming:
			_point("arm" + end, "hand" + end, Vector3(ARM_BACK.x * side, ARM_BACK.y, ARM_BACK.z), Vector3(side, 0.3, 0.0), body)
		else:
			_bones.set_bone_pose_rotation(arm, _bones.get_bone_rest(arm).basis.get_rotation_quaternion())


## Points the bone called [param bone_name] along [param way] with its top
## ([param top], as it was made) toward [param up], so that a foot lies on its sole. The next joint down
## is [param next]. Gives back how the bone now lies, for the one below it.
func _point(bone_name: String, next: String, way: Vector3, up: Vector3, above: Basis, top: Vector3 = Vector3.UP) -> Basis:
	var bone: int = _bones.find_bone(bone_name)
	var rest: Transform3D = _bones.get_bone_global_rest(bone)
	var along: Vector3 = _bones.get_bone_global_rest(_bones.find_bone(next)).origin - rest.origin
	var made: Basis = Basis.looking_at(along if top == Vector3.UP else along.slide(top.normalized()), top)
	var here: Basis = Basis.looking_at(way, up) * made.inverse() * rest.basis
	_bones.set_bone_pose_rotation(bone, (above.inverse() * here).get_rotation_quaternion())
	return here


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
	global_position = street.to_world(_course.x, _course.y, _bank())
	_face(street.road_dir_at(_course.x))
	_body.rotation.x = 0.0
	_pose(1.0, 0.0)


## How high what it sits on is: the curb, or a stream's bank.
func _bank() -> float:
	return street.ground_height(_course.x, _course.y) - street.position_at(_course.x).y if street.stones != null else tuning.curb_height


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
	if Props.has_generated(&"frog"):
		_skin = (load(Props.GENERATED + "frog.glb") as PackedScene).instantiate() as Node3D
		_body.add_child(_skin)
		_bones = _skin.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		# The importer leaves a model without animations held in the pose it came in.
		_bones.show_rest_only = false
		# Wet, but not varnished.
		var shown: MeshInstance3D = _skin.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var hide: StandardMaterial3D = shown.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		hide.metallic = 0.0
		hide.metallic_specular = 0.35
		hide.roughness_texture = null
		hide.roughness = 0.48
		hide.normal_scale = 0.6
		shown.material_override = hide
		return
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
