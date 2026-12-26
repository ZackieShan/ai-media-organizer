class_name BlownLeaves
extends Node3D
## The dead leaves lying about on the road and the sidewalk, and what the
## wind does with them. They are the street's weather vane: they shiver
## when the air stirs, skitter along the ground in a gust and stop when
## it drops, pile up where a curb stops them, and get stuck down flat
## once the rain has wetted them. One blown into the gutter rides off on
## the water. One that comes down on the boat sits there until the next
## gust takes it.
##
## Each leaf is one small thing with a place, a speed and a wetness,
## moved by the same wind the boats feel at the height the leaf is at
## (Wind.at) and by the kid's breath. It is not a physics body: there are
## too many of them for that, and a leaf weighs too little to push
## anything.
##
## A lying leaf stays put until the wind's push on its curled edge beats
## its grip on the ground. A dry leaf on dry ground grips little. A wet
## one is stuck down. Once it is moving it is carried at the speed the
## air drags it to, falls under its own weight, and each time it touches
## down it either hops and skitters on, if the wind there can still shift
## it, or stops.

enum State { LYING, FLYING, AFLOAT, ABOARD }

const COLORS: Array[Color] = [
	Color(0.62, 0.36, 0.08), Color(0.55, 0.18, 0.07), Color(0.7, 0.55, 0.1), Color(0.4, 0.26, 0.1), Color(0.35, 0.42, 0.12),
]
## A lying leaf asks the wind what it is doing once in this many frames.
const STRIDE: int = 8
## The least lift of a lying leaf's edge worth drawing, in radians: about half a degree.
const SEEN: float = 0.01
## How much of the wind's full push a tumbling leaf feels, turning over and over as it goes.
const TUMBLING: float = 0.6
## How much of it a leaf lying flat feels, on its curled edge.
const LYING_FLAT: float = 0.35
## How much of that is left when it is wet through and lies limp.
const WET_FLAT: float = 0.7
## How near the middle of the boat a falling leaf has to be to come down on it.
const DECK: Vector3 = Vector3(0.05, 0.07, 0.08)

var tuning: Tuning
var flow: FlowField
var street: Street
var storm: Storm
var wind: Wind

## For the checks: how many leaves are moving now, how many times one has
## been lifted off the ground, landed on the water or landed on the boat,
## and the farthest any one has gone in one go.
var moving: int = 0
var lift_offs: int = 0
var splash_downs: int = 0
var boardings: int = 0
var farthest: float = 0.0
## The most any lying leaf's edge is lifted right now, in radians.
var tremble: float = 0.0

var _count: int = 0
var _state: PackedByteArray = PackedByteArray()
## Distance along the gutter and offset from the curb.
var _course: PackedVector2Array = PackedVector2Array()
## World height.
var _y: PackedFloat32Array = PackedFloat32Array()
## Speed in the world.
var _speed: PackedVector3Array = PackedVector3Array()
var _wet: PackedFloat32Array = PackedFloat32Array()
var _size: PackedFloat32Array = PackedFloat32Array()
var _yaw: PackedFloat32Array = PackedFloat32Array()
var _tumble: PackedFloat32Array = PackedFloat32Array()
var _beat: PackedFloat32Array = PackedFloat32Array()
## The wind's pressure on each lying leaf, as last asked, and which way it blew.
var _pressure: PackedFloat32Array = PackedFloat32Array()
var _from: PackedVector3Array = PackedVector3Array()
## How far each has gone since it last lay still.
var _gone: PackedFloat32Array = PackedFloat32Array()
## Where on the boat each leaf that is aboard is lying.
var _berth: PackedVector3Array = PackedVector3Array()
## 1 for a lying leaf that was drawn with its edge lifted, and so has to be laid flat again when the air drops.
var _stirring: PackedByteArray = PackedByteArray()
var _shown: MultiMesh = null
var _frame: int = 0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _far_curb: float = 0.0


func _ready() -> void:
	_random.seed = 4242
	top_level = true
	global_transform = Transform3D.IDENTITY
	_count = tuning.road_leaves
	_far_curb = street.profile_height(tuning.road_width) + tuning.curb_height
	_y.resize(_count)
	_wet.resize(_count)
	_size.resize(_count)
	_yaw.resize(_count)
	_tumble.resize(_count)
	_beat.resize(_count)
	_pressure.resize(_count)
	_gone.resize(_count)
	_state.resize(_count)
	_stirring.resize(_count)
	_course.resize(_count)
	_speed.resize(_count)
	_from.resize(_count)
	_berth.resize(_count)
	_shown = MultiMesh.new()
	_shown.transform_format = MultiMesh.TRANSFORM_3D
	_shown.use_colors = true
	_shown.mesh = _leaf_mesh()
	_shown.instance_count = _count
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = _shown
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	instance.custom_aabb = AABB(Vector3(-500.0, -100.0, -500.0), Vector3(1000.0, 200.0, 1000.0))
	add_child(instance)
	var middle: float = street.length * 0.5
	for index: int in _count:
		# Dead leaves on wet ground are dull things.
		_shown.set_instance_color(index, (COLORS[index % COLORS.size()] * _random.randf_range(0.45, 0.7)).srgb_to_linear())
		_size[index] = _random.randf_range(0.7, 1.3)
		_lay(index, middle + _random.randf_range(-1.0, 1.0) * tuning.road_leaf_range)
		_show(index)


func _process(delta: float) -> void:
	if _count == 0:
		return
	delta = minf(delta, 0.05)
	_frame += 1
	var middle: float = street.to_course(wind.focus()).x
	var breath: bool = flow.breath_blowing()
	var boat: Node3D = get_tree().get_first_node_in_group(&"player_boat") as Node3D
	var raining: float = storm.intensity if not storm.is_over() else 0.0
	moving = 0
	tremble = 0.0
	for index: int in _count:
		match _state[index] as State:
			State.LYING:
				# Rain wets it and a dry spell dries it. Not every leaf lies out in
				# the open: one under a tree or against a wall never gets as wet.
				var wants: float = raining * _open(index)
				var pace: float = tuning.road_leaf_wetting if wants > _wet[index] else tuning.road_leaf_drying
				_wet[index] = move_toward(_wet[index], wants, pace * delta)
				if index % STRIDE == _frame % STRIDE or breath:
					if absf(_course[index].x - middle) > tuning.road_leaf_range:
						# Left behind: another one is lying further on.
						_lay(index, middle + signf(middle - _course[index].x) * tuning.road_leaf_range * _random.randf_range(0.7, 1.0))
					_feel(index)
				# Only a leaf whose edge is lifting enough to see has to be drawn again.
				if _pressure[index] * tuning.leaf_edge_give * _limp(index) > SEEN:
					_beat[index] += TAU * tuning.flutter_beat * sqrt(2.0 * _pressure[index] / tuning.air_density) / _long(index) * delta
					_stirring[index] = 1
					_show(index)
				elif _stirring[index] == 1:
					_stirring[index] = 0
					_show(index)
			State.FLYING:
				moving += 1
				_fly(index, delta, boat)
				_show(index)
			State.AFLOAT:
				_float(index, delta, middle)
				_show(index)
			State.ABOARD:
				_ride(index, boat)
				_show(index)


## How many leaves are lying, flying, afloat and aboard, in that order.
func tally() -> PackedInt32Array:
	var counts: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
	for index: int in _count:
		counts[_state[index]] += 1
	return counts


## Where one of the leaves is, in the world, for the checks.
func place(index: int) -> Vector3:
	return _world(index)


## What state one of the leaves is in.
func state(index: int) -> State:
	return _state[index] as State


## Sets a leaf down dry at a spot, for the checks.
func set_down(index: int, distance: float, offset: float, wet: float = 0.0) -> void:
	_course[index] = Vector2(distance, offset)
	_y[index] = _floor(distance, offset) + tuning.road_leaf_lie
	_speed[index] = Vector3.ZERO
	_wet[index] = wet
	_state[index] = State.LYING
	_pressure[index] = 0.0
	_gone[index] = 0.0
	_show(index)


## Lets a leaf go in the air at a spot in the world, for the checks and for anything that sheds leaves.
func toss(index: int, from: Vector3, speed: Vector3 = Vector3.ZERO, wet: float = 0.0) -> void:
	_course[index] = street.to_course(from)
	_y[index] = from.y
	_speed[index] = speed
	_wet[index] = wet
	_state[index] = State.FLYING
	_gone[index] = 0.0
	_show(index)


## Lays a leaf down somewhere across the street at about this distance.
func _lay(index: int, distance: float) -> void:
	distance = clampf(distance, 0.5, street.length - 0.5)
	# Most lie where the wind leaves them: along the foot of each curb and on the sidewalk.
	var offset: float = 0.0
	var roll: float = _random.randf()
	if roll < 0.3:
		offset = -_random.randf_range(0.03, tuning.sidewalk_width)
	elif roll < 0.5:
		offset = tuning.road_width - absf(_random.randfn(0.0, 0.25)) - 0.02
	else:
		offset = _random.randf_range(0.0, tuning.road_width)
	_course[index] = Vector2(distance, offset)
	_yaw[index] = _random.randf() * TAU
	_tumble[index] = 0.0
	_speed[index] = Vector3.ZERO
	_pressure[index] = 0.0
	_gone[index] = 0.0
	_wet[index] = (storm.intensity if not storm.is_over() else 0.0) * _open(index) * _random.randf_range(0.5, 1.0)
	var water: FlowSample = _water(distance, offset)
	if water != null and water.depth > 0.004:
		_state[index] = State.AFLOAT
		_y[index] = water.surface_y
		_wet[index] = 1.0
	else:
		_state[index] = State.LYING
		_y[index] = _floor(distance, offset) + tuning.road_leaf_lie


## A lying leaf asks the wind whether it is time to go.
func _feel(index: int) -> void:
	var at: Vector3 = _world(index)
	var air: Vector3 = wind.at(at, _course[index].x, _course[index].y, tuning.road_leaf_stand) + flow.breath_at(at)
	var speed: float = air.length()
	_pressure[index] = 0.5 * tuning.air_density * speed * speed
	_from[index] = air / speed if speed > 0.001 else Vector3.ZERO
	var weight: float = _weight(index) * _gravity
	var grip: float = lerpf(tuning.road_leaf_grip_dry, tuning.road_leaf_grip_wet, _wet[index])
	var free: Vector3 = _unpinned(_course[index], air)
	var push: float = 0.5 * tuning.air_density * free.length_squared() * _area(index) * LYING_FLAT * lerpf(1.0, WET_FLAT, _wet[index])
	if push > grip * weight:
		# It goes: up on its edge, and off with the wind.
		_state[index] = State.FLYING
		_speed[index] = free * 0.3 + Vector3.UP * free.length() * tuning.road_leaf_hop * _random.randf_range(0.5, 1.5)
		_gone[index] = 0.0
		lift_offs += 1


## The part of the air that can shift a leaf lying at a spot. A leaf the
## wind has pressed against the foot of a curb is pinned there, and only
## wind along the curb can move it: that is how they pile up.
func _unpinned(course: Vector2, air: Vector3) -> Vector3:
	var out: Vector3 = street.road_dir_at(course.x)
	var across: float = air.dot(out)
	var at_far: bool = course.y > tuning.road_width - 0.03 and course.y <= tuning.road_width and across > 0.0
	var at_near: bool = course.y >= 0.0 and course.y < 0.03 and across < 0.0
	return air - out * across if at_far or at_near else air


func _fly(index: int, delta: float, boat: Node3D) -> void:
	var course: Vector2 = _course[index]
	var at: Vector3 = _world(index)
	var ground: float = _floor(course.x, course.y)
	var air: Vector3 = wind.at(at, course.x, course.y, maxf(_y[index] - ground, tuning.road_leaf_stand)) + flow.breath_at(at)
	var slip: Vector3 = air - _speed[index]
	var slipping: float = slip.length()
	var rate: float = 0.5 * tuning.air_density * slipping * _area(index) * tuning.plate_push_most * TUMBLING / _weight(index)
	_beat[index] += TAU * tuning.flutter_beat * slipping / _long(index) * delta
	var speed: Vector3 = _speed[index] + slip * rate * delta / (1.0 + rate * delta) + Vector3.DOWN * _gravity * delta
	# It see-saws as it goes: the air's push swells and slackens with each beat.
	speed.y += rate * slipping * tuning.flutter_depth * 0.5 * sin(_beat[index]) * delta
	var along: Vector3 = street.tangent_at(course.x)
	var out: Vector3 = street.road_dir_at(course.x)
	var next: Vector2 = course + Vector2(speed.dot(along), speed.dot(out)) * delta
	var y: float = _y[index] + speed.y * delta
	# A curb stops what comes at it below its top.
	for curb: Array in [[0.0, tuning.curb_height + street.position_at(course.x).y, -1.0], [tuning.road_width, _far_curb + street.position_at(course.x).y, 1.0]]:
		var face: float = curb[0]
		var side: float = curb[2]
		if (course.y - face) * side < 0.0 and (next.y - face) * side >= 0.0 and y < (curb[1] as float):
			next.y = face - side * 0.004
			speed -= out * speed.dot(out)
			speed *= 0.6
	# The lawns and the house fronts are the edge of its world.
	next.y = clampf(next.y, -tuning.sidewalk_width - 0.8, tuning.road_width + tuning.sidewalk_width + 0.8)
	next.x = clampf(next.x, 0.2, street.length - 0.2)
	var step: float = (next - course).length()
	_gone[index] += step
	_tumble[index] += step / (_long(index) * 0.5)
	_course[index] = next
	_y[index] = y
	_speed[index] = speed
	if boat != null and speed.y < 0.0 and _board(index, boat):
		return
	var water: FlowSample = _water(next.x, next.y)
	var floor_y: float = _floor(next.x, next.y)
	if water != null and water.depth > 0.004:
		floor_y = water.surface_y
	if y > floor_y + tuning.road_leaf_lie:
		return
	_y[index] = floor_y + tuning.road_leaf_lie
	farthest = maxf(farthest, _gone[index])
	if water != null and water.depth > 0.004:
		# Down on the water: the water has it now.
		_state[index] = State.AFLOAT
		splash_downs += 1
		flow.splash(_world(index), 0.01, 0.0004)
		return
	# Down on the ground. If the wind there can still shift it, it skitters on.
	var low: Vector3 = _unpinned(next, wind.at(at, next.x, next.y, tuning.road_leaf_stand) + flow.breath_at(at))
	var pressing: float = 0.5 * tuning.air_density * low.length_squared()
	var grip: float = lerpf(tuning.road_leaf_grip_dry, tuning.road_leaf_grip_wet, _wet[index])
	if pressing * _area(index) * TUMBLING > grip * _weight(index) * _gravity:
		speed.y = 0.0
		speed *= exp(-tuning.road_leaf_scuff * delta)
		if _random.randf() < delta * 9.0:
			speed.y = speed.length() * tuning.road_leaf_hop * _random.randf_range(0.3, 1.4)
		_speed[index] = speed
		return
	_state[index] = State.LYING
	_speed[index] = Vector3.ZERO
	_pressure[index] = pressing
	_yaw[index] += _tumble[index]
	_tumble[index] = 0.0


func _float(index: int, delta: float, middle: float) -> void:
	var course: Vector2 = _course[index]
	var water: FlowSample = _water(course.x, course.y)
	if water == null or water.depth < 0.002:
		# Left high and dry, and sodden.
		_state[index] = State.LYING
		_speed[index] = Vector3.ZERO
		_y[index] = _floor(course.x, course.y) + tuning.road_leaf_lie
		return
	_wet[index] = minf(_wet[index] + 0.5 * delta, 1.0)
	_speed[index] = _speed[index].lerp(water.velocity, 1.0 - exp(-4.0 * delta))
	var along: Vector3 = street.tangent_at(course.x)
	var out: Vector3 = street.road_dir_at(course.x)
	course += Vector2(_speed[index].dot(along), _speed[index].dot(out)) * delta
	# It turns with the eddies it is carried through.
	_yaw[index] += water.churn * 6.0 * sin(float(index) * 1.7 + course.x * 9.0) * delta
	_y[index] = water.surface_y + 0.002
	if course.x > street.drain_start() - 0.3 or absf(course.x - middle) > tuning.road_leaf_range * 1.5:
		# Gone down the drain, or out of sight: another is lying up the street.
		_lay(index, middle + _random.randf_range(-1.0, 1.0) * tuning.road_leaf_range)
		return
	_course[index] = course
	# A breath, or a gust strong enough to break the water's hold, lifts it off again.
	if (index + _frame) % 3 == 0:
		var at: Vector3 = _world(index)
		var air: Vector3 = wind.at(at, course.x, course.y, tuning.road_leaf_lie * 2.0) + flow.breath_at(at)
		var pressing: float = 0.5 * tuning.air_density * air.length_squared()
		var held: float = _weight(index) * _gravity + tuning.water_skin_hold * _long(index) * 3.0
		if pressing * _area(index) * tuning.plate_push_most * tuning.leaf_curl_soaked * 4.0 > held:
			_state[index] = State.FLYING
			_speed[index] = air * 0.3 + Vector3.UP * air.length() * tuning.road_leaf_hop
			_gone[index] = 0.0
			lift_offs += 1


## True if the falling leaf has come down on the boat.
func _board(index: int, boat: Node3D) -> bool:
	var here: Vector3 = boat.global_transform.affine_inverse() * _world(index)
	if absf(here.x) > DECK.x or absf(here.z) > DECK.z or here.y < 0.0 or here.y > DECK.y:
		return false
	_state[index] = State.ABOARD
	_berth[index] = Vector3(here.x, minf(here.y, 0.03), here.z)
	_wet[index] = maxf(_wet[index], 0.5)
	boardings += 1
	farthest = maxf(farthest, _gone[index])
	return true


func _ride(index: int, boat: Node3D) -> void:
	var gone: bool = boat == null or not is_instance_valid(boat) or boat.global_basis.y.y < 0.5
	var at: Vector3 = _world(index) if gone else boat.global_transform * _berth[index]
	if not gone:
		var course: Vector2 = street.to_course(at)
		_course[index] = course
		_y[index] = at.y
		if (index + _frame) % STRIDE != 0:
			return
		# The next real gust takes it off again.
		var air: Vector3 = wind.at(at, course.x, course.y, 0.05) + flow.breath_at(at)
		var pressing: float = 0.5 * tuning.air_density * air.length_squared()
		gone = pressing * _area(index) * TUMBLING > tuning.road_leaf_grip_wet * _weight(index) * _gravity
		if gone:
			_speed[index] = air * 0.4 + Vector3.UP * 0.3
	if gone:
		_state[index] = State.FLYING
		_gone[index] = 0.0


func _show(index: int) -> void:
	var size: float = _size[index]
	var at: Vector3 = _world(index)
	var turned: Basis = Basis(Vector3.UP, _yaw[index])
	match _state[index] as State:
		State.FLYING:
			# Turning over and over about the line across the way it is going.
			var going: Vector3 = Vector3(_speed[index].x, 0.0, _speed[index].z)
			var across: Vector3 = going.normalized().cross(Vector3.UP) if going.length() > 0.01 else Vector3.RIGHT
			turned = Basis(across, -_tumble[index]) * turned
		State.LYING:
			# The edge the wind meets first lifts and shakes.
			var lift: float = minf(_pressure[index] * tuning.leaf_edge_give * _limp(index), tuning.leaf_edge_most)
			lift *= 0.55 + 0.45 * sin(_beat[index])
			if lift > SEEN * 0.1 and _from[index] != Vector3.ZERO:
				tremble = maxf(tremble, lift)
				var hinge: Vector3 = _from[index].cross(Vector3.UP).normalized()
				turned = Basis(hinge, lift) * turned
				at.y += sin(lift) * _long(index) * 0.5
		State.ABOARD:
			var boat: Node3D = get_tree().get_first_node_in_group(&"player_boat") as Node3D
			if boat != null:
				turned = boat.global_basis.orthonormalized() * turned
	_shown.set_instance_transform(index, Transform3D(turned.scaled_local(Vector3.ONE * size), at))


func _world(index: int) -> Vector3:
	var course: Vector2 = _course[index]
	var at: Vector3 = street.position_at(course.x) + street.road_dir_at(course.x) * course.y
	at.y = _y[index]
	return at


## World height of the ground at a spot, the far sidewalk included.
func _floor(distance: float, offset: float) -> float:
	if offset > tuning.road_width:
		return street.position_at(distance).y + _far_curb
	return street.ground_height(distance, offset)


## The water at a spot, or null where there is never any.
func _water(distance: float, offset: float) -> FlowSample:
	if offset < 0.0 or offset > tuning.water_reach:
		return null
	return flow.sample_course(distance, offset)


func _long(index: int) -> float:
	return tuning.wind_leaf_size * _size[index]


func _area(index: int) -> float:
	return tuning.road_leaf_area * _size[index] * _size[index]


func _weight(index: int) -> float:
	return tuning.road_leaf_weight * _size[index] * _size[index] * (1.0 + tuning.road_leaf_wet_gain * _wet[index])


## How far out in the open a leaf lies, from 0.2 (well sheltered) to 1.
## It is the most the rain can wet it.
func _open(index: int) -> float:
	return 0.2 + 0.8 * fposmod(float(index) * 0.6180339, 1.0)


## How much of its curl a leaf has left: a soaked leaf lies limp.
func _limp(index: int) -> float:
	return lerpf(1.0, tuning.leaf_curl_soaked, _wet[index])


## One leaf lying flat, stalk to the back, cupped side up.
func _leaf_mesh() -> ArrayMesh:
	var made: ArrayMesh = leaf_shape(tuning.wind_leaf_size)
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.roughness = 0.85
	made.surface_set_material(0, look)
	return made


## The shape of a small fallen leaf this long, lying flat, or standing on
## its stalk for the ones the wind carries. It has no material yet.
static func leaf_shape(long: float, standing: bool = false) -> ArrayMesh:
	var grown: ArrayMesh = PartLook.leaf_mesh(long * 0.36, long, long * 0.1)
	if standing:
		return grown
	var laid: SurfaceTool = SurfaceTool.new()
	laid.append_from(grown, 0, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
	return laid.commit()
