class_name RenderProfile
extends RefCounted
## The full-resolution profile spends its budget on the water material.
## The other modes trade extra screen effects against internal resolution.
const MODES := ["native", "balanced", "cinematic"]
static var mode := ""

var _view: Viewport
var _camera: Camera3D
var _lens: CameraAttributes
var _environment: Environment
var _sun: DirectionalLight3D
var _stream: bool
var _shadow_mode: DirectionalLight3D.ShadowMode
var _shadow_distance: float
var _lod: float


func _init(view: Viewport, camera: Camera3D, environment: Environment,
		sun: DirectionalLight3D, stream: bool) -> void:
	_view = view
	_camera = camera
	_lens = camera.attributes
	_environment = environment
	_sun = sun
	_stream = stream
	_shadow_mode = sun.directional_shadow_mode
	_shadow_distance = sun.directional_shadow_max_distance
	_lod = view.mesh_lod_threshold
	if mode.is_empty():
		mode = OS.get_environment("REGATTA_RENDER").to_lower()
		if mode not in MODES:
			mode = "native"
	_apply()


func cycle() -> String:
	mode = MODES[(MODES.find(mode) + 1) % MODES.size()]
	_apply()
	return mode.capitalize()


func _apply() -> void:
	var cinematic := mode == "cinematic"
	var upscale := mode == "balanced" and RenderingServer.get_rendering_device() != null
	_view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if upscale else Viewport.SCALING_3D_MODE_BILINEAR
	# Stream banks fill the view with scanned rocks and layers of foliage.
	# Concentrate directional shadow detail around the boat in Balanced.
	var dense := upscale and _stream
	_view.scaling_3d_scale = (0.60 if dense else 0.70) if upscale else 1.0
	_view.mesh_lod_threshold = 2.5 if dense else _lod
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if dense else _shadow_mode
	_sun.directional_shadow_max_distance = 10.0 if dense else _shadow_distance
	_view.msaa_3d = Viewport.MSAA_2X if cinematic else Viewport.MSAA_DISABLED
	_view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if cinematic else Viewport.SCREEN_SPACE_AA_FXAA
	# The transparent water has its own reflection pass in every mode.
	_environment.ssr_enabled = cinematic
	_environment.ssao_enabled = cinematic
	_environment.glow_enabled = cinematic
	_camera.attributes = _lens if cinematic else null
