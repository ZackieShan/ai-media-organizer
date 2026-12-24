class_name LeafDam
extends FlowObstacle
## A heap of wet leaves across the gutter. Water pools behind it and only
## trickles through, and nothing floats past, until the stick pokes it clear.

## The dam has been poked and is washing away.
signal cleared

const LEAF_COLORS: Array[Color] = [
	Color(0.85, 0.42, 0.12), Color(0.74, 0.22, 0.12), Color(0.92, 0.68, 0.18),
	Color(0.55, 0.33, 0.14), Color(0.8, 0.55, 0.15),
]
const LEAF_COUNT: int = 44

## 1 while the dam holds, falling to 0 as it washes away.
var _hold: float = 1.0
var _is_cleared: bool = false
var _since_bake: float = 0.0
var _leaves: Array[MeshInstance3D] = []
var _leaf_drift: Array[Vector3] = []
var _leaf_homes: Array[Transform3D] = []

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
	set_process(false)


func _process(delta: float) -> void:
	# Washing away: the hold drains, the leaves ride off downstream and shrink.
	_hold = maxf(_hold - delta / tuning.leaf_dam_clear_time, 0.0)
	for index: int in _leaves.size():
		var leaf: MeshInstance3D = _leaves[index]
		leaf.position += _leaf_drift[index] * delta
		leaf.scale = leaf.scale.lerp(Vector3.ZERO, 1.0 - exp(-2.5 * delta))
	_since_bake += delta
	if _since_bake >= 0.07 or _hold <= 0.0:
		_since_bake = 0.0
		flow_changed.emit(self)
	if _hold <= 0.0:
		for leaf: MeshInstance3D in _leaves:
			leaf.visible = false
		set_process(false)


## Called by the stick when the dam is poked.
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
	cleared.emit()


## Heaps the leaves back up, ready for the next boat.
func restore() -> void:
	if not _is_cleared:
		return
	_is_cleared = false
	_hold = 1.0
	set_process(false)
	_collision.set_deferred(&"disabled", false)
	_body.collision_layer = 1 | Stick.POKEABLE_LAYER
	for index: int in _leaves.size():
		_leaves[index].transform = _leaf_homes[index]
		_leaves[index].visible = true
	flow_changed.emit(self)


func is_cleared() -> bool:
	return _is_cleared


func distance() -> float:
	return tuning.leaf_dam_distance


func reach_upstream() -> float:
	return tuning.leaf_dam_pool_length


func reach_downstream() -> float:
	return tuning.leaf_dam_starve_length


func shape_flow(along: float, offset: float, cell: FlowCell) -> void:
	if _hold <= 0.0:
		return
	# The far end of the dam is ragged, so its grip fades out past its width.
	var grip: float = _hold * (1.0 - ramp(offset, tuning.leaf_dam_width, tuning.leaf_dam_width + 0.4))
	if along <= 0.0:
		# Behind the dam the water backs up, deeper and slower the closer it gets.
		var closeness: float = ramp(along, -tuning.leaf_dam_pool_length, 0.0)
		cell.depth_scale *= lerpf(1.0, tuning.leaf_dam_pool_depth, closeness * grip)
		cell.speed_scale *= lerpf(1.0, tuning.leaf_dam_leak, closeness * closeness * grip)
	else:
		# Below it the gutter is starved until the trickle gathers again.
		var starved: float = 1.0 - ramp(along, 0.0, tuning.leaf_dam_starve_length)
		cell.depth_scale *= lerpf(1.0, tuning.leaf_dam_starve_depth, starved * grip)
		cell.speed_scale *= lerpf(1.0, 0.6, starved * grip)


func _build_leaves() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 21
	var half_width: float = tuning.leaf_dam_width * 0.5
	for index: int in LEAF_COUNT:
		var leaf: MeshInstance3D = MeshInstance3D.new()
		var mesh: PrismMesh = PrismMesh.new()
		mesh.size = Vector3(
			random.randf_range(0.1, 0.19), random.randf_range(0.1, 0.19), random.randf_range(0.02, 0.04)
		)
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = LEAF_COLORS[index % LEAF_COLORS.size()] * random.randf_range(0.85, 1.1)
		material.roughness = 1.0
		material.metallic_specular = 0.0
		mesh.material = material
		leaf.mesh = mesh
		var across: float = lerpf(-half_width, half_width, (float(index) + 0.5) / float(LEAF_COUNT))
		across += random.randf_range(-0.05, 0.05)
		# Heaped highest against the curb and thinning out toward the road.
		var heap: float = tuning.leaf_dam_height * lerpf(1.0, 0.45, (across + half_width) / tuning.leaf_dam_width)
		leaf.position = Vector3(
			across,
			random.randf_range(0.03, heap * 1.35),
			random.randf_range(-0.5, 0.5) * tuning.leaf_dam_thickness,
		)
		leaf.rotation = Vector3(
			random.randf_range(-1.3, 1.3), random.randf_range(0.0, TAU), random.randf_range(-0.6, 0.6)
		)
		add_child(leaf)
		_leaves.append(leaf)
		_leaf_homes.append(leaf.transform)
		# Local -Z is downstream.
		_leaf_drift.append(Vector3(
			random.randf_range(-0.15, 0.15), random.randf_range(-0.04, 0.02), -random.randf_range(0.8, 1.8)
		))
