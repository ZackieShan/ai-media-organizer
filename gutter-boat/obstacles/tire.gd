class_name Tire
extends FlowObstacle
## The tire of a parked car, standing in the gutter a little way out from the
## curb. It blocks part of the channel, so the water squeezes through the gap
## between tire and curb as a fast, rough chute.

const SIDES: int = 10
const RUBBER: Color = Color(0.13, 0.12, 0.15)
const HUBCAP: Color = Color(0.72, 0.72, 0.76)

@onready var _mesh: MeshInstance3D = $Mesh
@onready var _collision: CollisionShape3D = $Body/Collision


func _ready() -> void:
	var along: Vector3 = street.tangent_at(distance())
	var across: Vector3 = street.road_dir_at(distance())
	var middle_offset: float = tuning.tire_gap + tuning.tire_width * 0.5
	var ground: float = street.profile_height(middle_offset)
	var middle: Vector3 = street.to_world(distance(), middle_offset, ground + tuning.tire_radius)
	# Local X runs across the gutter, which is the wheel's axle.
	global_transform = Transform3D(Basis(across, Vector3.UP, -along), middle)

	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = tuning.tire_radius
	shape.height = tuning.tire_width
	_collision.shape = shape
	# A cylinder stands along Y, so lay it over onto the axle.
	_collision.rotation = Vector3(0.0, 0.0, PI * 0.5)
	_mesh.mesh = _build_mesh()


func distance() -> float:
	return tuning.tire_distance


func reach_upstream() -> float:
	return 1.6


func reach_downstream() -> float:
	return tuning.tire_chute_length + 1.0


func shape_flow(along: float, offset: float, cell: FlowCell) -> void:
	var near_edge: float = tuning.tire_gap
	var far_edge: float = tuning.tire_gap + tuning.tire_width
	var patch: float = tuning.tire_radius * 0.6
	if offset < near_edge:
		# The chute between curb and tire: fast, a little drawn down, rough below.
		var squeeze: float = bump(along, 0.1, tuning.tire_chute_length)
		cell.speed_scale *= lerpf(1.0, tuning.tire_chute_speed, squeeze)
		cell.depth_scale *= lerpf(1.0, 0.88, squeeze)
		cell.roughness += tuning.tire_roughness * bump(along, tuning.tire_chute_length * 0.5, tuning.tire_chute_length * 0.6)
	elif offset <= far_edge:
		# Under the tire itself nothing moves, and a slack eddy trails behind it.
		var blocked: float = bump(along, 0.0, patch)
		var eddy: float = ramp(along, 0.0, patch) * (1.0 - ramp(along, patch, patch + 0.9))
		cell.speed_scale *= lerpf(1.0, 0.0, maxf(blocked, eddy * 0.8))
	else:
		# Outside the tire the shallow water slips by slowly.
		cell.speed_scale *= lerpf(1.0, 0.6, bump(along, 0.0, 0.8))
	if offset >= near_edge and along < 0.0:
		# Water heading for the tire is turned in toward the gap.
		var funnel: float = ramp(along, -1.4, -0.1) * (1.0 - ramp(offset, far_edge, far_edge + 0.5))
		cell.side_push -= 0.5 * funnel * maxf(cell.speed_scale, 0.0)


## A flat-shaded wheel: a many-sided drum with a hubcap on the road side.
func _build_mesh() -> ArrayMesh:
	var radius: float = tuning.tire_radius
	var half: float = tuning.tire_width * 0.5
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in SIDES:
		var from: float = TAU * float(index) / float(SIDES)
		var to: float = TAU * float(index + 1) / float(SIDES)
		var a: Vector3 = Vector3(0.0, cos(from), sin(from)) * radius
		var b: Vector3 = Vector3(0.0, cos(to), sin(to)) * radius
		var left: Vector3 = Vector3(-half, 0.0, 0.0)
		var right: Vector3 = Vector3(half, 0.0, 0.0)
		var tread: Vector3 = (a + b) * 0.5
		_add_triangle(surface, a + left, b + left, b + right, tread, RUBBER)
		_add_triangle(surface, a + left, b + right, a + right, tread, RUBBER)
		_add_triangle(surface, left, a + left, b + left, left, RUBBER)
		_add_triangle(surface, right, a + right, b + right, right, RUBBER)
		# Hubcap, standing just proud of the road-side face.
		var cap: Vector3 = Vector3(half + 0.006, 0.0, 0.0)
		_add_triangle(surface, cap, a * 0.55 + cap, b * 0.55 + cap, right, HUBCAP)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	material.metallic_specular = 0.0
	surface.set_material(material)
	return surface.commit()


## Adds one flat-shaded triangle whose front faces [param facing].
func _add_triangle(
	surface: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, facing: Vector3, color: Color
) -> void:
	var normal: Vector3 = (p2 - p0).cross(p1 - p0).normalized()
	if normal.dot(facing) < 0.0:
		var swap: Vector3 = p1
		p1 = p2
		p2 = swap
		normal = -normal
	for point: Vector3 in [p0, p1, p2]:
		surface.set_color(color)
		surface.set_normal(normal)
		surface.add_vertex(point)
