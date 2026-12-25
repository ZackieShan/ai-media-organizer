class_name WaterSurface
extends MeshInstance3D
## The water you see: a strip of small triangles lying along the gutter, drawn
## with water_surface.gdshader. This script builds the strip once and then
## feeds the shader the same numbers the flow field uses, so the picture and
## the physics stay in step.

@export var tuning: Tuning
@export var flow: FlowField
@export var shader: Shader

var _material: ShaderMaterial = null


func _ready() -> void:
	flow.prepare()
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = ShaderMaterial.new()
	_material.shader = shader
	mesh = _build_mesh()
	mesh.surface_set_material(0, _material)
	_update_shader()


func _process(_delta: float) -> void:
	_update_shader()


func _update_shader() -> void:
	var storm: float = flow.storm_strength()
	_material.set_shader_parameter(&"water_level", flow.channel_depth())
	_material.set_shader_parameter(&"flow_speed", flow.channel_speed())
	_material.set_shader_parameter(&"flow_time", flow.visual_time())
	_material.set_shader_parameter(&"depth_speed_exponent", tuning.depth_speed_exponent)
	_material.set_shader_parameter(
		&"wave_height", lerpf(tuning.wave_height_drizzle, tuning.wave_height_downpour, storm)
	)
	_material.set_shader_parameter(&"wave_depth_limit", tuning.wave_depth_limit)
	_material.set_shader_parameter(&"riffle_length", tuning.riffle_length)
	_material.set_shader_parameter(&"chop_length", tuning.chop_length)
	_material.set_shader_parameter(&"chop_speed", tuning.chop_speed)
	_material.set_shader_parameter(&"ripple_share", tuning.ripple_share)
	_material.set_shader_parameter(&"ripple_length", tuning.ripple_length)
	_material.set_shader_parameter(&"deep_color", tuning.water_deep_color)
	_material.set_shader_parameter(&"shallow_color", tuning.water_shallow_color)
	_material.set_shader_parameter(&"foam_color", tuning.foam_color)
	_material.set_shader_parameter(&"deep_depth", tuning.water_deep_depth)
	_material.set_shader_parameter(&"opacity_deep", tuning.water_opacity_deep)
	_material.set_shader_parameter(&"opacity_shallow", tuning.water_opacity_shallow)
	_material.set_shader_parameter(&"shore_foam_depth", tuning.shore_foam_depth)
	_material.set_shader_parameter(&"streak_amount", tuning.streak_amount)
	_material.set_shader_parameter(&"streak_length", tuning.streak_length)
	_material.set_shader_parameter(&"streak_width", tuning.streak_width)
	_material.set_shader_parameter(&"streak_strength", tuning.streak_strength)
	_material.set_shader_parameter(&"roughness", tuning.water_roughness)
	_material.set_shader_parameter(&"facet_contrast", tuning.facet_contrast)
	_material.set_shader_parameter(&"glassy", tuning.water_glassy)
	_material.set_shader_parameter(&"ripple_detail", tuning.water_ripple_detail)
	_material.set_shader_parameter(&"pulse_full_depth", tuning.pulse_full_depth)
	_material.set_shader_parameter(&"white_water_threshold", tuning.white_water_threshold)
	_material.set_shader_parameter(&"rain_speckle", tuning.rain_speckle * storm)
	_material.set_shader_parameter(&"sparkle", tuning.water_sparkle * tuning.sunshine(storm))
	_material.set_shader_parameter(&"flow_map", flow.grid.texture)
	_material.set_shader_parameter(
		&"flow_map_size", Vector2(float(flow.grid.columns), float(flow.grid.rows))
	)
	_material.set_shader_parameter(&"flow_map_cell", flow.grid.cell_size)
	_update_inflows()
	_update_pulses()


## Tells the shader where water joins or leaves the gutter.
func _update_inflows() -> void:
	var starts: PackedFloat32Array = flow.inflow_starts().duplicate()
	var mixes: PackedFloat32Array = flow.inflow_mixes().duplicate()
	var amounts: PackedFloat32Array = flow.inflow_amounts().duplicate()
	starts.resize(FlowField.MAX_INFLOWS)
	amounts.resize(FlowField.MAX_INFLOWS)
	var filled: int = mixes.size()
	mixes.resize(FlowField.MAX_INFLOWS)
	for index: int in range(filled, FlowField.MAX_INFLOWS):
		mixes[index] = 1.0
	_material.set_shader_parameter(&"inflow_start", starts)
	_material.set_shader_parameter(&"inflow_mix", mixes)
	_material.set_shader_parameter(&"inflow_amount", amounts)
	_material.set_shader_parameter(&"manning", flow.manning())
	_material.set_shader_parameter(&"depth_floor", tuning.depth_floor)


## Hands the splashes and ripples to the shader so the surface shows them.
func _update_pulses() -> void:
	var shapes: PackedVector4Array = PackedVector4Array()
	var states: PackedVector4Array = PackedVector4Array()
	shapes.resize(FlowField.MAX_PULSES)
	states.resize(FlowField.MAX_PULSES)
	var index: int = 0
	for pulse: FlowPulse in flow.pulses():
		shapes[index] = Vector4(
			pulse.origin.x, pulse.origin.z, pulse.direction.x, pulse.direction.z
		)
		states[index] = Vector4(
			pulse.front(),
			pulse.height * pulse.fade(),
			pulse.thickness,
			0.0 if pulse.is_ring() else pulse.half_length,
		)
		index += 1
	_material.set_shader_parameter(&"pulse_shape", shapes)
	_material.set_shader_parameter(&"pulse_state", states)


## Builds the strip. Every corner sits at the height of the gutter's low line
## and carries its course numbers, so the shader can lift it to the water level.
func _build_mesh() -> ArrayMesh:
	var street: Street = flow.street
	var rows: int = maxi(int(street.length / tuning.facet_length), 1)
	var columns: int = maxi(int(tuning.water_reach / tuning.facet_width), 1)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 3

	# Course numbers of every grid corner, nudged about so the facets are uneven.
	var corners: Array[PackedVector2Array] = []
	for row: int in rows + 1:
		var line: PackedVector2Array = PackedVector2Array()
		for column: int in columns + 1:
			var along: float = float(row)
			var across: float = float(column)
			if row > 0 and row < rows:
				along += random.randf_range(-1.0, 1.0) * tuning.facet_jitter
			if column > 0 and column < columns:
				across += random.randf_range(-1.0, 1.0) * tuning.facet_jitter
			line.append(Vector2(
				street.length * along / float(rows), tuning.water_reach * across / float(columns)
			))
		corners.append(line)

	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row: int in rows:
		for column: int in columns:
			var a: Vector2 = corners[row][column]
			var b: Vector2 = corners[row][column + 1]
			var c: Vector2 = corners[row + 1][column + 1]
			var d: Vector2 = corners[row + 1][column]
			# Alternate the diagonal so the facets do not line up in stripes.
			if (row + column) % 2 == 0:
				_add_facet(surface, street, a, b, c)
				_add_facet(surface, street, a, c, d)
			else:
				_add_facet(surface, street, a, b, d)
				_add_facet(surface, street, b, c, d)
	return surface.commit()


func _add_facet(surface: SurfaceTool, street: Street, p0: Vector2, p1: Vector2, p2: Vector2) -> void:
	for corner: Vector2 in [p0, p1, p2]:
		var downstream: Vector3 = street.tangent_at(corner.x)
		surface.set_normal(Vector3.UP)
		surface.set_tangent(Plane(downstream, 1.0))
		surface.set_uv(corner)
		surface.set_uv2(Vector2(
			street.profile_height(corner.y) - street.pit_depth(corner.x, corner.y),
			sqrt(street.slope_at(corner.x)),
		))
		surface.add_vertex(street.to_world(corner.x, corner.y))
