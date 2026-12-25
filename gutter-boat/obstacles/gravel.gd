class_name Gravel
extends FlowObstacle
## A bar of gravel washed into the gutter. The water chatters over it white
## and fast. In a storm a boat rattles across. When the gutter runs thin the
## stones stand clear of the water and a boat grounds on them, until a wave
## or a poke lifts it over.

const STONE_COLORS: Array[Color] = [
	Color(0.62, 0.58, 0.55), Color(0.45, 0.43, 0.46), Color(0.72, 0.66, 0.56),
	Color(0.36, 0.35, 0.38), Color(0.8, 0.77, 0.72),
]

@onready var _collision: CollisionShape3D = $Body/Collision
@onready var _stones: MultiMeshInstance3D = $Stones


func _ready() -> void:
	var half: float = tuning.gravel_length * 0.5
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(bed_patch(
		PackedFloat32Array([-half, -half + 0.2, half - 0.2, half]),
		PackedFloat32Array([0.0, tuning.gravel_height, tuning.gravel_height, 0.0]),
		PackedFloat32Array([0.01, tuning.channel_offset, tuning.pan_width, tuning.pan_width + 0.3]),
	))
	_collision.shape = shape
	_scatter_stones()


func distance() -> float:
	return tuning.gravel_distance


func reach_upstream() -> float:
	return tuning.gravel_length * 0.5 + 0.4


func reach_downstream() -> float:
	return tuning.gravel_length * 0.5 + 0.8


func shape_flow(along: float, _offset: float, cell: FlowCell) -> void:
	var on_bar: float = bump(along, 0.0, tuning.gravel_length * 0.5 + 0.3)
	cell.speed_scale *= lerpf(1.0, tuning.gravel_speed, on_bar)
	cell.roughness += tuning.gravel_roughness * bump(along, 0.2, tuning.gravel_length * 0.5 + 0.5)


func _scatter_stones() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 31
	var stone: BoxMesh = BoxMesh.new()
	stone.size = Vector3.ONE
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.8
	stone.material = material
	var stones: MultiMesh = MultiMesh.new()
	stones.transform_format = MultiMesh.TRANSFORM_3D
	stones.use_colors = true
	stones.mesh = stone
	stones.instance_count = tuning.gravel_stones
	var half: float = tuning.gravel_length * 0.5
	for index: int in tuning.gravel_stones:
		# Thickest in the middle of the bar, thinning out at both ends.
		var along: float = (random.randf() + random.randf() - 1.0) * half
		var offset: float = random.randf_range(0.02, tuning.pan_width + 0.25)
		var size: Vector3 = Vector3(
			random.randf_range(0.012, 0.04), random.randf_range(0.01, 0.026), random.randf_range(0.012, 0.04)
		)
		var buried: float = tuning.gravel_height * (1.0 - absf(along) / half) + size.y * 0.25
		var at: Vector3 = street.to_world(distance() + along, offset, street.profile_height(offset) + buried)
		var turn: Basis = Basis.from_euler(Vector3(
			random.randf_range(-0.5, 0.5), random.randf_range(0.0, TAU), random.randf_range(-0.5, 0.5)
		))
		stones.set_instance_transform(index, Transform3D(turn.scaled_local(size), at))
		stones.set_instance_color(index, STONE_COLORS[index % STONE_COLORS.size()].srgb_to_linear())
	_stones.top_level = true
	_stones.global_transform = Transform3D.IDENTITY
	_stones.multimesh = stones
