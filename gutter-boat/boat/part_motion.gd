class_name PartMotion
extends RefCounted
## How the light things on a built boat move in moving air: a mast leans
## away from the wind on its lashing and whips when the boat is knocked,
## a paper sail bellies and flaps, a parasol leans, spins and turns
## inside out, a feather trembles, a balloon nods on its tie, a loose
## figure rocks and falls over, a flame is blown flat.
##
## None of it is for show alone. Each part is a rod standing on a
## springy foot, pushed by the same force the wind puts on the boat
## through it. What it does about that changes the force: a mast that
## leans shows the wind less sail and carries it lower, a sail with the
## wind along it flaps and only drags, a parasol leaning downwind opens
## its underside to the wind and catches more, and one blown inside out
## catches much less. BuiltBoat asks here what the wind does to each sail
## (catch), tells it what the wind did to everything else (feel), moves
## it all on one tick (sway), asks what has given way (breaks) and has it
## drawn (show).

## What kind of mover a part is.
enum Mover {
	## Does not move.
	NONE,
	## A square of paper on a stick.
	SAIL,
	## A leaf on a stick.
	LEAF,
	## A feather.
	FEATHER,
	## A paper parasol.
	PARASOL,
	## A balloon, tied on.
	BALLOON,
	## A passenger or a candle: stands still until its lashing is loose.
	FIGURE,
	## A sheet of paper or tissue lying on the deck.
	SHEET,
	## Only its flame moves.
	LIGHT,
}

## What breaks() found.
enum Gave { NOTHING, FLIPPED, TATTERED, BLOWN_OFF, TIPPED }

## What the piece of a part that the wind moves is called: the cloth of a
## sail, the vane of a leaf or a feather, the top of a parasol.
const CLOTH: StringName = &"Cloth"
## What is left of it once it has torn.
const TATTERS: StringName = &"Tatters"

## Off for the checks only: the parts still move, but the wind pushes on
## them as if they stood stiff, the way it did before they could.
static var feedback: bool = true

var _rigs: Dictionary[int, Rig] = {}
var _clock: float = 0.0


## One part and how it is moving.
class Rig:
	var mover: int = Mover.NONE
	## How far its top has leaned, in radians, toward the boat's own x and z.
	var tilt: Vector2 = Vector2.ZERO
	var rate: Vector2 = Vector2.ZERO
	## The air passing it and the force of that on it, as the boat sees them.
	var air: Vector3 = Vector3.ZERO
	var push: Vector3 = Vector3.ZERO
	## The wind it is standing up to, in metres a second: for a sail, only what meets its face.
	var wind: float = 0.0
	## How squarely the wind meets a sail: 1 or -1 face on, 0 edge on.
	var square: float = 0.0
	## True if the wind reached it this tick.
	var felt: bool = false
	## How long the wind has been past what would flip it, tear it, carry it off or tip it.
	var flipping: float = 0.0
	var tearing: float = 0.0
	var leaving: float = 0.0
	var tipping: float = 0.0
	## Which way it fell, for a figure that has tipped over.
	var fell: Vector2 = Vector2.ZERO
	# Only for drawing.
	var node: Node3D = null
	var home: Transform3D = Transform3D.IDENTITY
	var hangs_loose: bool = false
	## How far askew it hangs when loose, in radians.
	var hangs: float = 0.0
	var cloth: Node3D = null
	var cloth_home: Transform3D = Transform3D.IDENTITY
	var tatters: Node3D = null
	var flame: Flame = null
	var belly: float = 1.0
	var flap: float = 0.0
	var spin: float = 0.0
	var flipped: float = 0.0
	var fallen: float = 0.0
	var seed: float = 0.0


## Which mover a part is, set down this way up.
static func mover_of(kind: BoatPart, way_up: int) -> int:
	if way_up != 0:
		# Lying down or on its head it is only a thing on the deck.
		return Mover.NONE
	match kind.shape:
		BoatPart.Shape.SAIL:
			match kind.look:
				&"umbrella":
					return Mover.PARASOL
				&"feather":
					return Mover.FEATHER
				&"paper":
					return Mover.SAIL
			return Mover.LEAF
		BoatPart.Shape.CORK when kind.look == &"balloon":
			return Mover.BALLOON
		BoatPart.Shape.FIGURE:
			return Mover.FIGURE
		BoatPart.Shape.PLANK when kind.look == &"paper" or kind.look == &"tissue":
			return Mover.SHEET
	return Mover.LIGHT if kind.burns else Mover.NONE


## True if a part stands on a mast: it can be blown off its lashings.
static func is_rigged(mover: int) -> bool:
	return mover == Mover.SAIL or mover == Mover.LEAF or mover == Mover.FEATHER or mover == Mover.PARASOL


func _of(member: int, kind: BoatPart, way_up: int) -> Rig:
	var rig: Rig = _rigs.get(member)
	if rig == null:
		rig = Rig.new()
		rig.mover = mover_of(kind, way_up)
		rig.seed = float(member) * 1.73 + 0.4
		_rigs[member] = rig
	return rig


## The force of the wind on a standing sail, given what it would be on
## the same sail held stiff ([param stiff]). [param turned] is how the
## part sits in the world, [param body] how the boat does, [param passing]
## the air going by it, [param area] how much sail is left to catch it.
func catch(
	member: int, kind: BoatPart, turned: Basis, body: Basis, passing: Vector3, stiff: Vector3, area: float,
	is_flipped: bool, is_tattered: bool, tuning: Tuning,
) -> Vector3:
	var rig: Rig = _of(member, kind, 0)
	var speed: float = passing.length()
	var pressure: float = 0.5 * tuning.air_density * speed * speed
	var leaned: Basis = _leaning(rig.tilt)
	var force: Vector3 = stiff
	rig.square = 1.0
	rig.wind = speed
	if rig.mover == Mover.PARASOL:
		# A cone on a stick. Side on, the wind slides round it. Leaning
		# downwind it opens its underside to the wind and catches far
		# more, which is what turns it inside out. Inside out it is a
		# funnel pointing at the sky, and the wind goes by.
		var axis: Vector3 = (body * (leaned * (body.inverse() * turned.y))).normalized()
		var under: float = passing.dot(axis) / speed
		var share: float = tuning.parasol_side_share
		var shows: float = share + (1.0 - share) * maxf(under, 0.0) - 0.5 * share * maxf(-under, 0.0)
		if is_flipped:
			shows = share * tuning.parasol_inside_out_catch
		force = passing / speed * pressure * area * shows * tuning.sail_force
	else:
		var face: Vector3 = turned.z.normalized()
		rig.square = passing.dot(face) / speed
		rig.wind = speed * sqrt(absf(rig.square))
		# A mast that leans shows the wind less of its sail.
		force = stiff * cos(minf(rig.tilt.length(), 1.4))
		# Wind along the sail makes it flap, and a flapping sail is all drag and no drive.
		var luffing: float = 1.0 - smoothstep(0.0, tuning.sail_luff_from, absf(rig.square))
		force += passing / speed * pressure * area * tuning.sail_luff_drag * luffing
	if is_tattered:
		force *= tuning.tatter_share
	rig.air = body.inverse() * passing
	rig.felt = true
	if not feedback:
		rig.push = body.inverse() * stiff
		return stiff
	rig.push = body.inverse() * force
	return force


## How far the middle of a leaning part has moved from where it stands
## upright, as the boat sees it: the wind pushes there, lower and further
## downwind.
func shift(member: int, kind: BoatPart) -> Vector3:
	var rig: Rig = _rigs.get(member)
	if rig == null or not feedback:
		return Vector3.ZERO
	var half: Vector3 = Vector3.UP * kind.height * 0.5
	return _leaning(rig.tilt) * half - half


## What the wind did to a part that is not a sail: the air going by it and
## the force of it, both as the world sees them.
func feel(member: int, kind: BoatPart, way_up: int, body: Basis, passing: Vector3, force: Vector3) -> void:
	var rig: Rig = _of(member, kind, way_up)
	if rig.mover == Mover.NONE:
		return
	rig.air = body.inverse() * passing
	rig.push = body.inverse() * force
	rig.wind = passing.length()
	rig.felt = true


## Moves every part on one tick. [param shake] is how much the boat's
## speed changed in that tick, as the boat sees it: a knock whips the masts.
func sway(delta: float, members: PackedInt32Array, ship: ShipLog, tuning: Tuning, shake: Vector3) -> void:
	_clock += delta
	var design: BoatDesign = ship.design
	for member: int in members:
		var rig: Rig = _rigs.get(member)
		if rig == null or rig.mover == Mover.NONE:
			continue
		if not rig.felt:
			rig.air = Vector3.ZERO
			rig.push = Vector3.ZERO
			rig.wind = 0.0
		rig.felt = false
		if rig.mover == Mover.SHEET or rig.mover == Mover.LIGHT:
			continue
		var kind: BoatPart = design.kinds[member]
		var is_loose: bool = ship.loose[member] != 0
		if rig.mover == Mover.FIGURE and (not is_loose or ship.tipped[member] != 0):
			# Lashed tight, it stands like a rock. Fallen over, it lies there.
			rig.tilt = Vector2.ZERO
			rig.rate = Vector2.ZERO
			continue
		# A rod on a springy foot. The wind pushes at its middle.
		var stiffness: float = tuning.rig_stiffness * kind.strength * (tuning.rig_loose_give if is_loose else 1.0)
		var weight: float = kind.weight * (1.0 + kind.soak_gain * ship.soak[member])
		var inertia: float = maxf(weight * kind.height * kind.height / 3.0, 1e-9)
		var quick: float = minf(sqrt(stiffness / inertia), 0.9 / delta)
		var moment: Vector2 = Vector2(rig.push.x, rig.push.z) * kind.height * 0.5
		var rest: Vector2 = (moment / stiffness).limit_length(tuning.rig_lean_most)
		rig.rate += (-(rig.tilt - rest) * quick * quick - rig.rate * 2.0 * tuning.rig_sway_damping * quick) * delta
		# The foot is jerked from under it, and the top stays behind.
		rig.rate -= Vector2(shake.x, shake.z) / (kind.height * 0.5) * tuning.rig_knock_whip
		rig.rate = rig.rate.limit_length(quick * tuning.rig_lean_most * 2.0)
		rig.tilt += rig.rate * delta
		if rig.tilt.length() > tuning.rig_lean_most * 1.25:
			rig.tilt = rig.tilt.limit_length(tuning.rig_lean_most * 1.25)
			rig.rate *= 0.3


## What, if anything, the wind has made a part do for good on this tick.
## [param holds] is how hard a knock its lashings can take.
func breaks(member: int, kind: BoatPart, ship: ShipLog, tuning: Tuning, holds: float, delta: float) -> int:
	var rig: Rig = _rigs.get(member)
	if rig == null or rig.mover == Mover.NONE:
		return Gave.NOTHING
	var soak: float = ship.soak[member]
	if is_rigged(rig.mover):
		var is_tattered: bool = ship.tattered[member] != 0
		# Paper tears. Dry, it takes a gale. Wet through, a good gust will do it.
		if kind.wicks and not is_tattered and ship.clumped[member] == 0:
			var tears_at: float = lerpf(tuning.paper_tear_wind, tuning.paper_tear_wind_soaked, smoothstep(tuning.paper_tear_soak, 1.0, soak))
			rig.tearing = rig.tearing + delta if rig.wind > tears_at else maxf(rig.tearing - delta, 0.0)
			if rig.tearing >= tuning.paper_tear_time:
				rig.tearing = 0.0
				return Gave.TATTERED
		if rig.mover == Mover.PARASOL and ship.flipped[member] == 0 and not is_tattered:
			rig.flipping = rig.flipping + delta if rig.wind > tuning.parasol_flip_wind else maxf(rig.flipping - delta, 0.0)
			if rig.flipping >= tuning.parasol_flip_time:
				rig.flipping = 0.0
				return Gave.FLIPPED
		# And the whole thing, mast and all, can be pulled out of its lashings.
		rig.leaving = rig.leaving + delta if rig.push.length() > tuning.rig_tear_force * holds else maxf(rig.leaving - delta, 0.0)
		if rig.leaving >= tuning.rig_tear_time:
			rig.leaving = 0.0
			return Gave.BLOWN_OFF
	elif rig.mover == Mover.FIGURE and ship.loose[member] != 0 and ship.tipped[member] == 0:
		# Something tall on a small foot goes over when the wind's push at
		# its middle beats its own weight on its foot.
		var foot: float = minf(kind.length, kind.width)
		var stands: float = kind.weight * 9.8 * foot / kind.height * tuning.figure_loose_hold
		var side: Vector2 = Vector2(rig.push.x, rig.push.z)
		rig.tipping = rig.tipping + delta if side.length() > stands else maxf(rig.tipping - delta, 0.0)
		if rig.tipping >= tuning.figure_tip_time:
			rig.tipping = 0.0
			rig.fell = side.normalized()
			return Gave.TIPPED
	return Gave.NOTHING


## How far a part is leaning, in radians, and which way as the boat sees it.
func lean(member: int) -> Vector2:
	var rig: Rig = _rigs.get(member)
	return rig.tilt if rig != null else Vector2.ZERO


## The wind a part is standing up to, in metres a second.
func wind_on(member: int) -> float:
	var rig: Rig = _rigs.get(member)
	return rig.wind if rig != null else 0.0


## The force of the wind on a part, as the boat sees it.
func push_on(member: int) -> Vector3:
	var rig: Rig = _rigs.get(member)
	return rig.push if rig != null else Vector3.ZERO


## Where the cloth of a sail or the top of a parasol is in the world, for whatever is torn from it.
func cloth_at(member: int) -> Transform3D:
	var rig: Rig = _rigs.get(member)
	if rig == null or rig.node == null or not is_instance_valid(rig.node):
		return Transform3D.IDENTITY
	var cloth: Node3D = rig.cloth if rig.cloth != null and is_instance_valid(rig.cloth) else rig.node
	return cloth.global_transform


## Draws every part as it stands now.
## [param offsets] is where the middle of each part is on the boat.
func show(
	delta: float, members: PackedInt32Array, ship: ShipLog, looks: Dictionary[int, Node3D], offsets: Dictionary[int, Vector3],
	tuning: Tuning,
) -> void:
	var design: BoatDesign = ship.design
	for member: int in members:
		var look: Node3D = looks.get(member)
		if look == null:
			continue
		var kind: BoatPart = design.kinds[member]
		var rig: Rig = _of(member, kind, design.ways[member])
		if rig.mover == Mover.NONE:
			continue
		var is_loose: bool = ship.loose[member] != 0
		# A part on string hangs further askew the slacker its knots are
		# (the same lean BuiltBoat gives the parts that do not move in the wind).
		var hangs: float = tuning.loose_lean * (0.6 + 0.9 * ship.slack[member]) if is_loose else 0.0
		if rig.node != look or rig.hangs_loose != is_loose or absf(rig.hangs - hangs) > 0.005:
			# The boat has been built anew, or this part has just worked
			# loose or looser: find its moving pieces, and where it stands when the air is still.
			if rig.node != look or rig.hangs_loose != is_loose:
				_dress(rig, look)
			rig.hangs_loose = is_loose
			rig.hangs = hangs
			rig.home = Transform3D(design.basis(member), offsets[member])
			if is_loose:
				rig.home = PartLook.askew(rig.home, member, hangs)
		var speed: float = rig.air.length()
		var soak: float = ship.soak[member]
		var pose: Transform3D = rig.home
		var foot: Vector3 = rig.home.origin - rig.home.basis.y * kind.height * 0.5
		var tilt: Vector2 = rig.tilt
		match rig.mover:
			Mover.FEATHER:
				# It never stops trembling in moving air.
				var tremble: float = minf(speed * tuning.feather_tremble, 0.2) * (1.0 - 0.8 * soak)
				tilt += Vector2(sin(_clock * 47.0 + rig.seed), sin(_clock * 39.0 + rig.seed * 2.0)) * tremble
			Mover.PARASOL:
				# It shivers on its stick when it blows.
				var shiver: float = minf(speed * tuning.parasol_shiver, 0.12)
				tilt += Vector2(sin(_clock * 31.0 + rig.seed), cos(_clock * 27.0 + rig.seed)) * shiver
			Mover.BALLOON:
				# It is never quite still on its tie.
				tilt += Vector2(sin(_clock * 2.3 + rig.seed), sin(_clock * 1.7 + rig.seed * 3.0)) * (0.03 + minf(speed * 0.02, 0.08))
			Mover.FIGURE when ship.tipped[member] != 0:
				rig.fallen = minf(rig.fallen + delta / 0.3, 1.0)
				# It goes over faster and faster, and bounces once where it lands.
				var down: float = rig.fallen * rig.fallen
				down -= 0.08 * sin(clampf((rig.fallen - 0.7) / 0.3, 0.0, 1.0) * PI)
				tilt = rig.fell * down * tuning.figure_fall
		if tilt != Vector2.ZERO:
			var leaned: Basis = _leaning(tilt)
			pose = Transform3D(leaned * rig.home.basis, foot + leaned * (rig.home.origin - foot))
		if rig.mover == Mover.SHEET:
			# A dry sheet lifts and flutters along its edge. A wet one lies flat.
			var lift: float = minf(speed * tuning.sheet_flutter, 0.25) * (1.0 - smoothstep(0.0, 0.4, soak))
			lift *= 0.5 + 0.5 * sin(_clock * 21.0 + rig.seed) * sin(_clock * 3.1 + rig.seed)
			if rig.air.length_squared() > 0.0001 and lift > 0.0:
				var from: Vector3 = Vector3(rig.air.x, 0.0, rig.air.z).normalized()
				# The wind gets under the edge it meets first and lifts it. The far edge stays down.
				var hinge: Vector3 = rig.home.origin + from * kind.length * 0.5
				var lifted: Basis = Basis(Vector3.UP.cross(from).normalized(), lift)
				pose = Transform3D(lifted * rig.home.basis, hinge + lifted * (rig.home.origin - hinge))
		# It keeps whatever size melting has left it.
		look.transform = Transform3D(pose.basis.scaled_local(look.scale), pose.origin)
		if rig.cloth != null and is_instance_valid(rig.cloth):
			_show_cloth(rig, kind, ship, member, delta, tuning)
		if rig.flame != null and is_instance_valid(rig.flame):
			var by: Vector3 = (pose.basis.inverse() * rig.air) / maxf(tuning.flame_lean_wind, 0.01)
			rig.flame.blow(Vector2(by.x, by.z).limit_length(1.5))


## Finds the moving pieces of a part's look: called whenever the boat has been built anew.
func _dress(rig: Rig, look: Node3D) -> void:
	rig.node = look
	rig.cloth = look.get_node_or_null(NodePath(CLOTH)) as Node3D
	rig.cloth_home = rig.cloth.transform if rig.cloth != null else Transform3D.IDENTITY
	rig.tatters = look.get_node_or_null(NodePath(TATTERS)) as Node3D
	rig.flame = look.get_node_or_null(^"Flame") as Flame


## The cloth of a sail, the vane of a leaf or feather, the top of a parasol.
func _show_cloth(rig: Rig, kind: BoatPart, ship: ShipLog, member: int, delta: float, tuning: Tuning) -> void:
	var speed: float = rig.air.length()
	var soak: float = ship.soak[member]
	var is_tattered: bool = ship.tattered[member] != 0
	rig.cloth.visible = not is_tattered
	if is_tattered:
		if rig.tatters == null or not is_instance_valid(rig.tatters):
			rig.tatters = PartLook.tatters(rig.node, kind)
		# What is left of it streams out downwind, and hangs when it is calm.
		var out: Vector3 = rig.node.transform.basis.inverse() * rig.air
		var stream: float = minf(speed * 0.35, 1.1)
		var hang: Basis = Basis.IDENTITY
		if stream > 0.02 and Vector2(out.x, out.z).length() > 0.01:
			hang = _leaning(Vector2(out.x, out.z).normalized() * -stream)
			hang = hang.rotated(hang.y, sin(_clock * 23.0 + rig.seed) * 0.25 * minf(speed, 1.0))
		rig.tatters.basis = hang
		return
	var pressure: float = 0.5 * tuning.air_density * speed * speed
	var blend: float = 1.0 - exp(-delta * 9.0)
	match rig.mover:
		Mover.SAIL:
			# The cloth is made bellied toward its own back. The wind fills
			# it from whichever side it comes, and wet paper hangs.
			var full: float = clampf(pressure * absf(rig.square) / maxf(tuning.sail_belly_pressure, 0.001), 0.0, 1.0)
			var fills: float = -signf(rig.square) * (0.25 + 1.35 * full) * (1.0 - tuning.sail_soak_limp * soak)
			var luffing: float = 1.0 - smoothstep(0.0, tuning.sail_luff_from, absf(rig.square))
			rig.flap = lerpf(rig.flap, luffing * clampf(speed / 1.5, 0.0, 1.0) * (1.0 - 0.7 * soak), blend)
			rig.belly = lerpf(rig.belly, fills * (1.0 - rig.flap), blend)
			var beat: float = sin(_clock * tuning.sail_flap_rate * TAU + rig.seed)
			var shown: float = rig.belly + rig.flap * beat * 1.2
			rig.cloth.transform = rig.cloth_home * Transform3D(
				Basis(Vector3.UP, rig.flap * beat * 0.22).scaled(Vector3(1.0, 1.0 - 0.1 * soak, shown)), Vector3.ZERO
			)
		Mover.LEAF, Mover.FEATHER:
			# The vane bends further than its stalk, and turns on it when the wind is along it.
			var luffing: float = 1.0 - smoothstep(0.0, tuning.sail_luff_from, absf(rig.square))
			rig.flap = lerpf(rig.flap, luffing * clampf(speed / 1.5, 0.0, 1.0) * (1.0 - 0.7 * soak), blend)
			var more: Vector3 = rig.node.transform.basis.inverse() * Vector3(rig.tilt.x, 0.0, rig.tilt.y)
			var bent: Basis = _leaning(Vector2(more.x, more.z) * (1.4 if rig.mover == Mover.FEATHER else 0.5))
			var turn: float = rig.flap * sin(_clock * tuning.sail_flap_rate * TAU * 0.8 + rig.seed) * 0.5
			var root: Vector3 = Vector3(0.0, -kind.height * 0.42, 0.0)
			var moved: Basis = bent * Basis(Vector3.UP, turn)
			rig.cloth.transform = Transform3D(moved, root + moved * (rig.cloth_home.origin - root)) * Transform3D(rig.cloth_home.basis, Vector3.ZERO)
		Mover.PARASOL:
			# It turns on its stick in a wind, and goes inside out in an instant.
			var sideways: float = rig.air.x * cos(rig.seed) + rig.air.z * sin(rig.seed)
			rig.spin = fmod(rig.spin + sideways * tuning.parasol_spin * TAU * delta, TAU)
			var target: float = 1.0 if ship.flipped[member] != 0 else 0.0
			rig.flipped = move_toward(rig.flipped, target, delta / 0.12)
			# 1 is a cone point up, -1 the same cone turned up like a cup.
			var cup: float = lerpf(1.0, -0.85, rig.flipped)
			var tall: float = kind.height * 0.22
			var point: Vector3 = rig.cloth_home.origin + Vector3.UP * tall * 0.5
			var wide: float = 1.0 + 0.12 * sin(rig.flipped * PI)
			rig.cloth.transform = Transform3D(
				Basis(Vector3.UP, rig.spin).scaled(Vector3(wide, cup, wide)), point - Vector3.UP * tall * 0.5 * cup
			)


## The turn that leans something standing up by [param tilt]: radians toward x and toward z.
static func _leaning(tilt: Vector2) -> Basis:
	var angle: float = tilt.length()
	if angle < 0.00001:
		return Basis.IDENTITY
	return Basis(Vector3(tilt.y, 0.0, -tilt.x) / angle, angle)
