class_name BurstMain
extends FlowObstacle
## A burst water main out in the road. The pipe under the asphalt has let
## go, the road has heaved up and cracked over it, and water wells out of
## the break whatever the weather. It runs down the camber into the gutter
## as a wide shallow sheet, coming at the boat from the road side.

const ASPHALT: Color = Color(0.12, 0.12, 0.14)
const WATER: Color = Color(0.8, 0.92, 0.97, 0.7)
const SLABS: int = 7

var _dome: MeshInstance3D = null
var _age: float = 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ground: float = street.profile_height(tuning.main_offset)
	global_transform = Transform3D(
		Basis.looking_at(-street.tangent_at(distance()), Vector3.UP),
		street.to_world(distance(), tuning.main_offset, ground),
	)
	var road: StandardMaterial3D = StandardMaterial3D.new()
	road.albedo_color = ASPHALT
	road.roughness = 0.9
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 9
	# Broken slabs of road, tipped up round the break.
	for index: int in SLABS:
		var angle: float = TAU * float(index) / float(SLABS) + random.randf_range(-0.2, 0.2)
		var out: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var slab: BoxMesh = BoxMesh.new()
		slab.size = Vector3(random.randf_range(0.1, 0.16), 0.03, random.randf_range(0.09, 0.14))
		slab.material = road
		var piece: MeshInstance3D = MeshInstance3D.new()
		piece.mesh = slab
		var tipped: Basis = Basis(Vector3.UP, -angle) * Basis(Vector3.BACK, random.randf_range(0.2, 0.5))
		piece.transform = Transform3D(tipped, out * tuning.main_radius * 0.8 + Vector3.UP * 0.012)
		add_child(piece)
	var swell: SphereMesh = SphereMesh.new()
	swell.radius = tuning.main_radius * 0.55
	swell.height = 0.07
	swell.is_hemisphere = true
	swell.radial_segments = 16
	swell.rings = 6
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = WATER
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.roughness = 0.05
	swell.material = look
	_dome = MeshInstance3D.new()
	_dome.mesh = swell
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dome)


func _process(delta: float) -> void:
	# The water wells and shudders.
	_age += delta
	var throb: float = 1.0 + 0.18 * sin(_age * 9.0) + 0.1 * sin(_age * 23.0)
	_dome.scale = Vector3(1.0 + 0.05 * sin(_age * 13.0), throb, 1.0 + 0.05 * cos(_age * 11.0))


func distance() -> float:
	return tuning.main_distance


func reach_upstream() -> float:
	return tuning.main_radius * 1.6


func reach_downstream() -> float:
	return tuning.main_radius * 1.6


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	var side: float = offset - tuning.main_offset
	var from_middle: float = sqrt(along * along + side * side) / tuning.main_radius
	if from_middle >= 1.5:
		return
	# The road is heaved up in a ring round the break and broken rough.
	cell.rise += tuning.main_heave * bump(from_middle, 0.85, 0.6) * (0.6 + 0.8 * grit(along, offset))
	cell.roughness = maxf(cell.roughness, 0.05)
	if from_middle < 0.5:
		var mouth: float = PI * tuning.main_radius * tuning.main_radius * 0.25
		cell.source += tuning.main_flow * 0.001 / mouth
		if from_middle > 0.01:
			cell.push += Vector2(along, side).normalized() * 0.4
