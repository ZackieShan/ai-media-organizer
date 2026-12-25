class_name FlowDebugArrows
extends MultiMeshInstance3D
## Draws the flow field as a carpet of arrows lying on the water surface.
## Each arrow points the way the current runs, grows with its speed, shifts
## from blue (slow) to orange (fast), and rides the waves.

const SLOW_COLOR: Color = Color(0.25, 0.55, 1.0)
const MID_COLOR: Color = Color(0.95, 0.97, 1.0)
const FAST_COLOR: Color = Color(1.0, 0.55, 0.15)
## Arrows sit this far above the water so they do not flicker against it.
const LIFT: float = 0.004

@export var tuning: Tuning
@export var flow: FlowField

var _rows: int = 0
var _columns: int = 0
var _next_row: int = 0
var _rows_owed: float = 0.0


func _ready() -> void:
	flow.prepare()
	# The arrows are redrawn from the flow field, so they must not be smoothed
	# between physics ticks.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	global_transform = Transform3D.IDENTITY
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _build_arrow_mesh()
	_resize()
	for row: int in _rows:
		_refresh_row(row)


func _process(delta: float) -> void:
	if not visible:
		return
	_resize()
	# Refresh a few rows each frame, working down the gutter, so the cost is
	# spread evenly instead of landing on one frame.
	_rows_owed = minf(
		_rows_owed + float(_rows) * tuning.arrow_refresh_rate * delta, float(_rows)
	)
	while _rows_owed >= 1.0:
		_rows_owed -= 1.0
		_refresh_row(_next_row)
		_next_row = (_next_row + 1) % _rows


func _resize() -> void:
	var rows: int = int(flow.street.length / tuning.arrow_spacing_along) + 1
	var columns: int = maxi(int(tuning.arrow_reach / tuning.arrow_spacing_across), 1)
	if rows == _rows and columns == _columns:
		return
	_rows = rows
	_columns = columns
	_next_row = 0
	multimesh.instance_count = rows * columns


func _refresh_row(row: int) -> void:
	var street: Street = flow.street
	var top_speed: float = flow.speed_for(tuning.depth_downpour, street.mean_slope)
	var longest: float = tuning.arrow_spacing_along * 0.95
	var hidden: Transform3D = Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	var distance: float = float(row) * tuning.arrow_spacing_along
	for column: int in _columns:
		var index: int = row * _columns + column
		var offset: float = (float(column) + 0.5) * tuning.arrow_spacing_across
		var water: FlowSample = flow.sample_course(distance, offset)
		var speed: float = water.velocity.length()
		if water.depth <= 0.0 or speed < 0.001:
			multimesh.set_instance_transform(index, hidden)
			continue
		var direction: Vector3 = water.velocity / speed
		var right: Vector3 = direction.cross(Vector3.UP).normalized()
		var up: Vector3 = right.cross(direction)
		var arrow_length: float = minf(speed * tuning.arrow_length_per_speed, longest)
		var arrow_width: float = minf(tuning.arrow_width, arrow_length)
		var origin: Vector3 = street.to_world(distance, offset)
		origin.y = water.surface_y + LIFT
		multimesh.set_instance_transform(
			index,
			Transform3D(Basis(right * arrow_width, up, -direction * arrow_length), origin),
		)
		multimesh.set_instance_color(index, _speed_color(speed / top_speed))


func _speed_color(fraction: float) -> Color:
	if fraction < 0.5:
		return SLOW_COLOR.lerp(MID_COLOR, fraction * 2.0)
	return MID_COLOR.lerp(FAST_COLOR, clampf(fraction * 2.0 - 1.0, 0.0, 1.0))


## A flat arrow one unit long and one unit wide, lying on the ground and
## pointing along -Z, centred on its own middle.
func _build_arrow_mesh() -> ArrayMesh:
	var outline: PackedVector3Array = PackedVector3Array([
		# Shaft.
		Vector3(-0.18, 0.0, 0.5), Vector3(-0.18, 0.0, -0.05), Vector3(0.18, 0.0, -0.05),
		Vector3(-0.18, 0.0, 0.5), Vector3(0.18, 0.0, -0.05), Vector3(0.18, 0.0, 0.5),
		# Head.
		Vector3(-0.5, 0.0, -0.05), Vector3(0.0, 0.0, -0.5), Vector3(0.5, 0.0, -0.05),
	])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = outline
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	return mesh
