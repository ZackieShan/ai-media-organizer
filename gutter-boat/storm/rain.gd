class_name Rain
extends GPUParticles3D
## Rain streaks falling around the camera. How many fall follows the storm.

## A camera in this group is somewhere the rain does not reach.
const UNDER_COVER: StringName = &"under_cover"

@export var tuning: Tuning
@export var storm: Storm


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	local_coords = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	amount = tuning.rain_drops
	lifetime = tuning.rain_fall_height / tuning.rain_speed
	# Streaks face the camera and point the way they fall.
	transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var half: float = tuning.rain_area * 0.5
	visibility_aabb = AABB(
		Vector3(-half - 2.0, -tuning.rain_fall_height - 2.0, -half - 2.0),
		Vector3(tuning.rain_area + 4.0, tuning.rain_fall_height + 4.0, tuning.rain_area + 4.0),
	)

	var fall: ParticleProcessMaterial = ParticleProcessMaterial.new()
	fall.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fall.emission_box_extents = Vector3(half, 0.3, half)
	fall.direction = Vector3(tuning.rain_slant, -1.0, tuning.rain_slant * 0.4).normalized()
	fall.spread = 2.0
	fall.initial_velocity_min = tuning.rain_speed * 0.9
	fall.initial_velocity_max = tuning.rain_speed * 1.1
	fall.gravity = Vector3.ZERO
	process_material = fall

	var streak: QuadMesh = QuadMesh.new()
	streak.size = Vector2(tuning.rain_streak_width, tuning.rain_streak_length)
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = tuning.rain_color
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak.material = look
	draw_pass_1 = streak
	_follow_storm()


func _process(_delta: float) -> void:
	_follow_storm()
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	# No rain falls on a camera that is under cover, as inside the storm drain.
	visible = not camera.is_in_group(UNDER_COVER)
	for cover: Node in get_tree().get_nodes_in_group(Culvert.RAIN_COVER):
		if (cover as Culvert).covers(camera.global_position):
			visible = false
	# Keep the rain box over the patch of street the camera is looking at.
	var ahead: Vector3 = -camera.global_basis.z
	ahead.y = 0.0
	global_position = (
		camera.global_position
		+ ahead.normalized() * tuning.rain_area * 0.35
		+ Vector3.UP * tuning.rain_fall_height * 0.6
	)


## Leans the rain over in a wind.
func lean(wind: Vector3) -> void:
	var fall: ParticleProcessMaterial = process_material as ParticleProcessMaterial
	if fall == null:
		return
	var drift: Vector3 = wind * tuning.rain_lean / maxf(tuning.rain_speed, 0.1)
	fall.direction = Vector3(tuning.rain_slant + drift.x, -1.0, tuning.rain_slant * 0.4 + drift.z).normalized()


func _follow_storm() -> void:
	# A dry day has no rain at all, not even the storm's own drizzle.
	amount_ratio = lerpf(tuning.rain_drizzle_share * minf(tuning.storm_strength, 1.0), 1.0, storm.intensity)
	visible = amount_ratio > 0.001
