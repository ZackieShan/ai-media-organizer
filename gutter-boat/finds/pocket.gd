class_name Pocket
extends RefCounted
## What the kid has to build with beyond what a day hands out: the kinds of
## part that have been earned by getting a boat to the end of a gutter, and
## the odd one fished out of the water on the way. It lasts for as long as
## the game is open.

## Kinds of part earned, which now come in the pocket every day.
static var earned: Dictionary[BoatPart, bool] = {}
## Single parts found in a gutter, by kind. These are kept for good.
static var found: Dictionary[BoatPart, int] = {}
## What has turned up since the bench was last open, to say so there.
static var news: PackedStringArray = PackedStringArray()


## True if the kid has ever had one of these.
static func has(kind: BoatPart) -> bool:
	return kind.from_the_start or earned.has(kind) or found.get(kind, 0) > 0


## How many of a kind a fresh day starts with.
static func holds(kind: BoatPart) -> int:
	var count: int = found.get(kind, 0)
	if kind.from_the_start or earned.has(kind):
		count += kind.pocket
	return count


## A kind of part earned for good. False if the kid had it already.
static func earn(kind: BoatPart) -> bool:
	if kind == null or kind.from_the_start or earned.has(kind):
		return false
	earned[kind] = true
	news.append("New in your pocket: %s." % some(kind))
	return true


## One part fished out of the water.
static func find(kind: BoatPart) -> void:
	found[kind] = found.get(kind, 0) + 1
	news.append("You found %s %s. It is in your pocket." % [a(kind.display_name), kind.display_name.to_lower()])


## Hands over what there is to tell, and forgets it.
static func take_news() -> PackedStringArray:
	var told: PackedStringArray = news.duplicate()
	news.clear()
	return told


## "a" or "an", whichever goes before a name.
static func a(name: String) -> String:
	return "an" if name.left(1).to_lower() in "aeiou" else "a"


## "3 corks", "2 feathers": what a kind earned puts in the pocket each day.
static func some(kind: BoatPart) -> String:
	var name: String = kind.display_name.to_lower()
	if kind.pocket == 1:
		return "%s %s" % [a(name), name]
	return "%d %s" % [kind.pocket, name + ("es" if name.ends_with("s") else "s")]
