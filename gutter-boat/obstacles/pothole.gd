class_name Pothole
extends FlowObstacle
## A pothole in the gutter. The street breaks the hole into the ground
## (see [method Street.pit_depth]), and the water fills it: a slack pool
## that turns slowly, spills out over the low places in its rim and holds
## on to whatever drifts in. When the gutter runs dry it is the last
## puddle left. This adds what lies loose in it and round it, and tells
## the water how rough its floor is.

## Bits of the road itself, and of what is under it.
const STONE_COLORS: Array[Color] = [
	Color(0.5, 0.5, 0.52), Color(0.66, 0.64, 0.62), Color(0.42, 0.42, 0.45), Color(0.84, 0.81, 0.76),
	Color(0.6, 0.56, 0.5), Color(0.74, 0.68, 0.58),
]

@onready var _stones: MultiMeshInstance3D = $Stones


func _ready() -> void:
	_scatter_stones()


func distance() -> float:
	return tuning.pothole_distance


func reach_upstream() -> float:
	return tuning.pothole_length * 0.5 * Street.PIT_REACH


func reach_downstream() -> float:
	return tuning.pothole_length * 0.5 * Street.PIT_REACH


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	# Rubble on the floor of the hole drags on the water more than the road does.
	var sunk: float = street.pit_depth(distance() + along, offset)
	if sunk > 0.0:
		cell.roughness = lerpf(cell.roughness, tuning.pothole_manning, clampf(sunk / (tuning.pothole_depth * 0.4), 0.0, 1.0))


## Loose stones: most lie where the water leaves them, against the
## downstream wall of the hole and washed out over the rim beyond it.
func _scatter_stones() -> void:
	var count: int = tuning.pothole_gravel
	if count <= 0 or street == null:
		return
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(Vector2i(tuning.pothole_seed, roundi(tuning.pothole_distance * 10.0)))
	var stones: MultiMesh = MultiMesh.new()
	stones.transform_format = MultiMesh.TRANSFORM_3D
	stones.use_colors = true
	stones.mesh = Props.crowd(&"pebble", "stone")
	stones.instance_count = count
	var half_long: float = tuning.pothole_length * 0.5
	var half_wide: float = tuning.pothole_width * 0.5
	var placed: int = 0
	var tries: int = 0
	while placed < count and tries < count * 40:
		tries += 1
		# Somewhere in the pothole's patch of ground, leaning downstream.
		var along: float = (random.randf_range(-1.0, 1.0) * 0.75 + 0.3) * half_long * Street.PIT_REACH
		var across: float = random.randf_range(-1.0, 1.0) * half_wide * Street.PIT_REACH
		var at_distance: float = distance() + along
		var offset: float = tuning.pothole_offset + across
		if offset < 0.05:
			continue
		var from_edge: float = street.pit_from_edge(at_distance, offset)
		# Thick on the floor near the wall and on the rim, thin in the middle and far out.
		var chance: float = 0.12
		if from_edge < 1.0:
			chance = lerpf(0.25, 1.0, smoothstep(0.3, 0.85, from_edge))
		elif from_edge < 1.6:
			chance = lerpf(0.9, 0.05, (from_edge - 1.0) / 0.6)
		else:
			chance = 0.03
		if random.randf() > chance:
			continue
		var big: float = random.randf_range(0.006, 0.02) * (1.3 if from_edge < 1.0 else 1.0)
		var size: Vector3 = Vector3(big * random.randf_range(0.8, 1.5), big * random.randf_range(0.5, 0.9), big * random.randf_range(0.8, 1.5))
		var ground: float = street.profile_height(offset) - street.pit_depth(at_distance, offset)
		var at: Vector3 = street.to_world(at_distance, offset, ground + size.y * 0.3)
		var turn: Basis = Basis.from_euler(Vector3(
			random.randf_range(-0.5, 0.5), random.randf_range(0.0, TAU), random.randf_range(-0.5, 0.5)
		))
		stones.set_instance_transform(placed, Transform3D(turn.scaled_local(size), at))
		# The pebble has its own mottling. This is only a tint.
		stones.set_instance_color(placed, STONE_COLORS[random.randi() % STONE_COLORS.size()].srgb_to_linear())
		placed += 1
	stones.visible_instance_count = placed
	_stones.top_level = true
	_stones.global_transform = Transform3D.IDENTITY
	_stones.multimesh = stones
