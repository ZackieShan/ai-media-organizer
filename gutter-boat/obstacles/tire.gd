class_name Tire
extends FlowObstacle
## The tire of a parked car, standing in the gutter a little way out from the
## curb. It is simply in the way: the water piles up against it and squeezes
## through the gap between tire and curb.

const SIDES: int = 28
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
	return tuning.tire_radius


func reach_downstream() -> float:
	return tuning.tire_radius


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	if offset < tuning.tire_gap or offset > tuning.tire_gap + tuning.tire_width:
		return
	# The part of the tyre that stands in the water.
	var patch: float = tuning.tire_radius * 0.6
	cell.rise += 0.3 * (1.0 - smoothstep(patch * 0.7, patch, absf(along)))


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
