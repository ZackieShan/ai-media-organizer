class_name BoatNames
extends RefCounted
## Names for boats, for anyone who would rather not type one.

const FIRST: Array[String] = [
	"Soggy", "Mighty", "Wobbly", "Speedy", "Brave", "Lucky", "Muddy", "Tiny", "Grand", "Sneaky", "Jolly", "Stormy", "Bold",
	"Drippy", "Sunny", "Rusty", "Leafy", "Bouncy", "Sleepy", "Daring",
]
const SECOND: Array[String] = [
	"Walnut", "Twig", "Puddle", "Otter", "Frog", "Duck", "Minnow", "Raindrop", "Cork", "Pebble", "Beetle", "Acorn", "Snail",
	"Heron", "Newt", "Feather", "Comet", "Biscuit", "Thunder", "Tadpole",
]


## A name nobody in [param taken] has.
static func make(taken: PackedStringArray = PackedStringArray()) -> String:
	for attempt: int in 30:
		var name: String = "The %s %s" % [FIRST[randi() % FIRST.size()], SECOND[randi() % SECOND.size()]]
		if not taken.has(name):
			return name
	return "The Boat"


## The name, or the name with a number after it, so that no two boats share one.
static func unlike(name: String, taken: PackedStringArray) -> String:
	if not taken.has(name):
		return name
	var number: int = 2
	while taken.has("%s %d" % [name, number]):
		number += 1
	return "%s %d" % [name, number]
