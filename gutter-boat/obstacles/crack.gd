class_name Crack
extends FlowObstacle
## A crack where one slab of the gutter has heaved up against the next. The
## lip trips the water into a line of small standing waves, the broken
## concrete either side churns it, and the crack itself drinks a little of
## the flow. In a storm nobody notices. In a trickle it is the difference
## between floating and sitting on the concrete.

## Which entry of the tuning resource's crack distances this crack is.
@export var index: int = 0

@onready var _collision: CollisionShape3D = $Body/Collision
@onready var _mesh: MeshInstance3D = $Mesh


func _ready() -> void:
	var lip: float = tuning.crack_lip
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(bed_patch(
		PackedFloat32Array([-0.05, 0.0, 0.012]),
		PackedFloat32Array([0.0, lip, 0.0]),
		PackedFloat32Array([0.01, tuning.channel_offset, tuning.pan_width]),
	))
	_collision.shape = shape
	_mesh.top_level = true
	_mesh.global_transform = Transform3D.IDENTITY
	_mesh.mesh = _build_mesh()


func distance() -> float:
	if index < tuning.crack_distances.size():
		return tuning.crack_distances[index]
	return 0.0


func reach_upstream() -> float:
	return 0.35


func reach_downstream() -> float:
	return 0.35


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	if offset < 0.0 or offset > tuning.crack_reach:
		return
	# Broken, pitted concrete either side of the crack.
	var broken: float = bump(along, 0.0, 0.3)
	cell.rise += tuning.crack_pitting * broken * (grit(along, offset) - 0.5)
	cell.roughness = lerpf(cell.roughness, tuning.crack_manning, broken)
	if along >= -FlowField.CELL_ALONG * 2.0 and along < 0.0:
		# The upstream slab has heaved.
		cell.rise += tuning.crack_lip
	elif along >= 0.0 and along < FlowField.CELL_ALONG:
		# The crack itself.
		cell.rise -= tuning.crack_lip
		cell.drain += tuning.crack_drain


## A dark zigzag across the gutter and out into the road.
func _build_mesh() -> ArrayMesh:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 40 + index
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offset: float = 0.0
	var along: float = 0.0
	var width: float = 0.022
	while offset < tuning.crack_reach:
		var next_offset: float = offset + random.randf_range(0.08, 0.2)
		var next_along: float = clampf(along + random.randf_range(-0.07, 0.07), -0.1, 0.1)
		var next_width: float = random.randf_range(0.015, 0.045) * (1.0 - next_offset / (tuning.crack_reach + 0.3))
		var a: Vector3 = _bed_point(along - width, offset, 0.002)
		var b: Vector3 = _bed_point(along + width, offset, 0.002)
		var c: Vector3 = _bed_point(next_along + next_width, next_offset, 0.002)
		var d: Vector3 = _bed_point(next_along - next_width, next_offset, 0.002)
		for point: Vector3 in [a, c, b, a, d, c]:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(point)
		offset = next_offset
		along = next_along
		width = next_width
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.09, 0.08, 0.11)
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(material)
	return surface.commit()
