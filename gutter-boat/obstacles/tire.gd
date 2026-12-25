class_name Tire
extends FlowObstacle
## The tire of a parked car, standing in the gutter a little way out from the
## curb. It is simply in the way: the water piles up against it and squeezes
## through the gap between tire and curb.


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
	# The tyre is modelled in Blender one unit across each way.
	_mesh.mesh = Props.mesh(&"old_tire")
	_mesh.scale = Vector3(tuning.tire_width, tuning.tire_radius, tuning.tire_radius)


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
