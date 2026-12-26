class_name BoatPart
extends Resource
## One kind of thing a kid can build a boat out of, as plain data: a twig, a
## matchstick, a bottle cap. Everything is at its real size and weight.
##
## New kinds are added by creating more of these in tuning.tres. No boat
## code needs to change.

enum Shape {
	## A round stick lying down: a twig, a matchstick.
	STICK,
	## A flat strip: a lolly stick.
	PLANK,
	## A little open cup: a bottle cap. Floats like a hull until water gets in.
	CAP,
	## A short fat cylinder lying down: a cork.
	CORK,
	## Something thin standing up on a short mast: a leaf for a sail.
	SAIL,
}

## How hard a kind of part is to come by.
enum Rarity { COMMON, UNCOMMON, RARE, SUPER_RARE }

const RARITY_WORDS: Array[String] = ["Common", "Uncommon", "Rare", "Super rare"]

## Name shown on the build bench and in the report.
@export var display_name: String = "Part"
@export var shape: Shape = Shape.STICK
## How long it is, along its own length.
@export_range(0.005, 0.3, 0.0005, "suffix:m") var length: float = 0.09
## How wide it is, lying on the bench.
@export_range(0.001, 0.1, 0.0005, "suffix:m") var width: float = 0.007
## How tall it stands off the bench.
@export_range(0.001, 0.1, 0.0005, "suffix:m") var height: float = 0.007
## Dry weight.
@export_range(0.00005, 0.1, 0.00005, "suffix:kg") var weight: float = 0.002
## Volume of water it pushes aside when pushed right under, in cubic
## centimetres. For a solid thing that is all of it. For a bottle cap it is
## the hollow, for as long as the hollow stays dry.
@export_range(0.0, 200.0, 0.01, "suffix:cm³") var displaces: float = 3.5
## True for something open on top that fills up if water comes over its rim.
@export var swamps: bool = false
## How fast it soaks while wet, from 0 (never: plastic, cork) upward.
@export_range(0.0, 0.2, 0.001, "suffix:/s") var soak_rate: float = 0.0
## How much heavier it is soaked through, as a share of its dry weight.
@export_range(0.0, 15.0, 0.05) var soak_gain: float = 0.5
## How hard a knock its lashings take before it comes off: the sudden
## change in speed, in metres a second. More lashings hold it better.
@export_range(0.05, 5.0, 0.05, "suffix:m/s") var strength: float = 0.8
## Area it shows to a breath of air, standing up. Only a sail has any to speak of.
@export_range(0.0, 0.02, 0.0001, "suffix:m²") var sail_area: float = 0.0
@export var color: Color = Color(0.5, 0.36, 0.22)
## A different look for the same shape: "straw" for a stick, "walnut"
## for a cap, "feather" for a sail. Empty for the plain one.
@export var look: StringName = &""
## How many of these the kid has in a pocket at the start of a day.
@export_range(0, 60, 1) var pocket: int = 10
## A pocketful every day, from the first day. If not, each one has to be
## won, found or given, is kept for good, and is gone if it is lost.
@export var from_the_start: bool = true
## Something from the kitchen: once the kid has had one, there is a
## pocketful every day.
@export var comes_daily: bool = false
## How hard it is to come by. Rarer kinds turn up less often.
@export var rarity: Rarity = Rarity.COMMON
## How likely one of these is to turn up floating in a gutter, against the others.
@export_range(0.0, 10.0, 0.1) var find_chance: float = 1.0


@export_group("Changes in the water")
## The wet creeps through it from wherever it touches water or something
## wet, and it shows: paper, tissue.
@export var wicks: bool = false
## It falls into a sodden clump once it is soaked through, which pushes
## aside next to nothing and catches no wind: tissue paper.
@export var clumps: bool = false
## How fast it melts or dissolves in the water, as a share of itself each
## second. Nought for things that last.
@export_range(0.0, 1.0, 0.001, "suffix:/s") var melt_rate: float = 0.0
## How fast it goes out of the water, as a share of that. An ice cube
## melts in the air too, slowly. A sugar cube only in the rain.
@export_range(0.0, 1.0, 0.01) var melt_dry: float = 0.0
## The word for how it went: "melted", "dissolved", "was used up".
@export var melt_word: String = "melted"
## How hard it drives the boat along while it lasts, in newtons: a sliver
## of soap, spreading on the water behind it.
@export_range(0.0, 0.05, 0.0001, "suffix:N") var push: float = 0.0
## One thing a kid can learn from it, said on the bench and in the report.
@export_multiline var lesson: String = ""


## True for a kind that comes by the pocketful every day, and is not counted one by one.
func is_daily() -> bool:
	return from_the_start or comes_daily


## "Rare", "Common" and so on.
func rarity_word() -> String:
	return RARITY_WORDS[rarity]


## Volume of water it pushes aside right now, in cubic metres.
## [param left] is how much of it there still is, for something that
## melts. [param clumped] is true for tissue that has fallen into a clump.
func displaced(flooded: bool, left: float = 1.0, clumped: bool = false) -> float:
	if swamps and flooded:
		# Full of water, only the stuff it is made of pushes any aside.
		return weight / 950.0
	if clumped:
		# A sodden clump: a little heavier than the water it pushes aside.
		return weight * (1.0 + soak_gain) / 1040.0
	return displaces * 0.000001 * left


## Its outline lying on the bench, around its own middle, before it is turned.
func outline(grow: float = 0.0) -> PackedVector2Array:
	var half_width: float = width * 0.5 + grow
	var half_length: float = length * 0.5 + grow
	if shape == Shape.CAP:
		var round_outline: PackedVector2Array = PackedVector2Array()
		for corner: int in 10:
			var angle: float = TAU * float(corner) / 10.0
			round_outline.append(Vector2(cos(angle), sin(angle)) * half_width)
		return round_outline
	return PackedVector2Array([
		Vector2(-half_width, -half_length), Vector2(half_width, -half_length),
		Vector2(half_width, half_length), Vector2(-half_width, half_length),
	])
