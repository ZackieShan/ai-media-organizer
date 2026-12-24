class_name FloatingBody
extends RigidBody3D
## A rigid body that floats on the flow field. The base for every boat.
##
## The hull has a handful of float points. On each physics tick every point
## asks the flow field what the water is doing right there, gets lifted by
## how deep it sits, and gets dragged toward the current's velocity. Because
## each point feels its own patch of water, the hull bobs, tips and turns by
## itself.
##
## A material that soaks (paper) also carries sogginess, from 0 to 1. It
## climbs while the hull is wet, climbs faster in rough water and faster
## still when water comes over the sides, and takes away lift until the hull
## goes under.

## The hull can no longer float.
signal sank
## The hull has run aground and stopped.
signal stranded

@export var tuning: Tuning
@export var flow: FlowField
## Which material in the tuning resource this body is made of.
@export var material_id: StringName = &"test_block"
## Float points in the body's own space. Spread them to the hull's corners.
@export var float_points: PackedVector3Array = PackedVector3Array()
## How far under water a float point is when it gives its full lift.
## For a boat this is the height of the hull's sides.
@export_range(0.005, 1.0, 0.005, "suffix:m") var float_depth: float = 0.05

var material: BoatMaterial = null
## How waterlogged the hull is, from 0 (dry) to 1 (soaked through).
var sogginess: float = 0.0
## How much of the hull is under water, from 0 (dry) to 1 (all float points fully under).
var wet_fraction: float = 0.0
## How much water is coming over the sides, from 0 (none) to 1 (every float point swamped).
var swamped: float = 0.0
## How rough the water around the hull is, from 0 (flat) to 1 (waves as tall as its sides).
var splashed: float = 0.0
## Where the body is on the course: x is distance along the gutter, y is offset from the curb.
var course: Vector2 = Vector2.ZERO
## Water depth under the middle of the body.
var water_depth: float = 0.0
## True once the run is over for this body (sunk, stranded or down the drain).
var finished: bool = false

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _sinking_for: float = 0.0
var _aground_for: float = 0.0


func _ready() -> void:
	material = tuning.get(material_id) as BoatMaterial
	mass = material.weight
	can_sleep = false
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.DOWN * material.stability * tuning.stability_keel * float_depth
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = tuning.air_spin_damping


func _physics_process(delta: float) -> void:
	var count: int = float_points.size()
	if count == 0:
		return
	var body_transform: Transform3D = global_transform
	var mass_center: Vector3 = body_transform * center_of_mass
	var share: float = mass / float(count)
	var full_lift: float = share * _gravity * buoyancy_now()

	var submerged_total: float = 0.0
	var swamped_total: float = 0.0
	var wave_total: float = 0.0
	for local_point: Vector3 in float_points:
		var point: Vector3 = body_transform * local_point
		var water: FlowSample = flow.sample(point)
		var under: float = (water.surface_y - point.y) / float_depth
		var submerged: float = clampf(under, 0.0, 1.0)
		if submerged <= 0.0 or water.depth <= 0.0:
			continue
		submerged_total += submerged
		wave_total += water.wave_height
		# Water above the top of the hull's side is coming aboard.
		swamped_total += clampf((under - 1.0) * 2.0, 0.0, 1.0)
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
	swamped = swamped_total / float(count)
	splashed = clampf(wave_total / float(count) / float_depth, 0.0, 1.0)
	if body_transform.basis.y.y < 0.0 and wet_fraction > 0.0:
		# Upside down in the water counts as fully swamped.
		swamped = 1.0
	angular_damp = lerpf(
		tuning.air_spin_damping,
		tuning.water_spin_damping + material.stability * tuning.stability_spin_damping,
		wet_fraction,
	)

	var middle: FlowSample = flow.sample(body_transform.origin)
	course = Vector2(middle.distance, middle.offset)
	water_depth = middle.depth

	_soak(delta)
	_watch_for_the_end(delta)


## Takes the body out of the water's hands and slides it into the storm drain.
func go_down_drain(into: Vector3) -> void:
	finished = true
	freeze = true
	collision_layer = 0
	collision_mask = 0
	set_physics_process(false)
	var slide: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	slide.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	slide.tween_property(self, ^"global_position", into, tuning.drain_swallow_time)
	slide.tween_callback(hide)


## Lift when fully under water, as a multiple of the body's weight, after sogginess.
func buoyancy_now() -> float:
	return material.buoyancy * lerpf(1.0, tuning.soggy_lift, sogginess)


func _soak(delta: float) -> void:
	if material.soak_rate <= 0.0 or wet_fraction <= 0.0:
		return
	var rate: float = material.soak_rate * (
		1.0 + tuning.splash_soak_boost * splashed + tuning.swamp_soak_boost * swamped
	)
	sogginess = minf(sogginess + rate * delta, 1.0)


func _watch_for_the_end(delta: float) -> void:
	if finished:
		return
	# Sunk: too soggy to float, for long enough that it is not just a dunking.
	_sinking_for = _sinking_for + delta if buoyancy_now() < 1.0 else 0.0
	if _sinking_for >= tuning.sink_delay:
		finished = true
		sank.emit()
		return
	# Stranded: the ground, not the water, is carrying the hull, and it has stopped.
	var carried_by_water: float = wet_fraction * buoyancy_now()
	var aground: bool = carried_by_water < tuning.aground_share
	var stopped: bool = linear_velocity.length() < tuning.strand_speed
	_aground_for = _aground_for + delta if aground and stopped else 0.0
	if _aground_for >= tuning.strand_delay:
		finished = true
		stranded.emit()
