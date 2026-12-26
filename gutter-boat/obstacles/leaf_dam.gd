class_name LeafDam
extends FlowObstacle
## A heap of wet leaves across the gutter: a real dam. The water backs up
## behind it until it finds a way over the ragged top or round the end, and
## nothing floats past. When the kid pulls it apart the pool goes all at
## once and a surge runs down the gutter.

## The dam has been poked and is washing away.
signal cleared

const LEAF_COLORS: Array[Color] = [
	Color(0.62, 0.27, 0.06), Color(0.5, 0.13, 0.06), Color(0.72, 0.5, 0.1),
	Color(0.33, 0.2, 0.08), Color(0.56, 0.36, 0.08), Color(0.3, 0.3, 0.08),
]
const LEAF_COUNT: int = 260

## 1 while the dam holds, falling to 0 as it washes away.
var _hold: float = 1.0
var _is_cleared: bool = false
var _since_bake: float = 0.0
var _leaves: Array[MeshInstance3D] = []
var _leaf_drift: Array[Vector3] = []
var _leaf_homes: Array[Transform3D] = []
## The leaves lying on top of the heap, where the wind can get at them, and how far the air's shaking of each has run.
var _loose: PackedInt32Array = PackedInt32Array()
var _beats: PackedFloat32Array = PackedFloat32Array()
var _wind: Wind = null
var _stirred: bool = false

@onready var _body: StaticBody3D = $Body
@onready var _collision: CollisionShape3D = $Body/Collision


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var along: Vector3 = street.tangent_at(distance())
	var across: Vector3 = street.road_dir_at(distance())
	var middle: Vector3 = street.to_world(distance(), tuning.leaf_dam_width * 0.5)
	global_transform = Transform3D(Basis(across, Vector3.UP, -along), middle)

	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(tuning.leaf_dam_width, tuning.leaf_dam_height, tuning.leaf_dam_thickness)
	_collision.shape = shape
	_collision.position = Vector3(0.0, tuning.leaf_dam_height * 0.5, 0.0)
	_build_leaves()


func _process(delta: float) -> void:
	if not _is_cleared:
		_stir(delta)
		return
	# Washing away: the hold drains, the leaves ride off downstream and shrink.
	_hold = maxf(_hold - delta / tuning.leaf_dam_clear_time, 0.0)
	for index: int in _leaves.size():
		var leaf: MeshInstance3D = _leaves[index]
		leaf.position += _leaf_drift[index] * delta
		leaf.scale = leaf.scale.lerp(Vector3.ZERO, 1.0 - exp(-2.5 * delta))
	_since_bake += delta
	if _since_bake >= 0.1 or _hold <= 0.0:
		_since_bake = 0.0
		flow_changed.emit(self)
	if _hold <= 0.0:
		for leaf: MeshInstance3D in _leaves:
			leaf.visible = false
		set_process(false)


## The wind and the kid's breath shake the leaves on top of the heap.
## They are sodden, so they only lift at an edge and shiver. Each feels
## the air where it lies, so a breath stirs just the ones it falls on.
func _stir(delta: float) -> void:
	if _wind == null:
		_wind = get_tree().get_first_node_in_group(Wind.GROUP) as Wind
		if _wind == null:
			return
	var middle: Vector3 = global_position + Vector3.UP * tuning.leaf_dam_height
	var over: Vector3 = _wind.at(middle, distance(), tuning.leaf_dam_width * 0.5, tuning.leaf_dam_height)
	var breath: bool = _wind.flow.breath_blowing()
	if over.length() < 0.15 and not breath:
		if _stirred:
			_stirred = false
			for index: int in _loose:
				_leaves[index].transform = _leaf_homes[index]
		return
	_stirred = true
	var limp: float = lerpf(1.0, tuning.leaf_curl_soaked, 0.6)
	for slot: int in _loose.size():
		var index: int = _loose[slot]
		var home: Transform3D = _leaf_homes[index]
		var air: Vector3 = over
		if breath:
			air += _wind.flow.breath_at(global_transform * home.origin)
		var speed: float = air.length()
		_beats[slot] += TAU * tuning.flutter_beat * speed / 0.085 * delta
		var pressure: float = 0.5 * tuning.air_density * speed * speed
		var lift: float = minf(pressure * tuning.leaf_edge_give * limp, tuning.leaf_edge_most) * (0.55 + 0.45 * sin(_beats[slot] + float(index)))
		if lift < 0.002 or speed < 0.01:
			_leaves[index].transform = home
			continue
		# It hinges on its downwind edge.
		var from: Vector3 = global_basis.inverse() * (air / speed)
		var hinge: Vector3 = from.cross(Vector3.UP).normalized()
		_leaves[index].transform = Transform3D(Basis(hinge, lift) * home.basis, home.origin + Vector3.UP * sin(lift) * 0.03)


## Called by the kid when the dam is clicked.
func poke(_at: Vector3) -> void:
	clear()


## Breaks the dam. The water behind it is let go over the next moment.
func clear() -> void:
	if _is_cleared:
		return
	_is_cleared = true
	_collision.set_deferred(&"disabled", true)
	_body.collision_layer = 0
	set_process(true)
	for index: int in _loose:
		_leaves[index].transform = _leaf_homes[index]
	cleared.emit()


## Heaps the leaves back up, ready for the next boat.
func restore() -> void:
	if not _is_cleared:
		return
	_is_cleared = false
	_hold = 1.0
	set_process(true)
	_collision.set_deferred(&"disabled", false)
	_body.collision_layer = 1 | Kid.TOUCHABLE_LAYER
	for index: int in _leaves.size():
		_leaves[index].transform = _leaf_homes[index]
		_leaves[index].visible = true
	flow_changed.emit(self)


func is_cleared() -> bool:
	return _is_cleared


func distance() -> float:
	return tuning.leaf_dam_distance


func reach_upstream() -> float:
	return tuning.leaf_dam_thickness


func reach_downstream() -> float:
	return tuning.leaf_dam_thickness


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	if _hold <= 0.0 or offset < 0.0:
		return
	var heap: float = bump(along, 0.0, tuning.leaf_dam_thickness * 0.5 + FlowField.CELL_ALONG)
	# The far end is ragged and so is the top, so it leaks before it overflows.
	var across: float = 1.0 - ramp(offset, tuning.leaf_dam_width - 0.2, tuning.leaf_dam_width + 0.1)
	var top: float = 0.7 + 0.3 * grit(0.0, offset)
	cell.rise += tuning.leaf_dam_height * _hold * heap * across * top
	cell.roughness = lerpf(cell.roughness, tuning.leaf_dam_manning, heap * across)


func _build_leaves() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 21
	var half_width: float = tuning.leaf_dam_width * 0.5
	# Real leaves: sodden, a hand's width or less, every one a bit different.
	var shape: ArrayMesh = PartLook.leaf_mesh(0.028, 0.085, 0.009)
	var looks: Array[ShaderMaterial] = []
	for color: Color in LEAF_COLORS:
		looks.append(PartLook.leaf_look(color, 0.45))
	for index: int in LEAF_COUNT:
		var leaf: MeshInstance3D = MeshInstance3D.new()
		leaf.mesh = shape
		leaf.material_override = looks[index % looks.size()]
		leaf.scale = Vector3.ONE * random.randf_range(0.75, 1.5)
		var across: float = lerpf(-half_width, half_width, (float(index) + 0.5) / float(LEAF_COUNT))
		across += random.randf_range(-0.05, 0.05)
		# Heaped highest against the curb and thinning out toward the road.
		var heap: float = tuning.leaf_dam_height * lerpf(1.0, 0.45, (across + half_width) / tuning.leaf_dam_width)
		leaf.position = Vector3(
			across,
			random.randf_range(0.005, heap * 1.15),
			random.randf_range(-0.5, 0.5) * tuning.leaf_dam_thickness,
		)
		leaf.rotation = Vector3(
			-PI * 0.5 + random.randf_range(-0.7, 0.7), random.randf_range(0.0, TAU), random.randf_range(-0.5, 0.5)
		)
		add_child(leaf)
		_leaves.append(leaf)
		_leaf_homes.append(leaf.transform)
		# Local -Z is downstream.
		_leaf_drift.append(Vector3(
			random.randf_range(-0.15, 0.15), random.randf_range(-0.04, 0.02), -random.randf_range(0.8, 1.8)
		))
	# The ones lying highest on the heap for where they are across it are the loose ones.
	var order: Array[int] = []
	for index: int in LEAF_COUNT:
		order.append(index)
	order.sort_custom(func(a: int, b: int) -> bool:
		return _exposed(_leaf_homes[a].origin) > _exposed(_leaf_homes[b].origin)
	)
	for slot: int in mini(tuning.leaf_dam_loose, LEAF_COUNT):
		_loose.append(order[slot])
		_beats.append(random.randf() * TAU)


## How near the top of the heap a leaf lies: 1 on top, 0 on the ground.
func _exposed(at: Vector3) -> float:
	var heap: float = tuning.leaf_dam_height * lerpf(1.0, 0.45, (at.x + tuning.leaf_dam_width * 0.5) / tuning.leaf_dam_width)
	return at.y / maxf(heap, 0.001)
