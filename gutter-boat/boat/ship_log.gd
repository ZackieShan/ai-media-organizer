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
## What happened, in order. Each is {part, what, distance, time, knock, by_water}.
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


func note(part: int, what: StringName, at_distance: float, knock: float = 0.0, by_water: bool = true) -> void:
	events.append({
		"part": part, "what": what, "distance": at_distance, "time": time, "knock": knock, "by_water": by_water,
	})


## The design as it stands after the run: what is still on the hull, with
## what was knocked loose marked. Also gives what was lost, as
## [kind, spot, turn] for each, so the bench can show where it went.
func what_is_left(lost: Array[Array]) -> BoatDesign:
	var left: BoatDesign = BoatDesign.new()
	for part: int in design.count():
		if gone[part] != 0 or clumped[part] != 0 or tattered[part] != 0:
			lost.append([design.kinds[part], design.spots[part], design.turns[part], design.ways[part]])
			continue
		var index: int = left.add(design.kinds[part], design.spots[part], design.turns[part], design.ties[part], design.ways[part])
		left.loose[index] = loose[part]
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


## How many parts made it to the end still on the hull.
func kept() -> int:
	return gone.count(0)
