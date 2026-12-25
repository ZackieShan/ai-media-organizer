class_name WaterSurface
extends Node3D
## The water you see. It is drawn straight from the simulation: a sheet with
## one corner for every cell of the flow field's grid, lifted by
## water_surface.gdshader to the height the water really is there, and
## coloured, rippled and foamed by how deep and how fast it really runs.
## The picture and the physics are the same water.

## Cells along the street in each piece of the sheet. Pieces out of sight are not drawn.
const PIECE_COLUMNS: int = 64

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
	_material.set_shader_parameter(&"bed_map", flow.bed_texture)
	_material.set_shader_parameter(&"cell_size", Vector2(FlowField.CELL_ALONG, FlowField.CELL_ACROSS))
	_material.set_shader_parameter(&"offset_min", flow.offset_min)


## The look of the water, from the tuning resource. Done twice a second so
## changes made in the inspector while the game runs still show.
func _update_look() -> void:
	_material.set_shader_parameter(&"deep_color", tuning.water_deep_color)
	_material.set_shader_parameter(&"shallow_color", tuning.water_shallow_color)
	_material.set_shader_parameter(&"foam_color", tuning.foam_color)
	_material.set_shader_parameter(&"deep_depth", tuning.water_deep_depth)
	_material.set_shader_parameter(&"opacity_deep", tuning.water_opacity_deep)
	_material.set_shader_parameter(&"opacity_shallow", tuning.water_opacity_shallow)
	_material.set_shader_parameter(&"roughness", tuning.water_roughness)
	_material.set_shader_parameter(&"ripple_detail", tuning.water_ripple_detail)
	_material.set_shader_parameter(&"foam_amount", tuning.water_foam)


## Builds the sheet in pieces along the street. Every corner sits over the
## middle of one cell and carries that cell's number, so the shader can look
## its water up.
func _build_sheet() -> void:
	var street: Street = flow.street
	var first: int = 0
	while first < flow.columns - 1:
		var last: int = mini(first + PIECE_COLUMNS, flow.columns - 1)
		var points: PackedVector3Array = PackedVector3Array()
		var normals: PackedVector3Array = PackedVector3Array()
		var tangents: PackedFloat32Array = PackedFloat32Array()
		var cells: PackedVector2Array = PackedVector2Array()
		var corners: PackedInt32Array = PackedInt32Array()
		for column: int in range(first, last + 1):
			var distance: float = (float(column) + 0.5) * FlowField.CELL_ALONG
			var origin: Vector3 = street.to_world(distance, 0.0)
			var across: Vector3 = street.road_dir_at(distance)
			var downstream: Vector3 = street.tangent_at(distance)
			downstream = Vector3(downstream.x, 0.0, downstream.z).normalized()
			for row: int in flow.rows:
				var offset: float = flow.offset_min + (float(row) + 0.5) * FlowField.CELL_ACROSS
				points.append(origin + across * offset)
				normals.append(Vector3.UP)
				tangents.append_array([downstream.x, downstream.y, downstream.z, 1.0])
				cells.append(Vector2(float(column), float(row)))
		for column: int in last - first:
			for row: int in flow.rows - 1:
				var a: int = column * flow.rows + row
				var b: int = a + 1
				var c: int = a + flow.rows + 1
				var d: int = a + flow.rows
				corners.append_array([a, b, c, a, c, d])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = cells
		arrays[Mesh.ARRAY_INDEX] = corners
		var piece_mesh: ArrayMesh = ArrayMesh.new()
		piece_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		piece_mesh.surface_set_material(0, _material)
		var piece: MeshInstance3D = MeshInstance3D.new()
		piece.mesh = piece_mesh
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The shader moves the sheet up and down, so give culling some room.
		piece.extra_cull_margin = 1.0
		add_child(piece)
		first = last
