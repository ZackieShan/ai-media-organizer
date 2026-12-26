class_name BoatDesign
extends RefCounted
## A boat as the kid laid it out on the bench: which parts, where, and
## turned which way. Parts put down later lie on top of the ones they
## cross. Wherever two parts touch they are lashed together.
##
## Spots are in metres on the bench. X is to starboard, Y is toward the bow.

## Parts lying this close count as touching, and get lashed.
const TOUCH: float = 0.0015

var kinds: Array[BoatPart] = []
var spots: PackedVector2Array = PackedVector2Array()
## How far each part is turned, clockwise from pointing at the bow.
var turns: PackedFloat32Array = PackedFloat32Array()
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
## What each of those lashings is made with: whatever the upper of the two
## parts was tied on with. Worked out by [method settle].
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


func add(kind: BoatPart, spot: Vector2, turn: float, tie: Binder = null) -> int:
	kinds.append(kind)
	spots.append(spot)
	turns.append(turn)
	ties.append(tie)
	loose.append(0)
	settle()
	return kinds.size() - 1


func remove(index: int) -> void:
	kinds.remove_at(index)
	spots.remove_at(index)
	turns.remove_at(index)
	ties.remove_at(index)
	loose.remove_at(index)
	settle()


## Lifts a part off and puts it back down on top of everything else, tied
## on afresh with this.
func bring_to_top(index: int, tie: Binder) -> int:
	var kind: BoatPart = kinds[index]
	var spot: Vector2 = spots[index]
	var turn: float = turns[index]
	remove(index)
	return add(kind, spot, turn, tie)


func clear() -> void:
	kinds.clear()
	spots.clear()
	turns.clear()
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
	twin.ties = ties.duplicate()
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


## The design as plain data, to write to a player's file.
func to_data(tuning: Tuning) -> Dictionary:
	var parts: Array[Dictionary] = []
	for index: int in count():
		parts.append({
			"kind": String(tuning.part_id(kinds[index])), "x": spots[index].x, "y": spots[index].y, "turn": turns[index],
			"tie": String(tuning.binder_id(ties[index])),
		})
	return {"name": name, "voyages": voyages, "drains": drains, "cred": cred, "best": best, "parts": parts}


## A design read back from a player's file. Parts of a kind the game no longer has are left out.
static func from_data(data: Dictionary, tuning: Tuning) -> BoatDesign:
	var design: BoatDesign = BoatDesign.new()
	design.name = str(data.get("name", ""))
	design.voyages = int(data.get("voyages", 0))
	design.drains = int(data.get("drains", 0))
	design.cred = int(data.get("cred", 0))
	design.best = float(data.get("best", 0.0))
	for part: Variant in data.get("parts", []):
		if not part is Dictionary:
			continue
		var kind: BoatPart = tuning.parts.get(StringName(str(part.get("kind", ""))))
		if kind == null:
			continue
		design.kinds.append(kind)
		design.spots.append(Vector2(float(part.get("x", 0.0)), float(part.get("y", 0.0))))
		design.turns.append(float(part.get("turn", 0.0)))
		design.ties.append(tuning.binders.get(StringName(str(part.get("tie", "")))))
		design.loose.append(0)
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
	var pair: Vector2i = lashings[index]
	var shared: Array[PackedVector2Array] = Geometry2D.intersect_polygons(outline(pair.x, TOUCH), outline(pair.y, TOUCH))
	var at: Vector2 = (spots[pair.x] + spots[pair.y]) * 0.5
	if not shared.is_empty():
		at = Vector2.ZERO
		for corner: Vector2 in shared[0]:
			at += corner
		at /= float(shared[0].size())
	var height: float = maxf(bottoms[pair.x], bottoms[pair.y])
	if is_equal_approx(bottoms[pair.x], bottoms[pair.y]):
		height += minf(kinds[pair.x].height, kinds[pair.y].height) * 0.5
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
	var placed: PackedVector2Array = kinds[index].outline(grow)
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
	lashing_ties.clear()
	untied = 0
	var spent: Dictionary[Binder, int] = {}
	var outlines: Array[PackedVector2Array] = []
	for index: int in count():
		outlines.append(outline(index, TOUCH))
		var rests_at: float = 0.0
		for below: int in index:
			if Geometry2D.intersect_polygons(outlines[index], outlines[below]).is_empty():
				continue
			var tie: Binder = ties[index]
			if tie == null or spent.get(tie, 0) < tie.supply:
				lashings.append(Vector2i(below, index))
				lashing_ties.append(tie)
				spent[tie] = spent.get(tie, 0) + 1
			else:
				untied += 1
			if _crosses(index, below):
				rests_at = maxf(rests_at, bottoms[below] + kinds[below].height)
		bottoms[index] = rests_at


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
	return Vector3(spots[index].x, bottoms[index] + kinds[index].height * 0.5, -spots[index].y)


## How a part is turned in the boat's own space.
func basis(index: int) -> Basis:
	return Basis(Vector3.UP, -turns[index])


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
