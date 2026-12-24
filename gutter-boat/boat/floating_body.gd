class_name FloatingBody
extends RigidBody3D
## A rigid body that floats on the flow field. The base for every boat.
##
## The hull has a handful of float points. On each physics tick every point
## asks the flow field what the water is doing right there, gets lifted by
## how deep it sits, and gets dragged toward the current's velocity. Because
## each point feels its own patch of water, the hull bobs, tips and turns by
## itself.

@export var tuning: Tuning
@export var flow: FlowField
@export var material: BoatMaterial
## Float points in the body's own space. Spread them to the hull's corners.
@export var float_points: PackedVector3Array = PackedVector3Array()
## How far under water a float point is when it gives its full lift.
@export_range(0.005, 1.0, 0.005, "suffix:m") var float_depth: float = 0.05

## How much of the hull is under water, from 0 (dry) to 1 (all float points fully under).
var wet_fraction: float = 0.0
## Where the body is on the course: x is distance along the gutter, y is offset from the curb.
var course: Vector2 = Vector2.ZERO
## Water depth under the middle of the body.
var water_depth: float = 0.0

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	mass = material.weight
	can_sleep = false
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.DOWN * material.stability * tuning.stability_keel * float_depth
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = tuning.air_spin_damping


func _physics_process(_delta: float) -> void:
	var count: int = float_points.size()
	if count == 0:
		return
	var body_transform: Transform3D = global_transform
	var mass_center: Vector3 = body_transform * center_of_mass
	var share: float = mass / float(count)
	var full_lift: float = share * _gravity * material.buoyancy

	var submerged_total: float = 0.0
	for local_point: Vector3 in float_points:
		var point: Vector3 = body_transform * local_point
		var water: FlowSample = flow.sample(point)
		var submerged: float = clampf((water.surface_y - point.y) / float_depth, 0.0, 1.0)
		if submerged <= 0.0 or water.depth <= 0.0:
			continue
		submerged_total += submerged
		var point_velocity: Vector3 = linear_velocity + angular_velocity.cross(point - mass_center)
		var slip: Vector3 = water.velocity - point_velocity
		var arm: Vector3 = point - body_transform.origin
		# Lift and bobbing drag push straight up through the float point.
		var vertical: float = full_lift * submerged
		vertical += slip.y * tuning.water_drag_vertical * share * submerged
		apply_force(Vector3.UP * vertical, arm)
		# The current's drag is applied part way up toward the centre of mass,
		# so it turns the hull freely but only tips it as much as tuning allows.
		var push: Vector3 = Vector3(slip.x, 0.0, slip.z) * tuning.water_drag_horizontal * share * submerged
		arm.y = lerpf(mass_center.y, point.y, tuning.drag_tipping) - body_transform.origin.y
		apply_force(push, arm)

	wet_fraction = submerged_total / float(count)
	angular_damp = lerpf(
		tuning.air_spin_damping,
		tuning.water_spin_damping + material.stability * tuning.stability_spin_damping,
		wet_fraction,
	)

	var middle: FlowSample = flow.sample(body_transform.origin)
	course = Vector2(middle.distance, middle.offset)
	water_depth = middle.depth
