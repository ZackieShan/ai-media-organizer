class_name BoatDesign
extends RefCounted
## A boat as the kid laid it out on the bench: which parts, where, and
## turned which way. Parts put down later lie on top of the ones they
## cross. Wherever two parts touch they are lashed together.
##
## Spots are in metres on the bench. X is to starboard, Y is toward the bow.

## Parts lying this close count as touching, and get lashed.
const TOUCH: float = 0.0015
## How far apart, up and down, two parts can be and still be tied together.
const REACH: float = 0.004

var kinds: Array[BoatPart] = []
var spots: PackedVector2Array = PackedVector2Array()
## How far each part is turned, clockwise from pointing at the bow.
var turns: PackedFloat32Array = PackedFloat32Array()
## Which of the six ways up each part is set down (see BoatPart.WAYS_UP).
var ways: PackedByteArray = PackedByteArray()
## True for each part whose lashings were knocked loose on the last run and
## have not been seen to. Picking a part up and setting it down ties it afresh.
var loose: PackedByteArray = PackedByteArray()
## What each part was tied or stuck on with. Empty means plain thread
## that weighs nothing.
var ties: Array[Binder] = []
## Height of the underside of each part above the bench. Worked out by [method settle].
var bottoms: PackedFloat32Array = PackedFloat32Array()
## Pairs of parts that are lashed together. Worked out by [method settle].
var lashings: Array[Vector2i] = []
## Each physical contact, including ones with no supplies left. The overlap
## polygon lets the builder paint the whole seam, even on a long pair of sticks.
var contacts: Dictionary[Vector2i, PackedVector2Array] = {}
## Hand-applied materials override the default on the upper part per joint.
var painted: Dictionary[Vector2i, Binder] = {}
## What each of those lashings is made with. Worked out by [method settle].
var lashing_ties: Array[Binder] = []
## How many places parts touch but are not tied, because what the upper one
## was to be tied with has run out. Worked out by [method settle].
var untied: int = 0
## The boat's name, once it has one, and its record: runs, storm drains
## reached, street cred earned and its quickest run in seconds.
var name: String = ""
var voyages: int = 0
var drains: int = 0
var cred: int = 0
var best: float = 0.0


func count() -> int:
	return kinds.size()


func add(kind: BoatPart, spot: Vector2, turn: float, tie: Binder = null, way_up: int = 0) -> int:
	kinds.append(kind)
	spots.append(spot)
	turns.append(turn)
	ways.append(way_up)
	ties.append(tie)
	loose.append(0)
	settle()
	return kinds.size() - 1


func remove(index: int) -> void:
	var kept: Dictionary[Vector2i, Binder] = {}
	for pair: Vector2i in painted:
		if pair.x != index and pair.y != index:
			var shift := Vector2i(int(pair.x > index), int(pair.y > index))
			kept[pair - shift] = painted[pair]
	painted = kept
	kinds.remove_at(index)
	spots.remove_at(index)
	turns.remove_at(index)
	ways.remove_at(index)
	ties.remove_at(index)
	loose.remove_at(index)
	settle()


## Lifts a part off and puts it back down on top of everything else, tied
## on afresh with this.
func bring_to_top(index: int, tie: Binder) -> int:
	var kind: BoatPart = kinds[index]
	var spot: Vector2 = spots[index]
	var turn: float = turns[index]
	var way_up: int = ways[index]
	var moved: Dictionary[Vector2i, Binder] = {}
	for pair: Vector2i in painted:
		if pair.x == index or pair.y == index:
			var other: int = pair.y if pair.x == index else pair.x
			moved[Vector2i(other - int(other > index), count() - 1)] = painted[pair]
	remove(index)
	painted.merge(moved)
	return add(kind, spot, turn, tie, way_up)


func clear() -> void:
	kinds.clear()
	painted.clear()
	spots.clear()
	turns.clear()
	ways.clear()
	ties.clear()
	loose.clear()
	name = ""
	voyages = 0
	drains = 0
	cred = 0
	best = 0.0
	settle()


func copy() -> BoatDesign:
	var twin: BoatDesign = BoatDesign.new()
	twin.kinds = kinds.duplicate()
	twin.spots = spots.duplicate()
	twin.turns = turns.duplicate()
	twin.ways = ways.duplicate()
	twin.ties = ties.duplicate()
	twin.painted = painted.duplicate()
	twin.loose = loose.duplicate()
	twin.take_record(self)
	twin.settle()
	return twin


## Takes on another design's name and record.
func take_record(from: BoatDesign) -> void:
	name = from.name
	voyages = from.voyages
	drains = from.drains
	cred = from.cred
	best = from.best


## The design as plain data, to write to a player's file. With
## [param as_it_lies], lashings that have worked loose are written down as
## loose: that is for the boat on the bench, which comes back just as it
## was left. A boat in the hall of fame is written without, and so is seen
## to before it sails again.
func to_data(tuning: Tuning, as_it_lies: bool = false) -> Dictionary:
	var parts: Array[Dictionary] = []
	for index: int in count():
		parts.append({
			"kind": String(tuning.part_id(kinds[index])), "x": spots[index].x, "y": spots[index].y, "turn": turns[index],
			"way": ways[index], "tie": String(tuning.binder_id(ties[index])),
		})
		if not painted.is_empty():
			parts[index]["id"] = index
		if as_it_lies and loose[index] != 0:
			parts[index]["loose"] = 1
	var joins: Array[Dictionary] = []
	for pair: Vector2i in painted:
		joins.append({"a": pair.x, "b": pair.y, "tie": String(tuning.binder_id(painted[pair]))})
	return {"name": name, "voyages": voyages, "drains": drains, "cred": cred, "best": best, "parts": parts, "joins": joins}


## A design read back from a player's file. Parts of a kind the game no
## longer has are left out, and anything in the file that is not what it
## should be is read as nothing, so a file somebody has been at by hand
## still opens.
static func from_data(data: Dictionary, tuning: Tuning) -> BoatDesign:
	# A number out of the file, or 0 for anything that is not one.
	var number: Callable = func(value: Variant) -> float:
		return float(value) if value is float or value is int or value is bool else 0.0
	var design: BoatDesign = BoatDesign.new()
	design.name = str(data.get("name", ""))
	design.voyages = int(number.call(data.get("voyages")))
	design.drains = int(number.call(data.get("drains")))
	design.cred = int(number.call(data.get("cred")))
	design.best = number.call(data.get("best"))
	# Pocket filtering may have removed parts before loading this boat.
	var ids: Dictionary[int, int] = {}
	var listed: Variant = data.get("parts")
	for part: Variant in (listed if listed is Array else []):
		if not part is Dictionary:
			continue
		var kind: BoatPart = tuning.parts.get(StringName(str(part.get("kind", ""))))
		if kind == null:
			continue
		if part.has("id"):
			ids[int(number.call(part.id))] = design.count()
		design.kinds.append(kind)
		design.spots.append(Vector2(number.call(part.get("x")), number.call(part.get("y"))))
		design.turns.append(number.call(part.get("turn")))
		design.ways.append(clampi(int(number.call(part.get("way"))), 0, BoatPart.WAYS_UP.size() - 1))
		design.ties.append(tuning.binders.get(StringName(str(part.get("tie", "")))))
		design.loose.append(1 if number.call(part.get("loose")) != 0.0 else 0)
	var joins: Variant = data.get("joins")
	for joint: Variant in (joins if joins is Array else []):
		if not joint is Dictionary:
			continue
		var a: int = ids.get(int(number.call(joint.get("a", -1))), -1)
		var b: int = ids.get(int(number.call(joint.get("b", -1))), -1)
		var tie: Binder = tuning.binders.get(StringName(str(joint.get("tie", ""))))
		if a >= 0 and b > a and tie != null:
			design.painted[Vector2i(a, b)] = tie
	design.settle()
	return design


## Total dry weight, in kilograms.
func weight() -> float:
	var total: float = 0.0
	for kind: BoatPart in kinds:
		total += kind.weight
	for tie: Binder in lashing_ties:
		if tie != null:
			total += tie.weight
	return total


## How many lashings are made with this.
func used_tie(tie: Binder) -> int:
	return lashing_ties.count(tie)


## Where a lashing is, as a point in the boat like [method middle].
func lashing_spot(index: int) -> Vector3:
	return contact_spot(lashings[index])


func contact_spot(pair: Vector2i) -> Vector3:
	var at := Vector2.ZERO
	for corner: Vector2 in contacts[pair]:
		at += corner
	at /= float(contacts[pair].size())
	var height: float = maxf(bottoms[pair.x], bottoms[pair.y])
	if is_equal_approx(bottoms[pair.x], bottoms[pair.y]):
		height += minf(tall(pair.x), tall(pair.y)) * 0.5
	return Vector3(at.x, height, -at.y)


## Most weight of water the boat can push aside, in kilograms.
func carries() -> float:
	var total: float = 0.0
	for kind: BoatPart in kinds:
		total += kind.displaced(false) * 1000.0
	return total


## How many parts of this kind the design uses.
func used(kind: BoatPart) -> int:
	return kinds.count(kind)


## The outline of a part where it lies on the bench.
func outline(index: int, grow: float = 0.0) -> PackedVector2Array:
	var placed: PackedVector2Array = kinds[index].outline(grow, ways[index])
	var turn: Transform2D = Transform2D(-turns[index], spots[index])
	for corner: int in placed.size():
		placed[corner] = turn * placed[corner]
	return placed


## The topmost part under a spot on the bench, or -1.
func part_at(spot: Vector2) -> int:
	var found: int = -1
	for index: int in count():
		if Geometry2D.is_point_in_polygon(spot, outline(index, 0.003)):
			if found < 0 or bottoms[index] >= bottoms[found]:
				found = index
	return found


## Works out which parts lie on which, and what is lashed to what.
func settle() -> void:
	bottoms.resize(count())
	lashings.clear()
	contacts.clear()
	lashing_ties.clear()
	untied = 0
	var spent: Dictionary[Binder, int] = {}
	var outlines: Array[PackedVector2Array] = []
	for index: int in count():
		outlines.append(outline(index, TOUCH))
		var rests_at: float = 0.0
		var over: Dictionary[int, PackedVector2Array] = {}
		for below: int in index:
			var shared := Geometry2D.intersect_polygons(outlines[index], outlines[below])
			if shared.is_empty():
				continue
			over[below] = shared[0]
			if _crosses(index, below):
				rests_at = maxf(rests_at, bottoms[below] + tall(below))
		bottoms[index] = rests_at
		# It is tied to what it touches, and through anything thin, but not to
		# the bottom of a stack it only sits on top of.
		for below: int in over:
			if bottoms[below] + tall(below) < rests_at - REACH or bottoms[below] > rests_at + tall(index) + REACH:
				continue
			contacts[Vector2i(below, index)] = over[below]
	for pair: Vector2i in painted.keys():
		if not contacts.has(pair):
			painted.erase(pair)
	# Reserve hand-placed material first. Automatic ties cannot steal
	# the last strip of tape when a new part lands earlier in the stack.
	for pair: Vector2i in painted.keys():
		var tie: Binder = painted[pair]
		if spent.get(tie, 0) < tie.supply:
			spent[tie] = spent.get(tie, 0) + 1
		else:
			painted.erase(pair)
	for pair: Vector2i in contacts:
		var tie: Binder = painted.get(pair, ties[pair.y])
		if not painted.has(pair) and tie != null:
			if spent.get(tie, 0) >= tie.supply:
				untied += 1
				continue
			spent[tie] = spent.get(tie, 0) + 1
		lashings.append(pair)
		lashing_ties.append(tie)


func has_binding(pair: Vector2i, tie: Binder) -> bool:
	return painted.get(pair, ties[pair.y]) == tie and lashings.has(pair)


## Commit one stroke, charging only for distinct new joins in drag order.
func bind_contacts(pairs: Array[Vector2i], tie: Binder) -> int:
	var left: int = tie.supply - used_tie(tie)
	var changed: int = 0
	for pair: Vector2i in pairs:
		if not contacts.has(pair):
			continue
		if painted.get(pair) == tie:
			if loose[pair.x] == 0 and loose[pair.y] == 0:
				continue
		elif not has_binding(pair, tie):
			if left <= 0:
				continue
			left -= 1
		painted[pair] = tie
		loose[pair.x] = 0
		loose[pair.y] = 0
		changed += 1
	if changed > 0:
		settle()
	return changed


## Splits a set of parts into the groups that still hang together, given the
## lashings that are still holding. Biggest group first.
func groups(members: PackedInt32Array, holding: Array[Vector2i]) -> Array[PackedInt32Array]:
	var group_of: Dictionary[int, int] = {}
	for member: int in members:
		group_of[member] = member
	for lashing: Vector2i in holding:
		if not group_of.has(lashing.x) or not group_of.has(lashing.y):
			continue
		var from: int = group_of[lashing.y]
		var to: int = group_of[lashing.x]
		if from == to:
			continue
		for member: int in members:
			if group_of[member] == from:
				group_of[member] = to
	var sorted: Dictionary[int, PackedInt32Array] = {}
	for member: int in members:
		var group: int = group_of[member]
		if not sorted.has(group):
			sorted[group] = PackedInt32Array()
		sorted[group].append(member)
	var result: Array[PackedInt32Array] = []
	result.assign(sorted.values())
	result.sort_custom(func(a: PackedInt32Array, b: PackedInt32Array) -> bool: return a.size() > b.size())
	return result


## Where the middle of a part is in the boat's own space, before the boat
## is balanced: X to starboard, Y up from the bench, -Z toward the bow.
func middle(index: int) -> Vector3:
	return Vector3(spots[index].x, bottoms[index] + tall(index) * 0.5, -spots[index].y)


## How a part is turned in the boat's own space: set down one of the six
## ways up, then turned on the bench.
func basis(index: int) -> Basis:
	return Basis(Vector3.UP, -turns[index]) * BoatPart.WAYS_UP[ways[index]]


## How tall a part stands, the way up it is.
func tall(index: int) -> float:
	return kinds[index].extent(ways[index]).y


## How far across, how tall and how long a part is, the way up it is.
func extent(index: int) -> Vector3:
	return kinds[index].extent(ways[index])


## Rolls a part a quarter turn about its own length, or tips it a quarter
## turn end over end: [param about] is Vector3.BACK to roll and
## Vector3.RIGHT to tip.
func tip(index: int, about: Vector3) -> void:
	var sits: Array = BoatPart.way_up_of(basis(index) * Basis(about, PI * 0.5))
	ways[index] = sits[0]
	turns[index] = sits[1]
	settle()


## True if a cup's mouth is glued shut against another part, so that it
## cannot fill: a bottle cap stuck rim down onto another, or with a lid
## stuck over it. Only something watertight seals, and only if it covers
## the mouth. [param holding] is the lashings that have not let go.
func is_sealed(index: int, holding: Array[Vector2i] = lashings) -> bool:
	if not kinds[index].swamps or ways[index] > BoatPart.UPSIDE_DOWN:
		return false
	var mouth_up: bool = ways[index] == 0
	var mine: PackedVector2Array = outline(index)
	var mouth: float = _area(mine)
	for at: int in lashings.size():
		var pair: Vector2i = lashings[at]
		var tie: Binder = lashing_ties[at]
		if tie == null or not tie.seals or not holding.has(pair) or (pair.x != index and pair.y != index):
			continue
		var other: int = pair.y if pair.x == index else pair.x
		# The lid has to be on the side the mouth is.
		var is_above: bool = bottoms[other] >= bottoms[index] + tall(index) - 0.0005
		var is_below: bool = bottoms[other] + tall(other) <= bottoms[index] + 0.0005
		if (mouth_up and not is_above) or (not mouth_up and not is_below):
			continue
		var covered: float = 0.0
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(mine, outline(other)):
			covered += _area(piece)
		if covered >= mouth * 0.8:
			return true
	return false


## The area inside an outline.
func _area(of: PackedVector2Array) -> float:
	var twice: float = 0.0
	for corner: int in of.size():
		var next: Vector2 = of[(corner + 1) % of.size()]
		twice += of[corner].x * next.y - next.x * of[corner].y
	return absf(twice) * 0.5


## True if one part really lies across another, and is not just alongside it.
func _crosses(upper: int, lower: int) -> bool:
	return not Geometry2D.intersect_polygons(outline(upper, -TOUCH), outline(lower, -TOUCH)).is_empty()


## A raft to start from: five twigs side by side, two lolly sticks across
## them, and a leaf for a sail.
static func starter(tuning: Tuning) -> BoatDesign:
	var design: BoatDesign = BoatDesign.new()
	var twig: BoatPart = tuning.part(&"twig")
	var stick: BoatPart = tuning.part(&"lolly_stick")
	var sail: BoatPart = tuning.part(&"leaf_sail")
	var twine: Binder = tuning.binder(&"butcher_twine")
	if twig == null:
		return design
	for index: int in 5:
		design.add(twig, Vector2((float(index) - 2.0) * (twig.width + 0.001), 0.0), 0.0, twine)
	if stick != null:
		design.add(stick, Vector2(0.0, 0.028), PI * 0.5, twine)
		design.add(stick, Vector2(0.0, -0.028), PI * 0.5, twine)
	if sail != null:
		design.add(sail, Vector2(0.0, 0.028), 0.0, twine)
	return design
