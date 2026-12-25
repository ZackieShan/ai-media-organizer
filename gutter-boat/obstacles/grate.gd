class_name Grate
extends FlowObstacle
## A broken drain grate in the gutter bed. Water that runs over it goes down
## it, so the current bends toward it from every side and whatever is
## floating nearby is drawn in. Downstream the gutter runs thinner.

const IRON: Color = Color(0.08, 0.07, 0.1)

@onready var _grate: MeshInstance3D = $Grate


func _ready() -> void:
	var ground: float = street.profile_height(tuning.grate_offset)
	global_transform = Transform3D(
		Basis.IDENTITY, street.to_world(distance(), tuning.grate_offset, ground + 0.003)
	)
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = tuning.grate_radius
	disc.bottom_radius = tuning.grate_radius
	disc.height = 0.004
	disc.radial_segments = 20
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = IRON
	look.roughness = 0.5
	disc.material = look
	_grate.mesh = disc
	# Lie along the slope of the gutter pan.
	_grate.basis = Basis.looking_at(-street.tangent_at(distance()), Vector3.UP).rotated(
		street.tangent_at(distance()), -atan(tuning.pan_slope)
	)


func distance() -> float:
	return tuning.grate_distance


func reach_upstream() -> float:
	return tuning.grate_radius + 0.05


func reach_downstream() -> float:
	return tuning.grate_radius + 0.05


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	var side: float = offset - tuning.grate_offset
	var from_middle: float = sqrt(along * along + side * side) / tuning.grate_radius
	if from_middle >= 1.0:
		return
	cell.drain += tuning.grate_drain * (1.0 - from_middle * from_middle)
