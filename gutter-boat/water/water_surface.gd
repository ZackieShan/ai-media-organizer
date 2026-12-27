class_name WaterSurface
extends Node3D
## The water you see. It is drawn straight from the simulation: a sheet with
## one corner for every cell of the flow field's grid, lifted by
## water_surface.gdshader to the height the water really is there, and
## coloured, rippled and foamed by how deep and how fast it really runs.
## The picture and the physics are the same water.

@export var tuning: Tuning
@export var flow: FlowField
@export var shader: Shader

var _material: ShaderMaterial = null


func _ready() -> void:
	flow.prepare()
	top_level = true
	global_transform = Transform3D.IDENTITY
	_material = ShaderMaterial.new()
	_material.shader = shader
	_build_sheet()
	_set_textures()
	_update_look()


func _process(_delta: float) -> void:
	flow.refresh_textures()
	_material.set_shader_parameter(&"flow_time", flow.visual_time())
	_material.set_shader_parameter(&"rain_speckle", tuning.rain_speckle * flow.storm_strength())
	if Engine.get_process_frames() % 30 == 0:
		_update_look()


## Hands the shader the two textures it draws the water from. They are the
## same two for the whole run: the flow field writes new water into them.
## Handing them over again every frame would make the engine set the whole
## surface up again every frame.
func _set_textures() -> void:
	flow.refresh_textures()
	_material.set_shader_parameter(&"water_map", flow.water_texture)
	_material.set_shader_parameter(&"air_map", flow.air_texture)
	_material.set_shader_parameter(&"has_air", true)
	_material.set_shader_parameter(&"bed_map", flow.bed_texture)
	_material.set_shader_parameter(&"bank_fade_rows", 12.0)


## The look of the water, from the tuning resource. Done twice a second so
## changes made in the inspector while the game runs still show.
func _update_look() -> void:
	_material.set_shader_parameter(&"deep_color", tuning.water_deep_color)
	_material.set_shader_parameter(&"shallow_color", tuning.water_shallow_color)
	_material.set_shader_parameter(&"foam_color", tuning.foam_color)
	_material.set_shader_parameter(&"murk", tuning.water_murk)
	_material.set_shader_parameter(&"bending", tuning.water_bending)
	_material.set_shader_parameter(&"roughness", tuning.water_roughness)
	_material.set_shader_parameter(&"local_reflections", tuning.water_reflections)
	_material.set_shader_parameter(&"ripple_detail", tuning.water_ripple_detail)
	_material.set_shader_parameter(&"foam_amount", tuning.water_foam)


## Describe the curved street in the same local frames as the wind field.
func _build_sheet() -> void:
	var origins := PackedVector3Array()
	var directions := PackedVector3Array()
	for column: int in flow.columns:
		var distance := (column + 0.5) * FlowField.CELL_ALONG
		origins.append(flow.street.position_at(distance))
		directions.append(flow.street.road_dir_at(distance))
	RegattaSurface.build(self, _material, Vector2i(flow.columns, flow.rows),
			Vector2(FlowField.CELL_ALONG, FlowField.CELL_ACROSS), flow.offset_min, origins, directions)
