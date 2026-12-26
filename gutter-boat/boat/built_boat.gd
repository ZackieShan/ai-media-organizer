class_name BuiltBoat
extends FloatingBody
## A boat the kid built: twigs, matchsticks, bottle caps and whatever else,
## lashed together. It floats part by part. Every part is lifted by the
## water its own shape pushes aside, and weighs what it really weighs, so
## how the boat sits, trims and tips comes from how it was built.
##
## It also comes apart part by part. A knock against something solid, or
## water tearing past faster than the boat can follow (a wave, the foot of
## a fall), can loosen a part or tear it off, weakest and worst-lashed first. A bottle
## cap fills if water comes over its rim. Wood and leaf soak and grow
## heavy. Parts that are torn off float away as boats of their own.
## Everything that happens is written in the boat's [ShipLog].

## A piece has broken away and is now a body of its own.
signal broke(piece: BuiltBoat)
## A part has worked loose in its lashings but is still on.
signal loosened(member: int)
## An open part has filled with water.
signal swamped_part(member: int)
## A part has melted or dissolved away to nothing.
signal melted_away(member: int)
## A sheet of tissue has fallen into a clump.
signal clumped_part(member: int)
## A candle on the boat went out.
signal snuffed(member: int)
## The wind did something to a part: the words say what, for the kid to read.
signal rigging_news(words: String)

## Knocks softer than this are just the boat resting on something.
const FAINT_KNOCK: float = 0.2
## A knock is felt half as hard by parts away from where it landed.
const KNOCK_CARRY: float = 0.5

## What has happened to the boat. Shared by every piece of it.
var ship: ShipLog = null
## Which parts of the design this body is made of.
var members: PackedInt32Array = PackedInt32Array()
## False for a piece that has broken away from the hull.
var is_main: bool = true

## Where this body's own origin is in the design's space: the balance point of its parts.
var _frame: Vector3 = Vector3.ZERO
var _looks: Dictionary[int, Node3D] = {}
var _offsets: Dictionary[int, Vector3] = {}
## Which part each float point belongs to.
var _point_part: PackedInt32Array = PackedInt32Array()
## The push of the wind on the sail last tick, in newtons. For the readout and the tests.
var _wind_load: float = 0.0
var _age: float = 0.0
var _since_weighed: float = 0.0
var _over_rim: Dictionary[int, float] = {}
## The hardest knock this tick: how hard, and where on the boat.
var _knock: float = 0.0
var _knock_at: Vector3 = Vector3.ZERO
var _knock_rest: float = 0.0
## How hard the water has been wrenching at each part lately.
var _wrench: Dictionary[int, float] = {}
## When each part was worked loose on this run.
var _loosened: Dictionary[int, float] = {}
## Where a broken-away piece starts: the hull's place and frame when it tore off.
var _torn_from: Transform3D = Transform3D.IDENTITY
var _torn_frame: Vector3 = Vector3.ZERO
var _is_torn: bool = false
## How far under each part is, and how fast the water is tearing past it.
var _part_wet: Dictionary[int, float] = {}
var _part_slip: Dictionary[int, float] = {}
## How far each melting part had got when the boat was last put together, in eighths.
var _melt_step: Dictionary[int, int] = {}
## The cups whose mouths are glued shut, so that they cannot fill.
var _sealed: Dictionary[int, bool] = {}
## How the sails, parasols, feathers and passengers are moving in the wind.
var _rig: PartMotion = PartMotion.new()
var _rig_velocity: Vector3 = Vector3.ZERO


## A fresh boat built to a design.
static func build(design: BoatDesign, with_tuning: Tuning, on: FlowField) -> BuiltBoat:
	var boat: BuiltBoat = BuiltBoat.new()
	boat.tuning = with_tuning
	boat.flow = on
	boat.ship = ShipLog.new(design)
	boat.members = PackedInt32Array(range(design.count()))
	return boat


func _ready() -> void:
	material = BoatMaterial.new()
	material.display_name = "Your boat" if is_main else "A piece of your boat"
	material.stability = 0.0
	material.soak_rate = 0.0
	contact_monitor = true
	max_contacts_reported = 6
	_assemble()
	if _is_torn:
		global_transform = Transform3D(_torn_from.basis, _torn_from * (_frame - _torn_frame))
	material.weight = mass
	super._ready()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	for contact: int in state.get_contact_count():
		var knock: float = state.get_contact_impulse(contact).length() / mass
		if knock > _knock:
			_knock = knock
			_knock_at = state.get_contact_local_position(contact)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_age += delta
	if is_main:
		ship.time += delta
		ship.distance = maxf(ship.distance, course.x)
		ship.top_speed = maxf(ship.top_speed, linear_velocity.length())
	_soak_parts(delta)
	if members.is_empty():
		return
	_push_along()
	_tend_rigging(delta)
	_tend_flames(delta)
	_check_swamping(delta)
	_check_knock(delta)


## The air pushes on every part that stands out of the water, each in its
## own way and at its own height. The wind is far weaker down near the
## water than at head height, and weaker still in the lee of the curb, so a
## taller sail catches much more of it.
##
## A stick or a cork is caught by the air crossing it and not by air
## running along it. A bottle cap is blunt whichever way it is turned. A
## leaf sail is a flat plate: face on to the wind it is pushed straight
## back, edge on hardly at all, and in between it is pushed square to its
## own face, which is how a sail set at an angle drives a boat across the
## wind. All of it pushes where the part is, so a tall sail heels the boat
## and a boat too narrow for its sail is blown flat.
func _blow(delta: float, body_transform: Transform3D) -> void:
	var design: BoatDesign = ship.design
	var mass_center: Vector3 = body_transform * center_of_mass
	var wet: Dictionary[int, float] = {}
	for point: int in _point_part.size():
		wet[_point_part[point]] = maxf(wet.get(_point_part[point], 0.0), point_wet[point])
	for member: int in members:
		var kind: BoatPart = design.kinds[member]
		var centre: Vector3 = body_transform * (_offsets[member] as Vector3)
		var air: Vector3 = flow.air_velocity(centre)
		var passing: Vector3 = air - (linear_velocity + angular_velocity.cross(centre - mass_center))
		var speed: float = passing.length()
		if speed < 0.02:
			continue
		var turned: Basis = body_transform.basis * design.basis(member)
		var force: Vector3 = Vector3.ZERO
		var pressure: float = 0.5 * tuning.air_density * speed
		if kind.shape == BoatPart.Shape.SAIL:
			var face: Vector3 = turned.z.normalized()
			# How squarely the air meets the leaf: 1 face on, 0 edge on.
			var square: float = passing.dot(face) / speed
			var area: float = kind.sail_area * (1.0 - 0.6 * ship.soak[member]) * (0.0 if ship.clumped[member] != 0 else 1.0)
			var grip: float = tuning.sail_force * absf(square) / (0.56 + 0.44 * absf(square))
			force = face * signf(square) * pressure * speed * area * grip
			if design.ways[member] == 0:
				# A sail is not a board. What it does in the wind changes
				# how hard the wind pushes on it, and where.
				force = _rig.catch(
					member, kind, turned, body_transform.basis, passing, force, area,
					ship.flipped[member] != 0, ship.tattered[member] != 0, tuning,
				)
				centre += body_transform.basis * _rig.shift(member, kind)
		else:
			var dry: float = 1.0 - clampf(wet.get(member, 0.0), 0.0, 1.0)
			if dry <= 0.0:
				continue
			var crossing: Vector3 = passing
			var shows: float = kind.width * kind.height
			if kind.shape == BoatPart.Shape.FIGURE and design.ways[member] == 0:
				# A passenger standing up is as easy to push from in front as
				# from the side, and a good part of it is the air between its legs.
				shows *= tuning.figure_wind_share
			elif kind.shape != BoatPart.Shape.CAP:
				var lying: Vector3 = turned.z.normalized()
				crossing -= lying * passing.dot(lying)
				shows = kind.length * kind.height
			force = crossing * crossing.length() * 0.5 * tuning.air_density * tuning.air_drag * shows * dry
			_rig.feel(member, kind, design.ways[member], body_transform.basis, passing, force)
		# So that nothing light can be blown past the speed of the wind in one step.
		force /= 1.0 + force.length() / (mass * speed) * delta
		_wind_load = force.length() if kind.shape == BoatPart.Shape.SAIL else _wind_load
		apply_force(force, centre - body_transform.origin)


func _process(delta: float) -> void:
	_rig.show(delta, members, ship, _looks, _offsets, tuning)


## The wind moves what stands up on the boat, and past a point it does
## more than move it. A parasol is blown inside out. Wet paper tears. A
## sail is pulled out of its lashings, mast and all. A passenger whose
## lashing has worked loose is pushed over.
func _tend_rigging(delta: float) -> void:
	var shake: Vector3 = global_basis.inverse() * (linear_velocity - _rig_velocity)
	_rig_velocity = linear_velocity
	_rig.sway(delta, members, ship, tuning, shake if _age > tuning.knock_grace else Vector3.ZERO)
	if _age < tuning.knock_grace:
		return
	var design: BoatDesign = ship.design
	for member: int in members:
		var kind: BoatPart = design.kinds[member]
		var called: String = kind.display_name.to_lower()
		match _rig.breaks(member, kind, ship, tuning, _holds(member), delta):
			PartMotion.Gave.FLIPPED:
				ship.flipped[member] = 1
				ship.note(member, ShipLog.FLIPPED, course.x, _rig.wind_on(member), false)
				rigging_news.emit("The %s blew inside out." % called)
			PartMotion.Gave.TATTERED:
				ship.tattered[member] = 1
				ship.note(member, ShipLog.TATTERED, course.x, _rig.wind_on(member), false)
				PaperScrap.fly(self, _rig.cloth_at(member), kind, flow, tuning)
				rigging_news.emit(
					"The %s tore. It was wet through." % called if ship.soak[member] > tuning.paper_tear_soak
					else "The wind tore the %s." % called
				)
			PartMotion.Gave.TIPPED:
				ship.tipped[member] = 1
				ship.note(member, ShipLog.TIPPED, course.x, _rig.wind_on(member), false)
				if kind.burns and ship.lit[member] != 0:
					ship.lit[member] = 0
					ship.note(member, ShipLog.SNUFFED, course.x)
					if _looks.has(member):
						PartLook.show_flame(_looks[member], false)
					snuffed.emit(member)
					rigging_news.emit("The %s fell over and went out." % called)
				else:
					rigging_news.emit("The %s fell over." % called)
			PartMotion.Gave.BLOWN_OFF when members.size() > 1:
				ship.cut_loose(member)
				ship.note(member, ShipLog.BLOWN_OFF, course.x, _rig.wind_on(member), false)
				_come_apart(member)
				rigging_news.emit("The wind took the %s." % called)
				# The boat has been built anew. The rest can wait a tick.
				return


## Most weight of water the boat could push aside right now, as a multiple of its own weight.
func reserve() -> float:
	var displaced: float = 0.0
	for member: int in members:
		displaced += ship.design.kinds[member].displaced(
			ship.flooded[member] != 0, 1.0 - ship.melted[member], ship.clumped[member] != 0
		)
	return displaced * tuning.water_density / mass


## How much the whole boat weighs right now, dry.
func dry_weight() -> float:
	var total: float = 0.0
	for member: int in members:
		total += ship.design.kinds[member].weight
	return total


## Builds the body from its parts: shapes to bump with, what it looks like,
## where it floats, and what it weighs.
func _assemble() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_looks.clear()
	_offsets.clear()
	var design: BoatDesign = ship.design

	var total: float = 0.0
	var balance: Vector3 = Vector3.ZERO
	for member: int in members:
		var weight: float = _weight(member)
		total += weight
		balance += design.middle(member) * weight
	balance /= total
	if is_inside_tree() and _frame != balance:
		# Keep every part where it is as the balance point shifts.
		global_position += global_basis * (balance - _frame)
	_frame = balance

	presses_first = is_main
	float_points = PackedVector3Array()
	point_footprints = PackedFloat32Array()
	point_depths = PackedFloat32Array()
	point_axes = PackedVector3Array()
	point_lengths = PackedFloat32Array()
	point_widths = PackedFloat32Array()
	_point_part = PackedInt32Array()
	var lowest: float = INF
	var highest: float = -INF
	var catches_wind: float = 0.0
	var holds_out: float = 0.0
	for member: int in members:
		var kind: BoatPart = design.kinds[member]
		var at: Vector3 = design.middle(member) - balance
		var turned: Basis = design.basis(member)
		_offsets[member] = at
		var left: float = 1.0 - ship.melted[member]
		var shrunk: float = maxf(pow(left, 1.0 / 3.0), 0.05)
		var is_clump: bool = ship.clumped[member] != 0
		var solid: CollisionShape3D = CollisionShape3D.new()
		solid.shape = PartLook.shape(kind, shrunk)
		solid.transform = Transform3D(turned, at)
		add_child(solid)
		var look: Node3D = PartLook.build(kind, member, true)
		look.transform = Transform3D(turned, at)
		add_child(look)
		_looks[member] = look
		PartLook.show_soak(look, ship.soak[member])
		PartLook.show_loose(look, look.transform, ship.loose[member] != 0, member, tuning.loose_lean)
		PartLook.show_flooded(look, kind, ship.flooded[member] != 0)
		PartLook.show_melt(look, left)
		PartLook.show_flame(look, ship.lit[member] != 0)
		if is_clump:
			PartLook.show_clumped(look, kind)
		_melt_step[member] = int(ship.melted[member] * 8.0)

		var displaced: float = kind.displaced(ship.flooded[member] != 0, left, is_clump)
		holds_out += displaced
		var spots: PackedVector3Array = PackedVector3Array()
		# How it is set down: flat, upside down, on its side or on its end.
		var way_up: int = design.ways[member]
		var size: Vector3 = design.extent(member)
		var tall: float = size.y
		_sealed[member] = design.is_sealed(member, ship.holding)
		# What the water meets: the length of a stick broadside, its width end on.
		var meets_side: float = maxf(size.z, size.x)
		var meets_end: float = minf(size.z, size.x)
		match kind.shape:
			BoatPart.Shape.CAP when way_up <= BoatPart.UPSIDE_DOWN:
				for corner: int in 3:
					var angle: float = TAU * float(corner) / 3.0
					spots.append(Vector3(cos(angle), 0.0, sin(angle)) * kind.width * 0.3)
				# Round: as blunt one way as another.
				meets_side = kind.width
			BoatPart.Shape.SAIL when way_up != 0:
				# A sail lying down is only a leaf on the deck.
				spots.append(Vector3.ZERO)
			_ when way_up >= 4 or kind.shape == BoatPart.Shape.CAP:
				# Stood on end, or a cup on its edge: one column of it, as tall as it stands.
				spots.append(Vector3.ZERO)
			BoatPart.Shape.SAIL:
				# Only the foot of the mast is ever in the water.
				tall = 0.01
				spots.append(Vector3(0.0, (tall - kind.height) * 0.5, 0.0))
				meets_side = 0.002
				meets_end = 0.002
				catches_wind += kind.sail_area * (1.0 - 0.6 * ship.soak[member]) * (0.0 if is_clump else 1.0)
			_:
				spots.append(Vector3(0.0, 0.0, -kind.length * 0.3))
				spots.append(Vector3(0.0, 0.0, kind.length * 0.3))
		if kind.shape != BoatPart.Shape.SAIL or way_up != 0:
			catches_wind += maxf(size.z, size.x) * size.y * 0.6
			lowest = minf(lowest, at.y - size.y * 0.5)
			highest = maxf(highest, at.y + size.y * 0.5)
		for spot: Vector3 in spots:
			float_points.append(at + turned * spot)
			point_footprints.append(displaced / float(spots.size()) / tall)
			point_depths.append(tall)
			point_axes.append(turned.z)
			point_lengths.append(meets_side / float(spots.size()))
			point_widths.append(meets_end / float(spots.size()))
			_point_part.append(member)
	for index: int in design.lashings.size():
		var pair: Vector2i = design.lashings[index]
		if ship.holding.has(pair) and members.has(pair.x) and members.has(pair.y):
			var wrap: Node3D = PartLook.lashing(design.lashing_ties[index])
			wrap.position = design.lashing_spot(index) - balance
			add_child(wrap)
	float_depth = maxf(highest - lowest, 0.004) if highest > lowest else 0.01
	volume = holds_out
	windage = maxf(catches_wind, 0.00001)
	mass = total


## What a part weighs right now, soaked as it is.
func _weight(member: int) -> float:
	var kind: BoatPart = ship.design.kinds[member]
	var weight: float = kind.weight * (1.0 - ship.melted[member]) * (1.0 + kind.soak_gain * ship.soak[member])
	# Half of every lashing on it: the part at the other end carries the rest.
	for tie: Binder in ship.ties_on(member):
		if tie != null:
			weight += tie.weight * 0.5 * (1.0 + tie.soak_gain * ship.soak[member])
	return weight


## Water gets into what will take it. Wood and leaf soak while the boat is
## afloat. Paper takes it up from the water it sits in, from anything wet
## it is tied to, and slowly from the rain, and tissue falls into a clump
## once it is wet through. Ice melts and sugar dissolves, faster in water
## that is tearing past, until there is none left.
func _soak_parts(delta: float) -> void:
	var design: BoatDesign = ship.design
	var rough: float = 1.0 + tuning.splash_soak_boost * splashed
	_part_wet.clear()
	_part_slip.clear()
	for point: int in _point_part.size():
		var member: int = _point_part[point]
		_part_wet[member] = maxf(_part_wet.get(member, 0.0), point_wet[point])
		_part_slip[member] = maxf(_part_slip.get(member, 0.0), point_slip[point])
	var rebuild: bool = false
	var gone_now: PackedInt32Array = PackedInt32Array()
	for member: int in members:
		var kind: BoatPart = design.kinds[member]
		var in_water: bool = _part_wet.get(member, 0.0) > 0.0
		if kind.soak_rate > 0.0 and ship.soak[member] < 1.0:
			var share: float = 1.0 if wet_fraction > 0.0 else 0.0
			if kind.wicks and not in_water:
				share = tuning.wick_from_touch if _touches_wet(member) else tuning.rain_soak
			ship.soak[member] = minf(ship.soak[member] + kind.soak_rate * share * rough * delta, 1.0)
			if kind.clumps and ship.soak[member] >= 1.0 and ship.clumped[member] == 0:
				ship.clumped[member] = 1
				ship.note(member, ShipLog.CLUMPED, course.x)
				clumped_part.emit(member)
				rebuild = true
		if kind.wicks and _looks.has(member):
			PartLook.show_water(_looks[member], water_level, ship.soak[member] * kind.height * 1.1)
		if kind.melt_rate > 0.0:
			var speed: float = (1.0 + tuning.melt_stir * minf(_part_slip.get(member, 0.0), 1.0)) if in_water else kind.melt_dry
			if kind.jet:
				# A balloon lets its air out as fast in the water as out of it.
				speed = 1.0
			ship.melted[member] = minf(ship.melted[member] + kind.melt_rate * speed * delta, 1.0)
			if ship.melted[member] >= 1.0:
				gone_now.append(member)
			elif int(ship.melted[member] * 8.0) != _melt_step.get(member, 0):
				rebuild = true
	for member: int in gone_now:
		ship.gone[member] = 1
		ship.note(member, ShipLog.MELTED, course.x)
		ship.cut_loose(member)
		members.remove_at(members.find(member))
		melted_away.emit(member)
	if not gone_now.is_empty():
		if members.is_empty():
			# There is nothing left of it at all.
			_assemble_nothing()
			return
		# What it was holding together may now drift apart.
		_come_apart()
		rebuild = true
	if rebuild:
		_assemble()
		return
	_since_weighed += delta
	if _since_weighed < 0.5:
		return
	_since_weighed = 0.0
	var total: float = 0.0
	for member: int in members:
		total += _weight(member)
		PartLook.show_soak(_looks[member], ship.soak[member])
		PartLook.show_melt(_looks[member], 1.0 - ship.melted[member])
	mass = maxf(total, 0.00001)


## True if a part is tied to another that is in the water or soaked.
func _touches_wet(member: int) -> bool:
	for lashing: Vector2i in ship.holding:
		var other: int = -1
		if lashing.x == member:
			other = lashing.y
		elif lashing.y == member:
			other = lashing.x
		if other >= 0 and (_part_wet.get(other, 0.0) > 0.0 or ship.soak[other] > 0.3):
			return true
	return false


## A sliver of soap in the water spreads a film behind it that drives the
## boat away from it, for as long as the soap lasts.
func _push_along() -> void:
	var design: BoatDesign = ship.design
	for member: int in members:
		var kind: BoatPart = design.kinds[member]
		# Soap only works in the water. A balloon lets its air out wherever it is.
		if kind.push <= 0.0 or (not kind.jet and _part_wet.get(member, 0.0) <= 0.0):
			continue
		var at: Vector3 = global_transform * (_offsets[member] as Vector3)
		var middle: Vector3 = global_transform * center_of_mass
		if kind.jet:
			# The air comes out of the neck, which is the back of the part as
			# it was set down, and the boat is pushed the other way. Turned
			# on the bench, it pushes that way. Stood on its end it blows at
			# the sky or the water and pushes nowhere. It pushes at full
			# strength until most of its air is gone, then fades.
			var ahead: Vector3 = (global_basis * design.basis(member) * Vector3.FORWARD).slide(Vector3.UP)
			var air: float = clampf((1.0 - ship.melted[member]) / maxf(tuning.jet_fade, 0.01), 0.0, 1.0)
			# Out to one side it turns the boat as well, by a share of how far out it is.
			var out: Vector3 = (at - middle).slide(Vector3.UP) * tuning.jet_lever
			apply_force(ahead * kind.push * air, middle + out - global_position)
			continue
		var away: Vector3 = (middle - at).slide(Vector3.UP)
		if away.length() < 0.004:
			# Soap in the middle of the boat drives it bow first.
			away = (-global_basis.z).slide(Vector3.UP)
		apply_central_force(away.normalized() * kind.push * (1.0 - ship.melted[member]))


## A candle stays alight until rain, spray, a hard gust or a dunking puts
## it out. Under a roof (a culvert) no rain reaches it, and a sail or a
## parasol standing close by keeps most of the rain off.
func _tend_flames(delta: float) -> void:
	var design: BoatDesign = ship.design
	for member: int in members:
		var kind: BoatPart = design.kinds[member]
		if not kind.burns or ship.lit[member] == 0:
			continue
		# Being set down does not count, not even the dunking a small boat
		# gets as it drops in: it was lit after that.
		if _age <= tuning.flame_grace:
			continue
		# How much of the whole candle is under, not its wettest edge: a
		# ripple over one side of a tea light's rim is spray, not a dunking.
		var under: float = 0.0
		var points: int = 0
		for point: int in _point_part.size():
			if _point_part[point] == member:
				under += minf(point_wet[point], 1.0)
				points += 1
		under /= float(maxi(points, 1))
		var out: bool = global_basis.y.y < tuning.flame_tip_over or under > tuning.flame_dunk
		if not out:
			var rain: float = Storm.now
			var cover: Vector3 = Wind.shelter
			if cover.y > cover.x and course.x > cover.x and course.x < cover.y and course.y < cover.z:
				rain = 0.0
			elif _is_sheltered(member):
				rain *= tuning.flame_shelter
			var gust: float = maxf(flow.air_velocity(global_transform * (_offsets[member] as Vector3)).length() - tuning.flame_wind_from, 0.0)
			var odds: float = tuning.flame_rain * rain + tuning.flame_splash * splashed + tuning.flame_wind * gust
			out = randf() < odds * delta
		if out:
			ship.lit[member] = 0
			ship.note(member, ShipLog.SNUFFED, course.x)
			if _looks.has(member):
				PartLook.show_flame(_looks[member], false)
			snuffed.emit(member)


## True if a sail stands close enough to a part to keep the rain off it.
func _is_sheltered(member: int) -> bool:
	var design: BoatDesign = ship.design
	for other: int in members:
		if other == member or design.kinds[other].shape != BoatPart.Shape.SAIL or ship.clumped[other] != 0:
			continue
		if ship.flipped[other] != 0 or ship.tattered[other] != 0:
			# A parasol blown inside out is a funnel, and rags keep nothing off.
			continue
		if design.spots[other].distance_to(design.spots[member]) < tuning.flame_shelter_reach:
			return true
	return false


## Every part has melted or dissolved away. The run is over.
func _assemble_nothing() -> void:
	for child: Node in get_children():
		child.queue_free()
	_looks.clear()
	float_points = PackedVector3Array()
	_point_part = PackedInt32Array()
	freeze = true
	if not is_main:
		# A piece that had already broken away: it is simply gone.
		queue_free()
	elif not finished:
		finished = true
		sank.emit()


## A bottle cap fills once water has been over its rim for a moment, or at
## once if the boat turns over.
func _check_swamping(delta: float) -> void:
	var over: Dictionary[int, bool] = {}
	var upside_down: bool = global_basis.y.y < 0.2 and wet_fraction > 0.0
	# A cup set mouth down holds its air until the boat leans far enough to let it out.
	var leaning: bool = global_basis.y.y < tuning.air_spill_lean and wet_fraction > 0.0
	for point: int in _point_part.size():
		var member: int = _point_part[point]
		if not ship.design.kinds[member].swamps or ship.flooded[member] != 0 or _sealed.get(member, false):
			continue
		var way_up: int = ship.design.ways[member]
		if way_up == BoatPart.UPSIDE_DOWN:
			if leaning and point_wet[point] > 0.0:
				over[member] = true
		elif way_up >= 2:
			# On its edge the mouth faces sideways, and the water walks straight in.
			if point_wet[point] > 0.35:
				over[member] = true
		elif point_wet[point] >= 1.0 or (upside_down and point_wet[point] > 0.0):
			over[member] = true
	var filled: bool = false
	for member: int in over:
		_over_rim[member] = _over_rim.get(member, 0.0) + delta
		if _over_rim[member] >= tuning.swamp_time or (upside_down and ship.design.ways[member] == 0):
			ship.flooded[member] = 1
			ship.note(member, ShipLog.SWAMPED, course.x)
			filled = true
			swamped_part.emit(member)
	for member: int in _over_rim.keys():
		if not over.has(member):
			_over_rim.erase(member)
	if filled:
		_assemble()


## Works out what this tick's knocks and wrenching do to the boat.
func _check_knock(delta: float) -> void:
	var knock: float = _knock
	var struck_at: Vector3 = _knock_at
	_knock = 0.0
	_knock_rest = maxf(_knock_rest - delta, 0.0)
	if _age < tuning.knock_grace or members.size() < 2:
		return
	# Water tearing past a part pulls at its lashings. It has to keep it up
	# for a moment: one sharp slap does not count.
	var blend: float = 1.0 - exp(-delta / tuning.knock_window)
	var torn: Dictionary[int, float] = {}
	for point: int in _point_part.size():
		var member: int = _point_part[point]
		torn[member] = maxf(torn.get(member, 0.0), point_slip[point] * tuning.water_wrench)
	for member: int in members:
		_wrench[member] = lerpf(_wrench.get(member, 0.0), torn.get(member, 0.0), blend)
		if is_main:
			ship.worst_wrench = maxf(ship.worst_wrench, _wrench[member])

	# A knock against something solid. The part nearest the blow takes all
	# of it. The rest feel some of it.
	var struck: int = -1
	if knock >= FAINT_KNOCK and _knock_rest <= 0.0:
		_knock_rest = 0.15
		if is_main:
			ship.worst_knock = maxf(ship.worst_knock, knock)
		var nearest: float = INF
		var local: Vector3 = global_transform.affine_inverse() * struck_at
		for member: int in members:
			var away: float = _offsets[member].distance_squared_to(local)
			if away < nearest:
				nearest = away
				struck = member
	else:
		knock = 0.0

	var worst: int = -1
	var worst_share: float = 0.0
	var worst_felt: float = 0.0
	for member: int in members:
		var felt: float = maxf(knock if member == struck else knock * KNOCK_CARRY, _wrench[member])
		var share: float = felt / _holds(member)
		if share > worst_share:
			worst_share = share
			worst = member
			worst_felt = felt
		if share >= _loosens_at(member) and share < 1.0 and ship.loose[member] == 0:
			ship.loose[member] = 1
			_loosened[member] = ship.time
			ship.note(member, ShipLog.LOOSE, course.x, felt, _wrench[member] >= felt)
			_hang_loose(member)
	if worst_share < 1.0:
		return
	ship.cut_loose(worst)
	ship.note(worst, ShipLog.LOST, course.x, worst_felt, _wrench[worst] >= worst_felt)
	_wrench.erase(worst)
	_come_apart(worst)


## The share of what a part can take at which its lashings start to work
## loose. Knots that grip well take more. Glue never works loose at all.
func _loosens_at(member: int) -> float:
	var ties: Array[Binder] = ship.ties_on(member)
	var grip: float = 0.0
	var brittle: int = 0
	for tie: Binder in ties:
		grip += tie.grip if tie != null else 1.0
		brittle += 1 if tie != null and tie.brittle else 0
	if ties.is_empty():
		return tuning.loosen_share
	if brittle == ties.size():
		return INF
	return minf(tuning.loosen_share * grip / float(ties.size()), 0.95)


## The kid's fingers: lifting the boat out and setting it back works the
## worst held part loose. Gives that part, or -1 when there is nothing to loosen.
func handle() -> int:
	var worst: int = -1
	var least: float = INF
	for member: int in members:
		if ship.loose[member] == 0 and members.size() > 1 and _loosens_at(member) < INF and _holds(member) < least:
			least = _holds(member)
			worst = member
	if worst >= 0:
		ship.loose[worst] = 1
		_loosened[worst] = -INF
		_hang_loose(worst)
	return worst


## Shows a part that has just worked loose hanging askew.
func _hang_loose(member: int) -> void:
	var look: Node3D = _looks.get(member)
	if look != null:
		PartLook.show_loose(
			look, Transform3D(ship.design.basis(member), _offsets[member]), true, member, tuning.loose_lean
		)
	loosened.emit(member)


## How hard a knock a part's lashings can take.
func _holds(member: int) -> float:
	var kind: BoatPart = ship.design.kinds[member]
	var ties: Array[Binder] = ship.ties_on(member)
	var lashings: int = clampi(ties.size(), 1, 4)
	var holds: float = kind.strength * (1.0 + tuning.lashing_share * float(lashings - 1))
	# As strong as what it is tied on with, taking all its lashings together.
	var tie_strength: float = 0.0
	for tie: Binder in ties:
		tie_strength += tie.strength if tie != null else 1.0
	if not ties.is_empty():
		holds *= tie_strength / float(ties.size())
	# The knock that works a lashing loose does not also get to tear it off:
	# it takes the next one to do that.
	if ship.loose[member] != 0 and ship.time - _loosened.get(member, -INF) >= tuning.loose_grace:
		holds *= tuning.loose_strength
	return holds


## After a lashing goes: whatever no longer hangs together floats off by itself.
func _come_apart(torn: int = -1) -> void:
	var groups: Array[PackedInt32Array] = ship.design.groups(members, ship.holding)
	if groups.size() < 2:
		return
	var here: Transform3D = global_transform
	var frame: Vector3 = _frame
	# The biggest piece is still the boat. Between pieces the same size, it
	# is not the one with the part that was just torn off.
	var keep: int = 0
	for index: int in groups.size():
		var bigger: bool = groups[index].size() > groups[keep].size()
		var as_big: bool = groups[index].size() == groups[keep].size()
		if bigger or (as_big and groups[keep].has(torn) and not groups[index].has(torn)):
			keep = index
	members = groups[keep]
	for index: int in groups.size():
		if index == keep:
			continue
		var piece: BuiltBoat = BuiltBoat.new()
		piece.tuning = tuning
		piece.flow = flow
		piece.ship = ship
		piece.members = groups[index]
		piece.is_main = false
		# A piece that has broken away never ends the run.
		piece.finished = true
		piece._is_torn = true
		piece._torn_from = here
		piece._torn_frame = frame
		piece.linear_velocity = linear_velocity
		piece.angular_velocity = angular_velocity
		for member: int in groups[index]:
			ship.gone[member] = 1
		get_parent().add_child(piece)
		piece.reset_physics_interpolation()
		# It tears away with a splash and a shove of its own.
		flow.splash(piece.global_position, tuning.break_splash_reach, tuning.break_splash_depth)
		var away: Vector3 = (piece.global_position - global_position).slide(Vector3.UP)
		if away.length() > 0.001:
			piece.linear_velocity += away.normalized() * tuning.break_kick
		broke.emit(piece)
	_assemble()
