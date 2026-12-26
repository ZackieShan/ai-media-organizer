class_name Pocket
extends RefCounted
## What the kid has to build with. Ordinary parts (twigs, matchsticks,
## bottle caps) come by the pocketful every day. Everything else is kept
## for good and counted one by one: won at a storm drain, found in a
## gutter, given by another kid. A part that tears off a boat and floats
## away is gone, and a part in a boat kept in the hall of fame stays with
## that boat until the boat is scrapped.
##
## The pocket belongs to whoever is playing, and is written to their file.

## Parts kept for good, by kind.
static var owned: Dictionary[BoatPart, int] = {}
## Kinds of part the kid has ever had.
static var known: Dictionary[BoatPart, bool] = {}
## What has turned up since the bench was last open, to say so there.
static var news: PackedStringArray = PackedStringArray()


## True if the kid has ever had one of these.
static func has(kind: BoatPart) -> bool:
	return kind.from_the_start or known.has(kind)


## How many of a kind there are to build with today.
static func holds(kind: BoatPart) -> int:
	var daily: bool = kind.from_the_start or (kind.comes_daily and known.has(kind))
	return (kind.pocket if daily else 0) + owned.get(kind, 0)


## Puts some of a kind in the pocket for good, without a word.
static func give(kind: BoatPart, count: int = 1) -> void:
	if kind == null or count <= 0:
		return
	known[kind] = true
	if not kind.comes_daily:
		owned[kind] = owned.get(kind, 0) + count


## Takes some of a kind out of the pocket for good: lost down a gutter, or
## gone into a boat that is being kept.
static func lose(kind: BoatPart, count: int = 1) -> void:
	if kind == null or not owned.has(kind):
		return
	owned[kind] = maxi(owned[kind] - count, 0)


## One part fished out of the water.
static func find(kind: BoatPart) -> void:
	give(kind)
	news.append("You found %s %s." % [a(kind.display_name), kind.display_name.to_lower()])


## Hands over what there is to tell, and forgets it.
static func take_news() -> PackedStringArray:
	var told: PackedStringArray = news.duplicate()
	news.clear()
	return told


## Empties the pocket and fills it from a player's file.
static func take_from(player: Profile, tuning: Tuning) -> void:
	owned.clear()
	known.clear()
	news.clear()
	for id: StringName in player.owned:
		var kind: BoatPart = tuning.parts.get(id)
		if kind != null and player.owned[id] > 0:
			owned[kind] = player.owned[id]
	for id: StringName in player.known:
		var kind: BoatPart = tuning.parts.get(id)
		if kind != null:
			known[kind] = true


## Writes the pocket into a player's file.
static func keep_in(player: Profile, tuning: Tuning) -> void:
	player.owned.clear()
	player.known.clear()
	for id: StringName in tuning.parts:
		var kind: BoatPart = tuning.parts[id]
		if owned.get(kind, 0) > 0:
			player.owned[id] = owned[kind]
		if known.has(kind):
			player.known[id] = true


## A boat's data, as [method BoatDesign.to_data] makes it, with every part
## left out that the kid does not have: a kind they have never had, one
## the game no longer has, or more of a kind than the pocket holds. It
## counts as it goes, so the first parts put down are the ones that stay.
## A boat read back from a player's file goes through here, so that it can
## never hold a part that was not theirs to build with.
static func only_held(boat: Dictionary, tuning: Tuning) -> Dictionary:
	var held: Dictionary = boat.duplicate()
	var parts: Array = []
	var used: Dictionary[BoatPart, int] = {}
	var listed_parts: Variant = boat.get("parts", [])
	for part: Variant in (listed_parts if listed_parts is Array else []):
		if not part is Dictionary:
			continue
		var kind: BoatPart = tuning.parts.get(StringName(str(part.get("kind", ""))))
		if kind == null or not has(kind) or used.get(kind, 0) >= holds(kind):
			continue
		used[kind] = used.get(kind, 0) + 1
		parts.append(part)
	held["parts"] = parts
	return held


## A part that is kept for good, picked by luck: rarer kinds less often.
## With [param at_least], nothing more common than that.
static func lucky(tuning: Tuning, at_least: BoatPart.Rarity = BoatPart.Rarity.COMMON) -> BoatPart:
	var kinds: Array[BoatPart] = []
	var chances: PackedFloat32Array = PackedFloat32Array()
	for kind: BoatPart in tuning.parts.values():
		if kind.from_the_start or kind.find_chance <= 0.0 or kind.rarity < at_least:
			continue
		kinds.append(kind)
		chances.append(kind.find_chance)
	if kinds.is_empty():
		return null
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.randomize()
	return kinds[dice.rand_weighted(chances)]


## "2 corks, a feather and a walnut shell": a handful of parts, in words.
static func listed(parts: Dictionary[BoatPart, int]) -> String:
	var said: PackedStringArray = PackedStringArray()
	for kind: BoatPart in parts:
		said.append(some(kind, parts[kind]))
	if said.size() <= 1:
		return "" if said.is_empty() else said[0]
	var last: String = said[said.size() - 1]
	said.remove_at(said.size() - 1)
	return "%s and %s" % [", ".join(said), last]


## "a" or "an", whichever goes before a name.
static func a(name: String) -> String:
	return "an" if name.left(1).to_lower() in "aeiou" else "a"


## "3 corks", "a feather": some of a kind, in words.
static func some(kind: BoatPart, count: int = -1) -> String:
	var name: String = kind.display_name.to_lower()
	var many: int = kind.pocket if count < 0 else count
	if many == 1:
		return "%s %s" % [a(name), name]
	# Paper comes in sheets, not in papers.
	if name.ends_with("paper"):
		return "%d sheets of %s" % [many, name]
	return "%d %s" % [many, name + ("es" if name.ends_with("s") else "s")]
