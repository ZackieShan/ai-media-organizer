class_name Stick
extends Node3D
## The player's only tool. It follows the pointer, hovering over the water.
## A press jabs it down: on water that is a poke, on something pokeable (the
## leaf dam) it pokes that instead. Dragging it across the water sends small
## waves in the direction of the drag.

## Physics layer that pokeable things sit on. They must have a poke() method.
const POKEABLE_LAYER: int = 1 << 3
const RAY_STEP: float = 0.2
const RAY_LENGTH: float = 14.0

## Something pokeable was poked instead of the water.
signal poked_object(object: Node, at: Vector3)
## The water was poked.
signal poked_water(at: Vector3)

@export var tuning: Tuning
@export var flow: FlowField
@export var pointer: PointerInput

## Where the pointer meets the water or the ground.
var _target: Vector3 = Vector3.ZERO
var _target_in_reach: bool = false
var _target_wet: bool = false
## Where the last wave was sent from, while dragging.
var _drag_anchor: Vector3 = Vector3.ZERO
var _dragging_on_water: bool = false
## 1 at the start of a jab, falling to 0 when it is over.
var _jab: float = 0.0
var _jab_point: Vector3 = Vector3.ZERO

@onready var _shaft: MeshInstance3D = $Shaft


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	pointer.pressed.connect(_on_pointer_pressed)
	pointer.dragged.connect(_on_pointer_dragged)
	pointer.released.connect(_on_pointer_released)


func _process(delta: float) -> void:
	_jab = maxf(_jab - delta / tuning.stick_jab_time, 0.0)
	_aim(pointer.screen_position)
	_pose()


func _on_pointer_pressed(screen_position: Vector2) -> void:
	_aim(screen_position)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	# Something pokeable under the pointer wins over the water behind it.
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		from, from + camera.project_ray_normal(screen_position) * RAY_LENGTH, POKEABLE_LAYER
	)
	query.collide_with_areas = true
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var at: Vector3 = hit["position"]
		var object: Node = hit["collider"]
		if from.distance_to(at) <= tuning.stick_reach and object.has_method(&"poke"):
			_start_jab(at)
			object.call(&"poke", at)
			poked_object.emit(object, at)
			return
	if not _target_in_reach:
		return
	_start_jab(_target)
	if _target_wet:
		flow.poke(_target)
		poked_water.emit(_target)
		_drag_anchor = _target
		_dragging_on_water = true


func _on_pointer_dragged(screen_position: Vector2, _movement: Vector2) -> void:
	_aim(screen_position)
	if not _target_in_reach or not _target_wet:
		_dragging_on_water = false
		return
	if not _dragging_on_water:
		_drag_anchor = _target
		_dragging_on_water = true
		return
	var stroke: Vector3 = _target - _drag_anchor
	stroke.y = 0.0
	if stroke.length() >= tuning.wave_spacing:
		flow.push_wave(_target, stroke)
		_drag_anchor = _target


func _on_pointer_released(_screen_position: Vector2) -> void:
	_dragging_on_water = false


func _start_jab(at: Vector3) -> void:
	_jab = 1.0
	_jab_point = at


## Finds where the pointer's line of sight first meets the water or the ground.
func _aim(screen_position: Vector2) -> void:
	_target_in_reach = false
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var along: Vector3 = camera.project_ray_normal(screen_position)
	var near: float = 0.0
	var far: float = 0.0
	var found: bool = false
	# Only look as far as the stick could reach, with a little to spare.
	var limit: float = minf(RAY_LENGTH, tuning.stick_reach + 0.6)
	while far < limit:
		far += RAY_STEP
		if _height_above_surface(from + along * far) <= 0.0:
			found = true
			break
		near = far
	if not found:
		return
	for i: int in 8:
		var middle: float = (near + far) * 0.5
		if _height_above_surface(from + along * middle) > 0.0:
			near = middle
		else:
			far = middle
	_target = from + along * far
	var water: FlowSample = flow.sample(_target)
	_target_wet = water.depth > 0.0
	_target.y = maxf(water.surface_y, water.ground_y)
	_target_in_reach = far <= tuning.stick_reach


func _height_above_surface(at: Vector3) -> float:
	var water: FlowSample = flow.sample(at)
	return at.y - maxf(water.surface_y, water.ground_y)


## Places the stick so it runs from the kid's hand, low and to the side of
## the camera, to its tip over the target.
func _pose() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	visible = camera != null and (_target_in_reach or _jab > 0.0)
	if not visible:
		return
	var view: Transform3D = camera.global_transform
	var hand: Vector3 = view.origin + view.basis.x * 0.2 - view.basis.y * 0.06 - view.basis.z * 0.2
	var tip: Vector3 = _target + Vector3.UP * tuning.stick_hover
	if _jab > 0.0:
		# Down fast, back up slower.
		var dip: float = sin(clampf(1.0 - _jab, 0.0, 1.0) ** 0.5 * PI)
		var jab_tip: Vector3 = _jab_point - Vector3.UP * 0.015
		tip = tip.lerp(jab_tip, dip) if _target_in_reach else jab_tip
	var reach: Vector3 = hand - tip
	var length: float = maxf(reach.length(), 0.05)
	var back: Vector3 = reach / length
	var side: Vector3 = Vector3.UP.cross(back).normalized()
	global_transform = Transform3D(Basis(side, back.cross(side), back * length), tip)
