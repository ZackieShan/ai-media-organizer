extends Node3D
## Self-contained closed basin. Run demo.tscn in a Forward+ project.
## Click the basin to generate a wave without injecting new water.

const SIZE := Vector2i(128, 80)
const CELL := Vector2(0.025, 0.025)
const CENTRE := Vector3(1.6, 0.0, -1.0)
const SOLVER := preload("res://addons/regatta_water/shallow_water.glsl")
const SURFACE := preload("res://addons/regatta_water/water_surface.gdshader")
var _water := ShallowWater.new()
var _wind := RegattaWind.new()
var _surface := ShaderMaterial.new()
var _state: ImageTexture
var _camera := Camera3D.new()
var _time := 0.0
var _impact := Vector2(-1.0, -1.0)


func _ready() -> void:
	if not _water.start(SIZE.x, SIZE.y, SOLVER):
		push_error("The basin needs a rendering device")
		set_physics_process(false)
		return
	var bed := PackedFloat32Array()
	bed.resize(SIZE.x * SIZE.y * 4)
	var aux := bed.duplicate()
	var state := bed.duplicate()
	for i: int in range(0, bed.size(), 4):
		bed[i + 1] = 0.016
		state[i] = 0.075 if (i >> 2) % SIZE.x < 36 else 0.035
	_water.set_maps(bed, aux)
	_water.set_water(state)
	_surface.shader = SURFACE
	_surface.set_shader_parameter(&"murk", 6.0)
	_surface.set_shader_parameter(&"deep_color", Color("076072"))
	_surface.set_shader_parameter(&"rain_speckle", 0.24)
	_surface.set_shader_parameter(&"bed_map", ImageTexture.create_from_image(_image(bed.to_byte_array())))
	_state = ImageTexture.create_from_image(_image(state.to_byte_array()))
	_surface.set_shader_parameter(&"water_map", _state)
	RegattaSurface.build(self, _surface, SIZE, CELL)
	_wind.steady = Vector3(2.0, 0.0, 0.0)
	_wind.gust(CENTRE, Vector3(0.0, 0.0, -6.0), 5.0)

	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_SKY
	sky.environment.sky = Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("315778")
	sky_material.sky_horizon_color = Color("fbefd6")
	sky_material.ground_bottom_color = Color("25364b")
	sky_material.ground_horizon_color = Color("839fad")
	sky.environment.sky.sky_material = sky_material
	add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-19, -158, 0)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	add_child(sun)
	# Tile grout gives a stationary reference for refraction.
	_box(CENTRE + Vector3.DOWN * 0.05, Vector3(3.2, 0.1, 2.0), Color("35999a"))
	for i: int in range(1, 16):
		_box(Vector3(i * 0.2, 0.0, -1.0), Vector3(0.006, 0.002, 2.0), Color("aac5bd"))
	for i: int in range(1, 10):
		_box(Vector3(1.6, 0.0, -i * 0.2), Vector3(3.2, 0.002, 0.006), Color("aac5bd"))
	for side: float in [-1.0, 1.0]:
		_box(CENTRE + Vector3(1.6 * side, 0, 0), Vector3(0.05, 0.26, 2.05), Color("263548"))
		_box(CENTRE + Vector3(0, 0, side), Vector3(3.2, 0.26, 0.05), Color("263548"))
	# Distance marks along the far wall make the reflections easy to see.
	for i: int in range(1, 16):
		var tall := i % 5 == 0
		_box(Vector3(i * 0.2, 0.088, -1.973), Vector3(0.02 if tall else 0.009, 0.082 if tall else 0.045, 0.005),
				Color("ff8b43") if tall else Color("d0ebed"))
	add_child(_camera)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 65
	_camera.look_at_from_position(CENTRE + Vector3(0.49, 0.78, 2.12), CENTRE)


func _box(at: Vector3, size: Vector3, color: Color) -> void:
	var instance := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	shape.material = look
	instance.mesh = shape
	instance.position = at
	add_child(instance)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var ray := _camera.project_ray_normal(event.position)
		var point: Variant = Plane(Vector3.UP, 0.046).intersects_ray(_camera.global_position, ray)
		if point != null and Rect2(Vector2.ZERO, Vector2(SIZE) * CELL).has_point(Vector2(point.x, -point.z)):
			_impact = Vector2(point.x, -point.z)


func _physics_process(delta: float) -> void:
	_time += delta
	_wind.advance(delta)
	var air := _wind.overhead(CENTRE) * RegattaWind.height_factor(10.0, 0.002)
	var steps := ShallowWater.substeps(CELL, delta, 0.12, 2.0)
	var params := ShallowWater.parameters(CELL, delta / steps)
	params[ShallowWater.WIND] = air.x
	params[ShallowWater.WIND + 1] = -air.z
	_surface.set_shader_parameter(&"uniform_air", Vector2(air.x, -air.z))
	if _impact.x >= 0.0:
		params[10] = 1.0
		params[ShallowWater.BRUSH_PLACE] = _impact.x
		params[ShallowWater.BRUSH_PLACE + 1] = _impact.y
		params[ShallowWater.BRUSH_PLACE + 2] = 0.14
		params[ShallowWater.BRUSH_PLACE + 3] = 0.14
		params[ShallowWater.BRUSH_PUSH + 3] = 1.0 / delta
		params[ShallowWater.BRUSH_MORE] = 1.5
		_impact.x = -1.0
	_state.update(_image(_water.step(params, steps)))
	_surface.set_shader_parameter(&"flow_time", _time)


func _image(data: PackedByteArray) -> Image:
	return Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGBAF, data)


func _exit_tree() -> void:
	_water.stop()
