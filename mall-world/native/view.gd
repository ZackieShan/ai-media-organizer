class_name DreamView
extends SubViewport
## A second camera drawing to a picture the main view can use: the world upside down for still water to show,
## or the room on the other side of a door that should not lead there.
## The picture is kept in scene light (no tone curve of its own), so the main view's exposure and glow treat it like anything else.

var cam: Camera3D
var env: Environment
var scale := 1.0


func _init() -> void:
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	use_hdr_2d = true
	transparent_bg = false
	handle_input_locally = false
	gui_disable_input = true
	msaa_3d = Viewport.MSAA_DISABLED
	screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	positional_shadow_atlas_size = 0
	render_target_update_mode = SubViewport.UPDATE_DISABLED


## Take the main view's environment, without the parts a second view can do without.
func follow(src: Environment, cheap := true) -> void:
	if env == null:
		env = src.duplicate()
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.glow_enabled = false
		env.adjustment_enabled = false
		if cheap:
			env.ssr_enabled = false
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.volumetric_fog_enabled = false
		cam.environment = env
	env.tonemap_exposure = 1.0
	env.tonemap_white = 1.0
	env.background_energy_multiplier = src.background_energy_multiplier
	env.ambient_light_energy = src.ambient_light_energy
	env.ambient_light_sky_contribution = src.ambient_light_sky_contribution
	env.ambient_light_color = src.ambient_light_color
	env.reflected_light_source = src.reflected_light_source
	env.fog_light_color = src.fog_light_color
	env.fog_depth_end = src.fog_depth_end
	env.fog_density = src.fog_density


func fit(main: Viewport, main_cam: Camera3D) -> void:
	# the window's real pixels, not the size the menus are laid out at
	var px := Vector2((main as Window).size) if main is Window else main.get_visible_rect().size
	var want := Vector2i((px * main.scaling_3d_scale * scale).max(Vector2(64, 36)))
	if size != want:
		size = want
	cam.fov = main_cam.fov
	cam.near = main_cam.near
	cam.far = main_cam.far


func on(active: bool) -> void:
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
