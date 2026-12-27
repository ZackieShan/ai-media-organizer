class_name Profile
extends RefCounted
## One player: who they are, how far they have got, what is in their
## pocket for good, their street cred, the boat on their bench and the
## boats they have kept. Each
## player is one small file under user://players, written whenever
## something worth keeping happens, so every kid at the keyboard has their
## own game.

const FOLDER: String = "user://players"
const LAST: String = "user://players/last.txt"

## The order the gutters were in when books kept them by their place in the
## list. Only for reading a book from before they had ids.
const OLD_ORDER: Array[StringName] = [
	&"home", &"alley", &"park", &"hill", &"low", &"school", &"culvert", &"steps", &"flood", &"storm",
	&"sunny", &"quiet", &"city", &"country", &"mountain", &"gale", &"roman",
]

## Who is playing now. Never null once the game has started.
static var current: Profile = null

## What the player is called. Empty until they have said.
var name: String = ""
## Which of the style's tints is theirs.
var tint: int = 1
## Street cred: earned by getting boats to the storm drain.
var cred: int = 0
## Boats put in the water, and boats that reached the drain.
var voyages: int = 0
var drains: int = 0
## The club's gutters they have opened, by [member Gutter.id].
var opened: Dictionary[StringName, bool] = {}
## The gutters a boat of theirs has reached the end of, by id.
var cleared: Dictionary[StringName, bool] = {}
## The quickest run down each gutter, in seconds, by id.
var best: Dictionary[StringName, float] = {}
## Parts kept for good, by their name in the tuning resource.
var owned: Dictionary[StringName, int] = {}
## Kinds of part they have ever had.
var known: Dictionary[StringName, bool] = {}
## The boats in the hall of fame: each as [method BoatDesign.to_data] makes it.
var hall: Array[Dictionary] = []
## The boat on their bench, as [method BoatDesign.to_data] makes it with
## its loose lashings. It is put back on the mat the next time they play.
var bench: Dictionary = {}
## True once a bench has been written for them, even an empty one. A
## book from before benches were kept has none, and says nothing about
## what was on the mat.
var bench_kept: bool = false
## The pages of the origami book they have caught, by the fold's name in
## the tuning resource. Pages that are in the book from the start are not listed.
var pages: Dictionary[StringName, bool] = {}
## The folds they have folded all the way through at least once.
var folded: Dictionary[StringName, bool] = {}
## True if the origami book waits at each step for them to do it with real paper.
var fold_along: bool = true
## What is on the make-a-gutter page.
var maker: Dictionary = {}
## True if they like the pages dark.
var dark: bool = false
## Not written to disk: for the command line checks.
var passing: bool = false


## Every player there is a file for, most cred first: name, cred, how many
## gutters cleared and how many boats kept.
static func everyone() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var folder: DirAccess = DirAccess.open(FOLDER)
	if folder == null:
		return found
	for file: String in folder.get_files():
		if not file.ends_with(".json"):
			continue
		var data: Dictionary = _read(FOLDER.path_join(file))
		if data.is_empty():
			continue
		found.append({
			&"name": str(data.get("name", "")), &"cred": int(data.get("cred", 0)), &"tint": int(data.get("tint", 1)),
			&"cleared": (data.get("cleared", []) as Array).size(), &"boats": (data.get("hall", []) as Array).size(),
		})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a[&"cred"] as int) > (b[&"cred"] as int))
	return found


## The player who was playing last time, or a new one with no name yet.
static func start() -> Profile:
	var last: FileAccess = FileAccess.open(LAST, FileAccess.READ)
	if last != null:
		var who: String = last.get_as_text().strip_edges()
		if FileAccess.file_exists(_path(who)):
			return open(who)
	current = Profile.new()
	return current


## A player nothing is kept for, for the command line checks.
static func passer_by() -> Profile:
	current = Profile.new()
	current.name = "Player"
	current.passing = true
	return current


## Makes this player the one playing: read from their file if they have
## one, and new if they do not.
static func open(who: String) -> Profile:
	var player: Profile = Profile.new()
	player.name = who.strip_edges()
	var data: Dictionary = _read(_path(player.name))
	if not data.is_empty():
		player.tint = int(data.get("tint", 1))
		player.cred = int(data.get("cred", 0))
		player.voyages = int(data.get("voyages", 0))
		player.drains = int(data.get("drains", 0))
		for at: Variant in data.get("opened", []):
			player.opened[StringName(str(at))] = true
		# An older book says how many were open, counting from the first.
		for index: int in mini(int(data.get("gutters_open", 0)), OLD_ORDER.size()):
			player.opened[OLD_ORDER[index]] = true
		for at: Variant in data.get("cleared", []):
			var id: StringName = _gutter_id(at)
			if id != &"":
				player.cleared[id] = true
				player.opened[id] = true
		var bests: Dictionary = data.get("best", {})
		for at: Variant in bests:
			var id: StringName = _gutter_id(at)
			if id != &"":
				player.best[id] = float(bests[at])
		var parts: Dictionary = data.get("owned", {})
		for id: Variant in parts:
			player.owned[StringName(str(id))] = int(parts[id])
		for id: Variant in data.get("known", []):
			player.known[StringName(str(id))] = true
		for boat: Variant in data.get("hall", []):
			if boat is Dictionary:
				player.hall.append(boat)
		if data.get("bench") is Dictionary:
			player.bench = data["bench"]
			player.bench_kept = true
		for id: Variant in data.get("pages", []):
			player.pages[StringName(str(id))] = true
		for id: Variant in data.get("folded", []):
			player.folded[StringName(str(id))] = true
		player.fold_along = bool(data.get("fold_along", true))
		player.maker = data.get("maker", {})
		player.dark = bool(data.get("dark", false))
	current = player
	return player


## True if somebody already has this name.
static func taken(who: String) -> bool:
	return FileAccess.file_exists(_path(who.strip_edges()))


## Forgets a player for good.
static func remove(who: String) -> void:
	DirAccess.remove_absolute(_path(who))


## Writes this player to their file.
func save() -> void:
	if passing or name.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var data: Dictionary = {
		"name": name, "tint": tint, "cred": cred, "voyages": voyages, "drains": drains,
		"opened": [], "cleared": [], "best": {}, "owned": {}, "known": [], "hall": hall, "maker": maker, "dark": dark,
	}
	data["pages"] = pages.keys().map(func(id: StringName) -> String: return String(id))
	data["folded"] = folded.keys().map(func(id: StringName) -> String: return String(id))
	data["fold_along"] = fold_along
	for id: StringName in opened:
		(data["opened"] as Array).append(String(id))
	for id: StringName in cleared:
		(data["cleared"] as Array).append(String(id))
	for id: StringName in best:
		(data["best"] as Dictionary)[String(id)] = best[id]
	for id: StringName in owned:
		(data["owned"] as Dictionary)[String(id)] = owned[id]
	for id: StringName in known:
		(data["known"] as Array).append(String(id))
	if bench_kept:
		data["bench"] = bench
	var file: FileAccess = FileAccess.open(_path(name), FileAccess.WRITE)
	if file == null:
		push_warning("Could not save the player %s: %s" % [name, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	var last: FileAccess = FileAccess.open(LAST, FileAccess.WRITE)
	if last != null:
		last.store_string(name)


## The id of a gutter as a book has it: the id itself, or in an older book its place in the old order.
static func _gutter_id(kept: Variant) -> StringName:
	var written: String = str(kept)
	if not written.is_valid_float():
		return StringName(written)
	var index: int = int(written.to_float())
	return OLD_ORDER[index] if index >= 0 and index < OLD_ORDER.size() else &""


## Which rank this much street cred makes, counting from 0.
static func rank_index(amount: int, tuning: Tuning) -> int:
	var rank: int = 0
	for index: int in mini(tuning.cred_ranks.size(), tuning.cred_rank_at.size()):
		if amount >= tuning.cred_rank_at[index]:
			rank = index
	return rank


## The name that goes with this much street cred.
static func rank_for(amount: int, tuning: Tuning) -> String:
	return tuning.cred_ranks[rank_index(amount, tuning)] if not tuning.cred_ranks.is_empty() else ""


## How much more street cred the next rank takes, or 0 at the top.
func to_next_rank(tuning: Tuning) -> int:
	var next: int = rank_index(cred, tuning) + 1
	return tuning.cred_rank_at[next] - cred if next < tuning.cred_rank_at.size() else 0


func rank(tuning: Tuning) -> String:
	return rank_for(cred, tuning)


## The file a player is kept in. Names are boiled down to plain letters
## and numbers, so anything a kid types is safe to use.
static func _path(who: String) -> String:
	var plain: String = ""
	for letter: String in who.to_lower():
		if (letter >= "a" and letter <= "z") or (letter >= "0" and letter <= "9"):
			plain += letter
		elif not plain.ends_with("_"):
			plain += "_"
	if plain.is_empty() or plain == "_":
		plain = "player"
	return FOLDER.path_join(plain.left(40) + ".json")


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
