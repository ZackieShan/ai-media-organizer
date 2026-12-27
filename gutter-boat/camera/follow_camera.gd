class_name FollowCamera
extends Camera3D
## Runs along the road beside whatever it is following, low to the ground,
## the way a kid would chase a boat down the gutter. It has a top speed, so
## a boat in a flash flood pulls ahead.

## A tunnel on this street, set by whatever built it: where it starts and
## ends along the gutter, how far out from the curb its middle is, and how
## high to look from. While the boat is in it the camera follows from
## behind, down the tunnel. All zero for no tunnel.
static var tunnel: Vector4 = Vector4.ZERO

@export var tuning: Tuning
@export var street: Street

var _target: Node3D = null
## Where the camera is along the gutter.
var _run_distance: float = 0.0
var _aim: Vector3 = Vector3.ZERO


func _ready() -> void:
	_set_lens()
	# Moved every drawn frame, so it must not also be smoothed between physics ticks.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	fov = tuning.camera_fov
	_set_focus()
	_run_distance = tuning.launch_distance - tuning.camera_trail_distance
	_aim = _aim_point(street.to_world(tuning.launch_distance, tuning.channel_offset))
	_place()


func _process(delta: float) -> void:
	if is_instance_valid(_target):
		var target_position: Vector3 = _target.get_global_transform_interpolated().origin
		var goal: float = street.to_course(target_position).x - tuning.camera_trail_distance
		var pace: float = clampf(
			(goal - _run_distance) * tuning.camera_catch_up,
			-tuning.camera_run_speed,
			tuning.camera_run_speed,
		)
		_run_distance += pace * delta
		var blend: float = 1.0 - exp(-tuning.camera_aim_smoothing * delta)
		_aim = _aim.lerp(_aim_point(target_position), blend)
	_place()


## Starts following [param target]. With [param snap] the camera jumps
## straight to it instead of running to catch up.
func follow(target: Node3D, snap: bool = false) -> void:
	_target = target
	if snap and is_instance_valid(target):
		_run_distance = street.to_course(target.global_position).x - tuning.camera_trail_distance
		_aim = _aim_point(target.global_position)
		_place()


## Soft focus near and far, sharp around the boat, like a photo of a model.
func _set_focus() -> void:
	var lens: CameraAttributesPractical = CameraAttributesPractical.new()
	lens.dof_blur_near_enabled = tuning.camera_blur_near > 0.0 and tuning.camera_blur_amount > 0.0
	lens.dof_blur_near_distance = tuning.camera_blur_near
	lens.dof_blur_near_transition = tuning.camera_blur_near * 0.7
	lens.dof_blur_far_enabled = tuning.camera_blur_far > 0.0 and tuning.camera_blur_amount > 0.0
	lens.dof_blur_far_distance = tuning.camera_blur_far
	lens.dof_blur_far_transition = tuning.camera_blur_far_fade
	lens.dof_blur_amount = tuning.camera_blur_amount
	attributes = lens


func _aim_point(target_position: Vector3) -> Vector3:
	var distance: float = street.to_course(target_position).x
	return target_position + street.tangent_at(distance) * tuning.camera_look_ahead


func _place() -> void:
	if _in_tunnel():
		# Low in the middle of the tunnel, behind the boat, looking at the way out.
		var boat: Vector3 = _target.get_global_transform_interpolated().origin
		var along: float = street.to_course(boat).x
		var eye_inside: Vector3 = street.to_world(along - tuning.culvert_trail, tunnel.z, tunnel.w)
		var ahead: Vector3 = street.to_world(along + 0.6, tunnel.z, tunnel.w * 0.5)
		fov = tuning.culvert_fov
		near = 0.02
		look_at_from_position(eye_inside, boat.lerp(ahead, 0.5), Vector3.UP)
		return
	fov = tuning.camera_fov
	near = 0.05
	var eye: Vector3 = street.to_world(
		_run_distance, tuning.camera_side_distance, tuning.camera_height
	)
	look_at_from_position(eye, _aim, Vector3.UP)
	# Thunder close by: the ground shivers.
	var clock: float = float(Time.get_ticks_msec()) * 0.001
	var shake: float = tuning.thunder_shake * Lightning.rumble
	h_offset = shake * sin(clock * 61.0)
	v_offset = shake * sin(clock * 47.0 + 1.0)


## True while the boat being followed is in a tunnel, or about to be.
func _in_tunnel() -> bool:
	if tunnel.y <= tunnel.x or not is_instance_valid(_target):
		return false
	var where: Vector2 = street.to_course(_target.get_global_transform_interpolated().origin)
	# A boat washed out onto the road goes round the outside, in the daylight.
	if where.y > tunnel.z * 2.0 + 0.04:
		return false
	return where.x > tunnel.x - 0.25 and where.x < tunnel.y + tuning.culvert_trail * 0.8


## A real lens this close to something this small cannot hold the far end
## of the street sharp. The blur is what makes it read as small.
func _set_lens() -> void:
	var lens: CameraAttributesPractical = CameraAttributesPractical.new()
	lens.dof_blur_far_enabled = true
	lens.dof_blur_far_distance = tuning.lens_sharp_to
	lens.dof_blur_far_transition = tuning.lens_blur_over
	lens.dof_blur_amount = tuning.lens_blur
	attributes = lens
