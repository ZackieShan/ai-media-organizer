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
var _since_refresh: float = 0.0


func _ready() -> void:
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
	_refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_since_refresh += delta
	if _since_refresh >= 1.0 / tuning.arrow_refresh_rate:
		_since_refresh = 0.0
		_refresh()


func _refresh() -> void:
	var street: Street = flow.street
	var rows: int = int(street.length / tuning.arrow_spacing_along) + 1
	var columns: int = int(tuning.arrow_reach / tuning.arrow_spacing_across)
	if rows != _rows or columns != _columns:
		_rows = rows
		_columns = columns
		multimesh.instance_count = rows * columns

	var top_speed: float = tuning.speed_downpour
	var longest: float = tuning.arrow_spacing_along * 0.95
	var hidden: Transform3D = Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for row: int in rows:
		var distance: float = float(row) * tuning.arrow_spacing_along
		for column: int in columns:
			var index: int = row * columns + column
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
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	return mesh
