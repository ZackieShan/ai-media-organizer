class_name FloatingBody
extends RigidBody3D
## A rigid body that floats on the flow field, in real units. The base for
## every boat and every piece of junk.
##
## The hull is split into a handful of float points, each standing for an
## equal share of the hull's volume. On each physics tick every point asks
## the flow field what the water is doing right there. It is lifted by the
## weight of the water its share of the hull pushes aside (Archimedes), and
## dragged toward the current by the square of the speed it is slipping
## through the water at. Because each point feels its own patch of water,
## the hull bobs, tips and turns by itself, and how deep it rides comes from
## nothing but its weight and its size.
##
## The water's lift is square to its surface, not straight up, so a hull on
## a sloping surface is pushed downhill: down the face of a wave, off the
## crest of a surge, into the trough below a fall.
##
## A long thin piece of hull (a stick) slips easily end on and is caught
## hard broadside, so which way a boat's sticks lie decides how it tracks,
## how it turns and how hard the water can knock it.
##
## Whatever the water does to the hull, the hull does back to the water
## (see FlowField.press), so water backs up behind a jam.
##
## The only other thing that moves a hull is air: wind and the kid's breath
## push on what it shows above the water.
##
## A material that soaks (paper) also carries sogginess, from 0 to 1. It
## climbs while the hull is wet, faster in rough water and faster still when
## water comes over the sides. A soggy hull grows heavier and holds less and
## less water out, until it goes under.

## Everything afloat joins this group.
const GROUP: StringName = &"floating"

## The hull can no longer float.
signal sank
## The hull has run aground and stopped.
signal stranded

@export var tuning: Tuning
@export var flow: FlowField
## Which material in the tuning resource this body is made of.
@export var material_id: StringName = &"test_block"
## Float points in the body's own space, each at the middle of its share of the hull.
@export var float_points: PackedVector3Array = PackedVector3Array()
## How tall each float point's share of the hull is. For a boat this is the
## height of its sides, for a solid thing its thickness.
@export_range(0.002, 1.0, 0.001, "suffix:m") var float_depth: float = 0.05
## Volume of water the hull pushes aside when it is pushed right under: for an
## open boat everything below its rim, for a solid thing all of it.
@export_range(0.0, 1.0, 0.000001, "suffix:m³") var volume: float = 0.0005

## Area the hull shows to the wind, side on. 0 works it out from the volume.
@export_range(0.0, 1.0, 0.0001, "suffix:m²") var windage: float = 0.0

## For a hull made of unlike pieces: the area seen from above, and the
## height, of each float point's own share. Leave both empty for a hull that
## is all of a piece, and every point gets an equal share.
var point_footprints: PackedFloat32Array = PackedFloat32Array()
var point_depths: PackedFloat32Array = PackedFloat32Array()
## For a hull made of long thin pieces: which way each float point's piece
## lies (a unit vector in the body's own space), how much of its length
## this point stands for, and how wide it is end on. Leave empty for a
## hull that is as easy to push one way as another.
var point_axes: PackedVector3Array = PackedVector3Array()
var point_lengths: PackedFloat32Array = PackedFloat32Array()
var point_widths: PackedFloat32Array = PackedFloat32Array()
## True for the boat the player launched, so the water never leaves it out.
var presses_first: bool = false
## How far under each float point is, as a share of its own height. Above 1
## the water is over the top of it. Filled in every tick.
var point_wet: PackedFloat32Array = PackedFloat32Array()
## Height of the water where the body is, in the world. Far below when it is on dry ground.
var water_level: float = -1000.0
## How fast the water is tearing past each float point, in metres a second. Filled in every tick.
var point_slip: PackedFloat32Array = PackedFloat32Array()

var material: BoatMaterial = null
## How waterlogged the hull is, from 0 (dry) to 1 (soaked through).
var sogginess: float = 0.0
## How much of the hull is under water, from 0 (dry) to 1 (right under).
var wet_fraction: float = 0.0
## How much water is coming over the sides, from 0 (none) to 1 (every float point swamped).
var swamped: float = 0.0
## How rough the water around the hull is, from 0 (flat) to 1 (waves as tall as its sides).
var splashed: float = 0.0
## How much of the hull is under a stream of falling water, from 0 to 1.
var pelted: float = 0.0
## How deep the hull is sitting in the water at its deepest float point.
var draft: float = 0.0
## Share of the hull's weight the water is carrying. 1 is floating free.
var carried: float = 0.0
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
	add_to_group(GROUP)
	if material == null:
		material = tuning.get(material_id) as BoatMaterial
	if windage <= 0.0:
		windage = pow(volume, 2.0 / 3.0) * 0.5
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
	# Each point's share of the hull, seen from above, and the lift it gains
	# for every metre deeper it sits.
	var own_shares: bool = point_footprints.size() == count and point_depths.size() == count
	var shaped: bool = point_axes.size() == count and point_lengths.size() == count and point_widths.size() == count
	var footprint: float = 0.0 if own_shares else dry_volume() / float(count) / float_depth
	var depth: float = float_depth
	point_wet.resize(count)
	point_slip.resize(count)

	var submerged_total: float = 0.0
	var swamped_total: float = 0.0
	var wave_total: float = 0.0
	var lift_total: float = 0.0
	var pelted_total: float = 0.0
	draft = 0.0
	point_slip.fill(0.0)
	var level: float = 0.0
	var level_points: int = 0
	for index: int in count:
		var point: Vector3 = body_transform * float_points[index]
		var water: FlowSample = flow.sample(point)
		if water.depth > 0.0005:
			level += water.surface_y
			level_points += 1
		if own_shares:
			footprint = point_footprints[index]
			depth = point_depths[index]
		# How much of this point's share of the hull is below the surface.
		var immersed: float = water.surface_y - (point.y - depth * 0.5)
		point_wet[index] = maxf(immersed / depth, 0.0) if water.depth > 0.0 else 0.0
		var point_velocity: Vector3 = linear_velocity + angular_velocity.cross(point - mass_center)
		var arm: Vector3 = point - body_transform.origin
		# Water landing on this bit of hull from a hydrant, a pipe or a hose.
		var pelted: float = 0.0
		for fall: Fall in flow.falls:
			var hit: float = fall.hit(water.distance, water.offset)
			if hit <= 0.0:
				continue
			# The stream carries the hull off with it, as hard as the water
			# landing on its share of the hull can push.
			var catch: float = tuning.water_density * fall.flux() * footprint * hit * tuning.fall_force / share
			apply_force((fall.velocity - point_velocity) * share * catch / (1.0 + catch * delta), arm)
			pelted = maxf(pelted, hit)
			point_slip[index] = maxf(point_slip[index], fall.velocity.length() * hit)
		pelted_total += pelted
		var beaten: float = point_slip[index] if pelted > 0.0 else 0.0
		point_slip[index] = beaten
		if immersed <= 0.0 or water.depth <= 0.0:
			continue
		# The lift it gains for every metre deeper it sits. A step this long
		# cannot follow a spring stiffer than this without shaking.
		var stiffness: float = minf(tuning.water_density * _gravity * footprint, share / (delta * delta))
		var heave: float = tuning.water_density * footprint * tuning.heave_damping
		var fraction: float = minf(immersed / depth, 1.0)
		draft = maxf(draft, minf(immersed, depth))
		submerged_total += fraction
		wave_total += water.wave_height
		# Water above the top of the hull's side is coming aboard.
		swamped_total += clampf((immersed / depth - 1.0) * 2.0, 0.0, 1.0)
		var slip: Vector3 = water.velocity - point_velocity

		# Archimedes: the weight of the water pushed aside, straight up.
		var lift: float = stiffness * fraction * depth
		lift_total += lift
		# Bobbing is damped by the water. Worked out so that even a very
		# light hull cannot be thrown back the other way in one step.
		var damping: float = heave * fraction
		var vertical: float = lift + slip.y * damping / (1.0 + damping * delta / share)
		apply_force(Vector3.UP * vertical, arm)
		# The lift is square to the surface, so on a slope part of it is sideways.
		var downhill: Vector3 = -water.slope * lift * tuning.surface_slope_push
		apply_force(downhill, arm)

		# Drag toward the current. It grows with the square of the slip, as
		# drag does, plus a little that keeps a slow hull from coasting for
		# ever. A hull's whole bottom is wet long before it is deep.
		var flat: Vector3 = Vector3(slip.x, 0.0, slip.z)
		var slipping: float = flat.length()
		point_slip[index] = maxf(slipping, beaten)
		var wet: float = minf(fraction * tuning.wet_bottom_share, 1.0)
		var rate: float = tuning.water_density * footprint * wet * (
			0.5 * tuning.water_drag * flat.length() + tuning.water_drag_slow
		) / share
		var push: Vector3 = flat * share * rate / (1.0 + rate * delta)
		if shaped:
			# The water also has to get round the piece. Broadside it meets
			# the whole length of it, end on only its end.
			var lying: Vector3 = body_transform.basis * point_axes[index]
			lying.y = 0.0
			lying = lying.normalized()
			var end_on: Vector3 = lying * flat.dot(lying)
			var broadside: Vector3 = flat - end_on
			var under: float = minf(immersed, depth)
			var blunt: float = 0.5 * tuning.water_density * under / share
			var side_rate: float = blunt * tuning.form_drag * point_lengths[index] * broadside.length()
			var end_rate: float = blunt * tuning.form_drag_end_on * point_widths[index] * end_on.length()
			push += broadside * share * side_rate / (1.0 + (rate + side_rate) * delta)
			push += end_on * share * end_rate / (1.0 + (rate + end_rate) * delta)
		# Spread lift as pressure and drag as a relaxation toward hull
		# speed. The integral of (1 - r²)² over the ellipse is pi*a*b/3.
		if tuning.hold_back > 0.0:
			var reach: float = sqrt(footprint / PI) * 1.5
			var patch: Vector2 = Vector2(maxf(reach, FlowField.CELL_ALONG * 1.5), maxf(reach, FlowField.CELL_ACROSS * 1.5))
			var column_mass := tuning.water_density * PI * patch.x * patch.y / 3.0
			var hold := push.length() / (column_mass * maxf(slipping, 0.001))
			var head := lift / (column_mass * maxf(_gravity, 0.001))
			# A hull sitting on the bed lets no water under it. The more of
			# the water's depth it fills, the more it is a dam.
			var filled: float = clampf(minf(immersed, depth) / maxf(water.depth, 0.001), 0.0, 1.0)
			var jam: float = smoothstep(tuning.jam_from, 1.0, filled)
			flow.press(water, patch, point_velocity, hold + tuning.jam_hold * jam, presses_first, jam > 0.0, head)
		# Applied part way up toward the centre of mass, so it turns the hull
		# freely but only tips it as much as tuning allows.
		arm.y = lerpf(mass_center.y, point.y, tuning.drag_tipping) - body_transform.origin.y
		apply_force(push, arm)

	_blow(delta, body_transform)

	water_level = level / float(level_points) if level_points > 0 else -1000.0
	wet_fraction = submerged_total / float(count)
	pelted = pelted_total / float(count)
	swamped = clampf(swamped_total / float(count) + pelted * tuning.fall_drench, 0.0, 1.0)
	splashed = clampf(wave_total / float(count) / float_depth + pelted, 0.0, 1.0)
	carried = lift_total / (mass * _gravity)
	if body_transform.basis.y.y < 0.0 and wet_fraction > 0.0:
		# Upside down in the water counts as fully swamped.
		swamped = 1.0
	angular_damp = lerpf(
		tuning.air_spin_damping,
		tuning.water_spin_damping + material.stability * tuning.stability_spin_damping,
		minf(wet_fraction * tuning.wet_bottom_share, 1.0),
	)

	var middle: FlowSample = flow.sample(body_transform.origin)
	course = Vector2(middle.distance, middle.offset)
	water_depth = middle.depth

	_soak(delta)
	_watch_for_the_end(delta)


## Moving air pushes on what stands above the water. Here the whole hull
## is treated as one lump, pushed a little above its middle so that a
## breath heels it over as well as moving it. A boat built of parts works
## it out part by part instead (BuiltBoat).
func _blow(delta: float, body_transform: Transform3D) -> void:
	var catches: Vector3 = body_transform.origin + Vector3.UP * float_depth * 0.5
	var air: Vector3 = flow.air_velocity(catches)
	var gust: Vector3 = air - Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var blow: float = 0.5 * tuning.air_density * tuning.air_drag * windage * gust.length() / mass
	apply_force(
		gust * mass * blow / (1.0 + blow * delta),
		body_transform.basis.y * float_depth * tuning.wind_heel,
	)


## Takes the body out of the water's hands and slides it into the storm drain.
## With [param then], it carries on from there: down into the catch basin
## and along it to the pipe, and only then is gone.
func go_down_drain(into: Vector3, then: PackedVector3Array = PackedVector3Array()) -> void:
	finished = true
	freeze = true
	collision_layer = 0
	collision_mask = 0
	set_physics_process(false)
	var slide: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	slide.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	slide.tween_property(self, ^"global_position", into, tuning.drain_swallow_time)
	if then.size() >= 2:
		# Over the lip and down, then carried off to the pipe, turning as it goes.
		slide.tween_property(self, ^"global_position", then[0], tuning.drain_fall_time)
		slide.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		slide.tween_property(self, ^"global_position", then[1], tuning.drain_drift_time)
		slide.parallel().tween_property(self, ^"rotation:y", rotation.y + 2.5, tuning.drain_drift_time)
	slide.tween_callback(hide)


## Volume of water the hull can still push aside. A soggy hull sags and
## lets water in, so it holds less and less out. What is left at the end is
## the lift of the soaked material itself.
func dry_volume() -> float:
	var own: float = material.buoyancy * material.weight / tuning.water_density
	return maxf(volume * (1.0 - sogginess), own)


## Most weight of water the hull could push aside right now, as a multiple of its own weight.
func reserve() -> float:
	return dry_volume() * tuning.water_density / mass


func _soak(delta: float) -> void:
	if material.soak_rate <= 0.0 or (wet_fraction <= 0.0 and pelted <= 0.0):
		return
	var rate: float = material.soak_rate * (
		1.0 + tuning.splash_soak_boost * splashed + tuning.swamp_soak_boost * swamped
	)
	sogginess = minf(sogginess + rate * delta, 1.0)
	# Wet paper weighs more than dry.
	var soaked: float = material.weight * (1.0 + tuning.soggy_weight_gain * sogginess)
	if absf(soaked - mass) > material.weight * 0.02:
		mass = soaked


## Puts a stranded body back in play, once something has set it afloat again.
func refloat() -> void:
	finished = false
	_aground_for = 0.0
	_sinking_for = 0.0


func _watch_for_the_end(delta: float) -> void:
	if finished:
		return
	# Sunk: it weighs more than all the water it can push aside, for long
	# enough that it is not just a dunking.
	_sinking_for = _sinking_for + delta if reserve() < 1.0 else 0.0
	if _sinking_for >= tuning.sink_delay:
		finished = true
		sank.emit()
		return
	# Stranded: the ground, not the water, is carrying the hull, and it has stopped.
	var aground: bool = carried < tuning.aground_share
	var stopped: bool = linear_velocity.length() < tuning.strand_speed
	_aground_for = _aground_for + delta if aground and stopped else 0.0
	if _aground_for >= tuning.strand_delay:
		finished = true
		stranded.emit()
