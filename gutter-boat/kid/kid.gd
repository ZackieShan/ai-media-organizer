class_name Kid
extends Node3D
## The player: a kid crouched beside the gutter. There is no steering. The
## kid can do two things to the water, both through the one pointer:
##
## - Blow. Press near the boat and drag. The breath starts where the pointer
##   went down and blows toward where it is now, for as long as it is held
##   and there is air in the lungs. The kid is running beside the boat, so
##   the breath keeps pace with the camera.
## - Set a rock down. A click on the gutter puts a rock there, and the water
##   parts around it. A click on a rock picks it back up. A click on the leaf
##   dam pulls it apart.

## Physics layer of things a click can touch. They, or a parent, must have a poke() method.
const TOUCHABLE_LAYER: int = 1 << 3
const RAY_STEP: float = 0.2

## The kid started to blow.
signal blew
## The kid set a rock down.
signal rock_set

@export var tuning: Tuning
@export var flow: FlowField
@export var street: Street
@export var pointer: PointerInput

## Air left in the lungs, from 0 (empty) to 1 (full).
## False while the kid is busy at the build bench and not minding the gutter.
var active: bool = true
var lungs: float = 1.0
## Rocks not yet set down.
var rocks_in_hand: int = 0

## Where the pointer meets the water or the ground.
var _target: Vector3 = Vector3.ZERO
var _target_found: bool = false
var _target_in_reach: bool = false
var _press_screen: Vector2 = Vector2.ZERO
var _press_point: Vector3 = Vector3.ZERO
## Where the breath starts, measured from the camera so it runs along with the kid.
var _breath_from_camera: Vector3 = Vector3.ZERO
var _press_in_reach: bool = false
var _press_can_drop: bool = false
var _press_from: Vector3
var _press_ray: Vector3
var _blowing: bool = false
## Out of breath. Lasts until the pointer is let go.
var _winded: bool = false
var _wind_direction: Vector3 = Vector3.ZERO
var _puffs: CPUParticles3D = null
var _marker: MeshInstance3D = null
## A see-through rock under the pointer, wherever a click would set one down.
var _ghost: MeshInstance3D = null


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	global_transform = Transform3D.IDENTITY
	rocks_in_hand = tuning.rock_count
	_build_marker()
	_build_puffs()
	pointer.pressed.connect(_on_pointer_pressed)
	pointer.dragged.connect(_on_pointer_dragged)
	pointer.released.connect(_on_pointer_released)


func _physics_process(delta: float) -> void:
	if not active:
		flow.clear_wind()
		return
	if is_blowing():
		lungs = maxf(lungs - delta / tuning.breath_lungs, 0.0)
		if lungs <= 0.0:
			_winded = true
		flow.set_wind(_breath_origin(), _wind_direction * tuning.breath_speed)
	else:
		flow.clear_wind()
		if not _blowing:
			lungs = minf(lungs + delta / tuning.breath_refill, 1.0)


func _process(_delta: float) -> void:
	if not active:
		_puffs.emitting = false
		_marker.visible = false
		_ghost.visible = false
		return
	_aim(pointer.screen_position)
	var blowing: bool = is_blowing()
	_puffs.emitting = blowing
	if blowing:
		_puffs.global_position = _breath_origin() + Vector3.UP * 0.035
		_puffs.direction = _wind_direction
	var can_drop := _target_found and rocks_in_hand > 0 and _rock_fits(street.to_course(_target))
	_marker.visible = (_target_in_reach or can_drop) and not _blowing
	if _marker.visible:
		_marker.global_position = _target + Vector3.UP * 0.004
	_ghost.visible = _marker.visible and can_drop
	if _ghost.visible:
		var course: Vector2 = street.to_course(_target)
		var ground: float = street.profile_height(course.y) - street.pit_depth(course.x, course.y)
		_ghost.global_position = street.to_world(course.x, course.y, ground + tuning.rock_radius * 0.5)


## True while air is actually coming out.
func is_blowing() -> bool:
	return _blowing and not _winded


## Where on the screen the pointer went down.
func press_screen() -> Vector2:
	return _press_screen


## Picks every rock back up.
func gather_rocks() -> void:
	for rock: Rock in _rocks():
		_take(rock)


func _on_pointer_pressed(screen_position: Vector2) -> void:
	if not active:
		return
	_aim(screen_position)
	_press_screen = screen_position
	_press_point = _target
	_press_in_reach = _target_in_reach
	_press_can_drop = _target_found
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_breath_from_camera = _target - camera.global_position
		_press_from = camera.project_ray_origin(screen_position)
		_press_ray = camera.project_ray_normal(screen_position)
	_blowing = false
	_winded = false


func _on_pointer_dragged(screen_position: Vector2, _movement: Vector2) -> void:
	if not active:
		return
	_aim(screen_position)
	if not _press_in_reach or not _target_found:
		return
	var stroke: Vector3 = _target - _breath_origin()
	stroke.y = 0.0
	if stroke.length() >= tuning.breath_min_stroke:
		if not _blowing:
			blew.emit()
		_blowing = true
		_wind_direction = stroke.normalized()


func _on_pointer_released(_screen_position: Vector2) -> void:
	if not active:
		_blowing = false
		return
	var was_blowing: bool = _blowing
	_blowing = false
	_winded = false
	if not was_blowing and _press_can_drop:
		_touch()


## Where the breath starts right now, on the water or the ground.
func _breath_origin() -> Vector3:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return _press_point
	var at: Vector3 = camera.global_position + _breath_from_camera
	var water: FlowSample = flow.sample(at)
	at.y = maxf(water.surface_y, water.ground_y)
	return at


## A right click only retrieves a rock. It cannot place one, blow,
## open a hydrant or disturb a leaf dam.
func _unhandled_input(event: InputEvent) -> void:
	if not active or not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_RIGHT:
		return
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		# Distant stones can be smaller than the cursor. Give them a small
		# minimum screen target and choose the closest match under the tip.
		var best: Rock = null
		var nearest: float = INF
		for rock: Rock in _rocks():
			var at := rock.global_position
			if camera.is_position_behind(at) or camera.global_position.distance_to(at) > tuning.rock_reach + tuning.rock_radius:
				continue
			var center := camera.unproject_position(at)
			var edge := camera.unproject_position(at + camera.global_basis.x * tuning.rock_radius)
			var miss := center.distance_to(event.position)
			if miss <= maxf(10.0 * Style.U, center.distance_to(edge)) and miss < nearest:
				best = rock
				nearest = miss
		if best != null:
			_take(best)
		get_viewport().set_input_as_handled()


func _poke(from: Vector3, ray: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, from + ray * tuning.rock_reach, TOUCHABLE_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var at: Vector3 = hit.position
	var node: Node = hit.collider
	while node != null and not node.has_method(&"poke"):
		node = node.get_parent()
	if node == null:
		return false
	if not node is Rock and from.distance_to(at) > tuning.kid_reach + 0.3:
		return false
	node.call(&"poke", at)
	return true


func _touch() -> void:
	# Use the same ray the preview showed, even as the camera runs along.
	if not _poke(_press_from, _press_ray):
		_place_rock(_press_point)


func _place_rock(at: Vector3) -> void:
	if rocks_in_hand <= 0:
		return
	var course: Vector2 = street.to_course(at)
	if not _rock_fits(course):
		return
	# Not on top of something floating.
	for node: Node in get_tree().get_nodes_in_group(FloatingBody.GROUP):
		if (node as Node3D).global_position.distance_to(at) < tuning.rock_radius + 0.1:
			return
	var rock: Rock = Rock.new()
	rock.tuning = tuning
	rock.street = street
	rock.course = course
	rock.taken.connect(_take.bind(rock))
	add_child(rock)
	flow.add_obstacle(rock)
	rocks_in_hand -= 1
	rock_set.emit()


## True where the gutter has room for a rock.
func _rock_fits(course: Vector2) -> bool:
	if course.y < tuning.rock_radius * 0.5 or course.y > tuning.rock_place_width:
		return false
	return course.x >= 0.3 and course.x <= street.drain_start() - 0.3


func _take(rock: Rock) -> void:
	if rock.is_queued_for_deletion():
		return
	flow.remove_obstacle(rock)
	rock.queue_free()
	rocks_in_hand += 1


func _rocks() -> Array[Rock]:
	var found: Array[Rock] = []
	for child: Node in get_children():
		if child is Rock and not child.is_queued_for_deletion():
			found.append(child as Rock)
	return found


## Finds where the pointer's line of sight first meets the water or the ground.
func _aim(screen_position: Vector2) -> void:
	_target_found = false
	_target_in_reach = false
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var along: Vector3 = camera.project_ray_normal(screen_position)
	var near: float = 0.0
	var far: float = 0.0
	var limit: float = maxf(tuning.rock_reach, tuning.kid_reach)
	while far < limit:
		far = minf(far + RAY_STEP, limit)
		if _height_above_surface(from + along * far) <= 0.0:
			_target_found = true
			break
		near = far
	if not _target_found:
		return
	for i: int in 8:
		var middle: float = (near + far) * 0.5
		if _height_above_surface(from + along * middle) > 0.0:
			near = middle
		else:
			far = middle
	_target = from + along * far
	var water: FlowSample = flow.sample(_target)
	_target.y = maxf(water.surface_y, water.ground_y)
	_target_in_reach = far <= tuning.kid_reach
	_target_found = far <= tuning.rock_reach


func _height_above_surface(at: Vector3) -> float:
	var water: FlowSample = flow.sample(at)
	return at.y - maxf(water.surface_y, water.ground_y)


## A faint ring on the ground under the pointer, where a click or a breath would land.
func _build_marker() -> void:
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = tuning.rock_radius * 0.85
	ring.outer_radius = tuning.rock_radius
	ring.rings = 24
	ring.ring_segments = 4
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(1.0, 1.0, 1.0, 0.6)
	ring.material = look
	_marker = MeshInstance3D.new()
	_marker.mesh = ring
	_marker.scale = Vector3(1.0, 0.1, 1.0)
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marker)
	_ghost = Props.instance(&"rock_a")
	_ghost.scale = Vector3.ONE * tuning.rock_radius
	_ghost.transparency = 0.5
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false
	add_child(_ghost)


## Soft white puffs that show the breath and where it is going.
func _build_puffs() -> void:
	var puff: SphereMesh = SphereMesh.new()
	puff.radius = 0.006
	puff.height = 0.012
	puff.radial_segments = 8
	puff.rings = 4
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(1.0, 1.0, 1.0, 0.22)
	puff.material = look
	var fade: Curve = Curve.new()
	fade.add_point(Vector2(0.0, 0.4))
	fade.add_point(Vector2(0.6, 1.6))
	fade.add_point(Vector2(1.0, 0.0))
	_puffs = CPUParticles3D.new()
	_puffs.mesh = puff
	_puffs.amount = 28
	_puffs.local_coords = false
	_puffs.emitting = false
	_puffs.gravity = Vector3.ZERO
	_puffs.spread = rad_to_deg(atan(tuning.breath_spread))
	_puffs.initial_velocity_min = tuning.breath_speed * 0.3
	_puffs.initial_velocity_max = tuning.breath_speed * 0.45
	_puffs.lifetime = tuning.breath_length / (tuning.breath_speed * 0.4)
	_puffs.damping_min = 1.5
	_puffs.damping_max = 2.5
	_puffs.scale_amount_curve = fade
	_puffs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_puffs.emission_sphere_radius = tuning.breath_radius * 0.5
	_puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_puffs)
