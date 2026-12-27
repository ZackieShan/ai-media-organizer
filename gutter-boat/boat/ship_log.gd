class_name ShipLog
extends RefCounted
## What has happened to a built boat on its run, part by part. Every piece
## of the boat, including pieces that have broken away, writes to the same
## log, and the report at the end of the run is read from it.

## The part was knocked off and is gone.
const LOST: StringName = &"lost"
## The part took a hard knock and its lashings are loose, but it held.
const LOOSE: StringName = &"loose"
## The bottle cap filled with water.
const SWAMPED: StringName = &"swamped"
## A part melted or dissolved away to nothing.
const MELTED: StringName = &"melted"
## A part fell into a sodden clump.
const CLUMPED: StringName = &"clumped"
## A flame that went out.
const SNUFFED: StringName = &"snuffed"
## A parasol that the wind turned inside out.
const FLIPPED: StringName = &"flipped"
## A paper sail or parasol that the wind tore to rags.
const TATTERED: StringName = &"tattered"
## A passenger or a candle that the wind pushed over.
const TIPPED: StringName = &"tipped"
## A sail that the wind pulled out of its lashings, mast and all.
const BLOWN_OFF: StringName = &"blown_off"

## Why a lashing let go. Written on the events of parts that came off.
## Wet tape came unstuck.
const PEELED: StringName = &"peeled"
## A knot that had been worked on long enough came undone.
const SLIPPED: StringName = &"slipped"
## The lashing held, and the wet paper it was holding tore.
const TORE: StringName = &"tore"
## What it was holding melted or dissolved out of it.
const SHRANK: StringName = &"shrank"
## Glue hit hard enough to snap.
const SNAPPED: StringName = &"snapped"

var design: BoatDesign = null
## The lashings still holding.
var holding: Array[Vector2i] = []
## What each lashing was made with.
var tie_of: Dictionary[Vector2i, Binder] = {}
## How many times the kid had to lift the boat back into the water.
var nudges: int = 0
## How many of those lifts worked a lashing loose.
var fumbled: int = 0
## How soaked each part is, from 0 to 1.
var soak: PackedFloat32Array = PackedFloat32Array()
## True for each open part that has filled with water.
var flooded: PackedByteArray = PackedByteArray()
## True for each part whose lashings have been knocked loose.
var loose: PackedByteArray = PackedByteArray()
## How far the knots holding each part on have worked loose, from 0
## (fresh) to 1 (undone). Only string works loose.
var slack: PackedFloat32Array = PackedFloat32Array()
## How wet each lashing that minds the wet has got, from 0 to 1 (soaked).
var joint_wet: Dictionary[Vector2i, float] = {}
## For each part that had a lashing let go for a reason of its own, the
## last such reason: one of PEELED, SLIPPED, TORE, SHRANK and SNAPPED.
var cause: Dictionary[int, StringName] = {}
## True for each part no longer on the main hull.
var gone: PackedByteArray = PackedByteArray()
## How much of each part has melted or dissolved away, from 0 to 1.
var melted: PackedFloat32Array = PackedFloat32Array()
## True for each part that has fallen into a clump.
var clumped: PackedByteArray = PackedByteArray()
## 1 for each candle that is still alight.
var lit: PackedByteArray = PackedByteArray()
## 1 for each parasol that has been blown inside out.
var flipped: PackedByteArray = PackedByteArray()
## 1 for each paper sail or parasol that the wind has torn to rags.
var tattered: PackedByteArray = PackedByteArray()
## 1 for each passenger or candle that has been pushed over.
var tipped: PackedByteArray = PackedByteArray()
## What happened, in order. Each is {part, what, distance, time, knock,
## by_water, why}. "why" is empty unless a lashing let go for a reason of
## its own: one of PEELED, SLIPPED, TORE, SHRANK and SNAPPED.
var events: Array[Dictionary] = []
## Seconds since launch.
var time: float = 0.0
## The hardest knock the main hull has taken.
var worst_knock: float = 0.0
## The hardest the water has wrenched at any part of the main hull.
var worst_wrench: float = 0.0
var top_speed: float = 0.0
## How far down the block the main hull got.
var distance: float = 0.0


func _init(from: BoatDesign) -> void:
	design = from
	holding = from.lashings.duplicate()
	for index: int in from.lashings.size():
		tie_of[from.lashings[index]] = from.lashing_ties[index]
	soak.resize(from.count())
	flooded.resize(from.count())
	loose = from.loose.duplicate()
	loose.resize(from.count())
	slack.resize(from.count())
	gone.resize(from.count())
	melted.resize(from.count())
	clumped.resize(from.count())
	lit.resize(from.count())
	flipped.resize(from.count())
	tattered.resize(from.count())
	tipped.resize(from.count())
	for index: int in from.count():
		# A candle lying down or on its head is not alight.
		lit[index] = 1 if from.kinds[index].burns and from.ways[index] == 0 else 0


func note(
	part: int, what: StringName, at_distance: float, knock: float = 0.0, by_water: bool = true, why: StringName = &"",
) -> void:
	events.append({
		"part": part, "what": what, "distance": at_distance, "time": time, "knock": knock, "by_water": by_water, "why": why,
	})


## The design as it stands after the run: what is still on the hull, with
## what was knocked loose marked. Also gives what was lost, as
## [kind, spot, turn] for each, so the bench can show where it went.
func what_is_left(lost: Array[Array]) -> BoatDesign:
	var left: BoatDesign = BoatDesign.new()
	var kept: Dictionary[int, int] = {}
	for part: int in design.count():
		if gone[part] != 0 or clumped[part] != 0 or tattered[part] != 0:
			lost.append([design.kinds[part], design.spots[part], design.turns[part], design.ways[part]])
			continue
		var index: int = left.add(design.kinds[part], design.spots[part], design.turns[part], design.ties[part], design.ways[part])
		kept[part] = index
		left.loose[index] = loose[part]
	for pair: Vector2i in design.painted:
		if kept.has(pair.x) and kept.has(pair.y):
			left.painted[Vector2i(kept[pair.x], kept[pair.y])] = design.painted[pair]
	left.settle()
	left.take_record(design)
	return left


## How many lashings are still holding this part on.
func lashings_on(part: int) -> int:
	var total: int = 0
	for lashing: Vector2i in holding:
		if lashing.x == part or lashing.y == part:
			total += 1
	return total


## What the lashings still holding a part on are made with.
func ties_on(part: int) -> Array[Binder]:
	var found: Array[Binder] = []
	for lashing: Vector2i in holding:
		if lashing.x == part or lashing.y == part:
			found.append(tie_of.get(lashing))
	return found


## Cuts every lashing on a part.
func cut_loose(part: int) -> void:
	holding = holding.filter(func(lashing: Vector2i) -> bool: return lashing.x != part and lashing.y != part)


## Cuts one lashing.
func let_go(lashing: Vector2i) -> void:
	holding.erase(lashing)


## Why a part that came off did, or empty if it was simply knocked or torn off.
func why_lost(part: int) -> StringName:
	return cause.get(part, &"")


## How many parts made it to the end still on the hull.
func kept() -> int:
	return gone.count(0)
