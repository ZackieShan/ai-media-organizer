class_name Flutterer
extends RefCounted
## What moving air does to a thin light thing: a leaf on the water, a
## crisp packet, a feather. It is the same air the boats feel
## (FlowField.air_velocity: the wind, weaker near the ground and slack
## behind the curb, and the kid's breath), and it works on the thing as
## real forces on its body, so nothing here is a loop that plays.
##
## The thing is a flat plate. Air meeting it at an angle pushes square to
## it, harder the more it is tilted into the wind, and the push lands
## ahead of its middle, toward the edge the wind meets first. So a breath
## of wind under a curled edge lifts that edge, which tilts the plate
## further into the wind, which lifts it more: that is how a leaf flips,
## and how it gets off the water at all. The air leaves the edge in
## beats, faster the harder it blows, so the push swells and slackens and
## the plate trembles, rocks and twists. Water holds on to whatever lies
## on it by its skin, and a soaked leaf is limp and heavy, so wet things
## stay put in a wind that sends dry ones flying. Rain soaks a leaf where
## it lies, so by the time a storm is at its worst the old leaves are
## stuck down, and it is the fresh ones off the tree, and the crisp
## packets, which no rain can wet, that fly. Off the water the same
## push is what makes a leaf see-saw down and not drop like a stone.

## How long the plate is, front to back (the body's Z), and how wide (its X).
var length: float = 0.1
var width: float = 0.06
## How much of that rectangle is plate: a leaf is an oval.
var fill: float = 0.7
## How much of a dry leaf's curl it has: 1 for a leaf, 0 for a flat stiff card.
var curl: float = 1.0
## What bends where the water does not hold it: the leaf itself, as shown. May be null.
var edge: Node3D = null
## Where [member edge] sits when nothing blows on it.
var edge_rest: Transform3D = Transform3D.IDENTITY

## For the checks: how far the edge is lifted now, in radians, how many
## times the plate has left the water or the ground, how many times it
## has turned over, and how long it has been in the air.
var lifted: float = 0.0
var lift_offs: int = 0
var flips: int = 0
var flight: float = 0.0
## How hard the air is pressing where the plate is, in pascals.
var pressure: float = 0.0

var _beat: float = 0.0
var _was_up: bool = true
var _in_air: bool = false
var _air_for: float = 0.0


func _init(long: float = 0.1, wide: float = 0.06, curled: float = 1.0) -> void:
	length = long
	width = wide
	curl = curled


## One tick of air on [param body].
func step(body: FloatingBody, delta: float) -> void:
	var tuning: Tuning = body.tuning
	var turned: Basis = body.global_basis
	var normal: Vector3 = turned.y
	# Rain wets what can soak, wherever it lies: a leaf that has been out in a downpour is sodden.
	if body.material.soak_rate > 0.0 and body.sogginess < 1.0:
		body.sogginess = minf(body.sogginess + tuning.leaf_rain_soak * Storm.now * delta, 1.0)
	var limp: float = lerpf(1.0, tuning.leaf_curl_soaked, body.sogginess)
	# The wind is taken where the plate's curled edge stands up into it.
	var stands: float = maxf(length * curl * tuning.leaf_curl * limp * 0.5, 0.004)
	var air: Vector3 = _air(body, stands) - body.linear_velocity
	var speed: float = air.length()
	pressure = 0.5 * tuning.air_density * speed * speed
	_count(body, normal, delta)
	if speed < 0.05:
		_bend(body, Vector3.ZERO, 0.0, delta)
		return
	var toward: Vector3 = air / speed
	var area: float = length * width * fill
	var tilt: float = toward.dot(normal)
	# The curl lets the wind under whichever face is on top.
	var bite: float = tilt + (1.0 if normal.y >= 0.0 else -1.0) * curl * tuning.leaf_curl * limp
	_beat += TAU * tuning.flutter_beat * speed / maxf(length, 0.01) * delta
	var swell: float = 1.0 + tuning.flutter_depth * sin(_beat)
	var share: float = clampf(tuning.plate_push_slope * bite, -tuning.plate_push_most, tuning.plate_push_most)
	var push: Vector3 = normal * pressure * area * share * swell
	# The skin of the water holds down what lies on it.
	var wet: float = 0.0
	for index: int in body.point_wet.size():
		if body.point_wet[index] > 0.0:
			wet += 1.0
	wet /= maxf(float(body.point_wet.size()), 1.0)
	if wet > 0.0 and push.y > 0.0:
		# It only has to peel the edge the wind is under, not the whole rim at once.
		push.y = maxf(push.y - tuning.water_skin_hold * (length + width) * 0.5 * wet, 0.0)
	# The air gives way as the plate moves with it: worked out so that even
	# a feather cannot be thrown past the wind in one step.
	var rate: float = 0.5 * tuning.air_density * speed * area * absf(share) / body.mass
	push /= 1.0 + rate * delta
	# The edge the wind meets first, in the plane of the plate.
	var windward: Vector3 = -(toward - normal * tilt)
	var flat: float = windward.length()
	if flat > 0.001:
		windward /= flat
		var chord: float = Vector2(windward.dot(turned.z) * length, windward.dot(turned.x) * width).length()
		body.apply_force(push, windward * chord * tuning.plate_push_ahead * (1.0 - absf(tilt)))
		# Each beat rocks it about the line of the wind and twists it round.
		var rocking: float = pressure * area * width / (1.0 + rate * delta)
		body.apply_torque(windward * rocking * tuning.flutter_rock * sin(_beat * 0.5 + 1.3))
		body.apply_torque(normal * rocking * tuning.flutter_twist * sin(_beat * 0.31 + 2.1))
	else:
		body.apply_central_force(push)
	_bend(body, windward, wet, delta)


## The air where the plate's edge stands: the wind at that height above
## the water it is lying on, and the kid's breath.
func _air(body: FloatingBody, stands: float) -> Vector3:
	var at: Vector3 = body.global_position + Vector3.UP * stands
	var flow: FlowField = body.flow
	if flow.wind == null or body.water_level < -100.0:
		# Over dry ground, the flow field has to be asked how high up this is.
		return flow.air_velocity(at)
	return flow.wind.air_at(at, body.course.x, body.course.y, maxf(at.y - body.water_level, 0.0))


## Lifts and shakes the edge that is clear of the water, where the body
## itself is held flat. In the air the whole body does the moving.
func _bend(body: FloatingBody, windward: Vector3, wet: float, delta: float) -> void:
	if edge == null:
		return
	var tuning: Tuning = body.tuning
	var limp: float = lerpf(1.0, tuning.leaf_curl_soaked, body.sogginess)
	var want: float = 0.0
	if wet > 0.0 and windward != Vector3.ZERO:
		want = minf(pressure * tuning.leaf_edge_give * limp * curl, tuning.leaf_edge_most) * (0.55 + 0.45 * sin(_beat))
	lifted = lerpf(lifted, want, 1.0 - exp(-40.0 * delta))
	if lifted < 0.0005:
		if edge.transform != edge_rest:
			edge.transform = edge_rest
		return
	# It hinges on the edge that is still in the water, the one downwind.
	var here: Vector3 = body.global_basis.inverse() * windward
	var hinge_at: Vector3 = -here * Vector2(here.z * length, here.x * width).length() * 0.5
	var hinge: Vector3 = here.cross(Vector3.UP)
	if hinge.length() < 0.05:
		# Standing on edge: there is no edge left to lift.
		edge.transform = edge_rest
		return
	hinge = hinge.normalized()
	var turn: Transform3D = Transform3D(Basis(hinge, lifted), Vector3.ZERO)
	edge.transform = Transform3D(Basis.IDENTITY, hinge_at) * turn * Transform3D(Basis.IDENTITY, -hinge_at) * edge_rest


func _count(body: FloatingBody, normal: Vector3, delta: float) -> void:
	var up: bool = normal.y >= 0.0
	if up != _was_up:
		flips += 1
		_was_up = up
	# Clear of the water and on the move: it is in the air, or skittering over dry ground.
	var flying: bool = body.wet_fraction <= 0.0 and body.linear_velocity.length() > 0.2
	if flying:
		_air_for += delta
		flight += delta
		if not _in_air and _air_for > 0.05:
			_in_air = true
			lift_offs += 1
	else:
		_air_for = 0.0
		_in_air = false
