extends Node3D
## The thin game loop. Ties the street, the water, the storm, the obstacles,
## the boat and the camera together. It goes round from the build bench, to
## a run down the gutter, to the report on how the boat came through it, and
## back to the bench. It also handles the launch key and the debug keys.

## Pieces that have broken off the boat join this group.
const PIECES: StringName = &"boat_pieces"

@export var tuning: Tuning
## The scene launched as the boat. Swap in test_cube.tscn to tune the water with a plain block.
@export var boat_scene: PackedScene

## Which gutter is being sailed, counting from 0. It outlasts the scene,
## which is loaded afresh for each gutter.
static var gutter_index: int = 0
## What is said when a boat gets to the end, and in its report, for each way a gutter can end.
const ENDINGS: Dictionary[String, Array] = {
	"curb": ["Down the storm drain, and off to the creek.", "Your boat went down the storm drain."],
	"grate": ["Through the broken grate, and off to the creek.", "Your boat dropped through the broken grate."],
	"pipe": ["Into the pipe, and away under the lane.", "Your boat sailed away down the pipe."],
}
## The gutters open to the kid so far, by [member Gutter.id]. The first always is.
static var opened: Dictionary[StringName, bool] = {}
## What a change of gutter carries over: the tuning with its own numbers
## put by, the boat on the bench, and what has gone from the pocket.
static var _tuning_kept: Tuning = null
static var _own_numbers: Dictionary[StringName, Variant] = {}
static var _design_kept: BoatDesign = null
static var _spent_kept: Dictionary[BoatPart, int] = {}
## True while the boat on the mat belongs to whoever is playing. It is
## not from the moment somebody else sits down until the scene has been
## loaded again with their own boat on it, and nothing on the mat is
## written in a player's book in between.
static var _mat_is_theirs: bool = false
## True once the club's front page has been seen, so a change of gutter
## goes straight back to the bench.
static var _title_seen: bool = false
## The gutter the kid made, if any. It comes after the club's own.
static var own_gutter: Gutter = null
## Set before the scene is loaded again, to put the boat straight in the water.
static var _sail_at_once: bool = false
## The path drawn in the street scene, which the first gutter follows.
static var _home_path: Curve3D = null

## The boat the kid is working on, as laid out on the bench.
var _design: BoatDesign = null
## True while the boat sits stranded, waiting to be lifted back in.
var _aground: bool = false
var _nudges_left: int = 0
var _handle: BoatHandle = null
## Good news to go at the top of the next report.
var _news: String = ""
var _boat: FloatingBody = null
## How the current run ended, or empty while it is still going.
var _outcome: String = ""
## Boats lost down the storm drain so far. They turn up again in a later chapter.
var _boats_down_drain: int = 0

@onready var _street: Street = $Street
@onready var _storm: Storm = $Storm
@onready var _water: FlowField = $Water
@onready var _arrows: FlowDebugArrows = $Water/DebugArrows
@onready var _leaf_dam: LeafDam = get_node_or_null(^"LeafDam") as LeafDam
@onready var _drain: StormDrain = $StormDrain
@onready var _debris: DebrisSpawner = $Debris
@onready var _kid: Kid = $Kid
@onready var _camera: FollowCamera = $Camera
@onready var _readout: Label = $Hud/Readout
@onready var _message: Label = $Hud/Message
@onready var _bench: BuildBench = $Bench
@onready var _report: RunReport = $Hud/Report
@onready var _hud_layer: CanvasLayer = $Hud
@onready var _pointer: PointerInput = $Pointer
@onready var _wind: Wind = get_node_or_null(^"Wind") as Wind

## What the kid sees over the gutter: breath, rocks, speed, the boat's state.
var _hud: Hud = null
## Boat parts caught in the gutter for the kid to find.
var _finds: Finds = null
## The things that happen by chance while a boat is out.
var _happenings: Happenings = null
## Counts runs, so something waited for knows if its run is still the one going on.
var _run: int = 0
## Street cred won by the run that is ending, for the report.
var _cred_won: int = 0
## True once the boat has been swallowed by the storm drain, until the next run.
var _going_down: bool = false
var _chance: RandomNumberGenerator = RandomNumberGenerator.new()
## The line of numbers for tuning by. F3 shows it.
var _numbers_shown: bool = false
var _graphics: RenderProfile
## The club's front page.
var _title: TitlePage = null
var _maker: GutterMaker = null
var _book: OrigamiBook = null
var _hall: HallOfFame = null
## Which boat from the hall of fame is being sailed, or -1 for the one off the bench.
var _sailing_slot: int = -1


func _notification(what: int) -> void:
	# Before anything in the scene has built itself from the tuning.
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_become_gutter()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if _tuning_kept != null and is_instance_valid(tuning):
			keep_player()


func _enter_tree() -> void:
	# Before anything under this node fetches a model.
	Props.use_generated = tuning.generated_models


func _ready() -> void:
	_graphics = RenderProfile.new(get_viewport(), _camera, $Sky.environment, $Sun, tuning.stream_bed)
	_drain.swallowed.connect(_on_drain_swallowed)
	_bench.launch_requested.connect(launch_design)
	_bench.paper_boat_requested.connect(func() -> void:
		_bench.covered = true
		_book.open()
	)
	_bench.club_requested.connect(show_title)
	_report.bench_requested.connect(_open_bench)
	_hud = Hud.new()
	_hud.tuning = tuning
	_hud.kid = _kid
	_hud.pointer = _pointer
	_hud.street = _street
	_hud.wind = _wind
	_hud_layer.add_child(_hud)
	_hud_layer.move_child(_hud, 0)
	_message.visible = false
	_finds = Finds.new()
	_finds.tuning = tuning
	_finds.street = _street
	_finds.flow = _water
	_finds.found.connect(_on_found)
	_finds.found_page.connect(_on_page_found)
	add_child(_finds)
	# HAPPENINGS=0 in the environment keeps the street quiet, for the command line checks.
	if OS.get_environment("HAPPENINGS") != "0":
		_happenings = Happenings.new()
		_happenings.tuning = tuning
		_happenings.street = _street
		_happenings.flow = _water
		_happenings.storm = _storm
		_happenings.car = get_node_or_null(^"Car") as Car
		_happenings.hydrant = get_node_or_null(^"Hydrant") as Hydrant
		_happenings.debris = _debris
		_happenings.wind = _wind
		_happenings.happened.connect(func(words: String) -> void:
			if _boat != null and _outcome.is_empty():
				_hud.say(words)
		)
		add_child(_happenings)
	var rest: PausePanel = PausePanel.new()
	rest.club_requested.connect(show_title)
	add_child(rest)
	_title = TitlePage.new()
	_title.tuning = tuning
	_title.sail_requested.connect(_on_title_sail)
	_title.build_requested.connect(_title.close)
	_title.gutter_picked.connect(_on_title_gutter)
	_title.design_requested.connect(_on_title_design)
	_title.player_picked.connect(change_player)
	_title.hall_requested.connect(_on_title_hall)
	_hall = HallOfFame.new()
	_hall.tuning = tuning
	_hall.pointer = _pointer
	_hall.sail_requested.connect(_on_hall_sail)
	_hall.bench_requested.connect(_on_hall_bench)
	_hall.club_requested.connect(show_title)
	_hall.changed.connect(keep_player)
	add_child(_hall)
	_bench.boat_kept.connect(keep_player)
	_title.own_gutter = own_gutter
	_title.home_path = _home_path
	add_child(_title)
	_maker = GutterMaker.new()
	_maker.tuning = tuning
	_maker.made.connect(_on_gutter_made)
	_maker.closed.connect(func() -> void:
		_maker.close()
		show_title()
	)
	add_child(_maker)
	_book = OrigamiBook.new()
	_book.tuning = tuning
	_book.launch_requested.connect(func(fold: StringName) -> void:
		_bench.covered = false
		_book.close()
		launch(fold)
	)
	_book.closed.connect(func() -> void:
		_bench.covered = false
		_book.close()
		_bench.show_pages(_book.new_pages())
	)
	add_child(_book)
	# The boat a player left on the bench is on it again. Someone who has
	# never put a boat in the water and has nothing on the mat gets a plan
	# to copy. A player from before benches were kept, and a passer-by,
	# start with a raft ready to go.
	var player: Profile = Profile.current
	var is_new: bool = player != null and not player.passing and player.voyages == 0
	if _design_kept != null:
		_design = _design_kept
	else:
		_design = BoatDesign.new() if is_new else BoatDesign.starter(tuning)
	_bench.spent = _spent_kept
	_open_bench()
	_mat_is_theirs = true
	if is_new and _design.count() == 0:
		_bench.show_plan(0)
	# The front page comes first, once. TITLE=0 in the environment skips
	# it, for the command line checks.
	if not _title_seen and OS.get_environment("TITLE") != "0":
		show_title()
	_title_seen = true
	if _sail_at_once:
		_sail_at_once = false
		_bench.request_launch.call_deferred()


## Ends whatever is going on and puts the club's front page up.
func show_title() -> void:
	if not _bench.is_open():
		if _sailing_slot >= 0:
			_leave_run()
			_sailing_slot = -1
		_hall.close()
		_open_bench()
	keep_player()
	_title.open(gutter_index, opened)


## Sets the game up as a player left it: their pocket, the boat on their
## bench, the gutters they have opened, the gutter they made and how they
## like the pages. The boat goes on the mat when the scene is next ready.
func _take_player(player: Profile) -> void:
	Pocket.take_from(player, tuning)
	opened = player.opened.duplicate()
	if not tuning.gutters.is_empty():
		opened[tuning.gutters[0].id] = true
	# Everything before the furthest one they know is open too, so that a
	# gutter put into the middle of the list later is not shut to them.
	for index: int in _furthest():
		opened[tuning.gutters[index].id] = true
	if gutter_index >= tuning.gutters.size() or not is_open(gutter_index):
		gutter_index = _furthest()
	own_gutter = null
	# Whatever is on the mat now is the last player's, not theirs.
	_mat_is_theirs = false
	# A part they no longer have is left off the boat, so that nothing is
	# made from nothing. A book with no bench in it leaves the mat to
	# the game: a raft, or a plan for somebody new.
	_design_kept = BoatDesign.from_data(Pocket.only_held(player.bench, tuning), tuning) if player.bench_kept else null
	_spent_kept = {}
	Style.dark = player.dark
	GutterMaker.take_from(player.maker)


## Writes down everything about whoever is playing.
func keep_player() -> void:
	var player: Profile = Profile.current
	if player == null:
		return
	Pocket.keep_in(player, tuning)
	_keep_bench_boat(player)
	player.opened = opened.duplicate()
	player.dark = Style.dark
	player.maker = GutterMaker.to_keep()
	player.save()


## Writes the boat on the bench in a player's book. With a boat off the
## bench in the water, or at the report after its run, that is what is
## left of the boat, and the parts kept for good that it has lost come
## off the count in the book as well: a part that floats away is gone,
## whether or not the game is closed before the kid is back at the bench.
func _keep_bench_boat(player: Profile) -> void:
	if not _mat_is_theirs or _bench == null:
		return
	var on_mat: BoatDesign = _bench.design
	var built: BuiltBoat = _boat as BuiltBoat
	if built != null and _sailing_slot < 0 and not _bench.is_open() and not built.is_queued_for_deletion():
		var lost: Array[Array] = []
		on_mat = built.ship.what_is_left(lost)
		for gone: Array in lost:
			var kind: BoatPart = gone[0]
			var id: StringName = tuning.part_id(kind)
			if kind.is_daily() or not player.owned.has(id):
				continue
			player.owned[id] -= 1
			if player.owned[id] <= 0:
				player.owned.erase(id)
	player.bench = on_mat.to_data(tuning, true)
	player.bench_kept = true


## Somebody else sits down to play, or somebody new gives their name.
func change_player(who: String) -> void:
	keep_player()
	if Profile.current != null and Profile.current.name.is_empty():
		# The first player on this computer: the game so far is theirs.
		Profile.current.name = who
		keep_player()
		_title.show_page(TitlePage.Page.HOME)
		return
	_take_player(Profile.open(who))
	keep_player()
	gutter_index = _furthest()
	_title_seen = false
	get_tree().reload_current_scene()


func _on_title_sail() -> void:
	_title.close()
	_bench.request_launch()


func _on_title_gutter(index: int) -> void:
	_title.close()
	if index != gutter_index:
		go_to_gutter(index)


func _on_title_hall() -> void:
	_title.close()
	_open_hall()


## Shows the puddle where the kept boats float.
func _open_hall() -> void:
	_leave_run()
	_sailing_slot = -1
	_bench.close()
	_hall.open()


## A boat from the hall of fame goes down the gutter again.
func _on_hall_sail(slot: int) -> void:
	var kept: BoatDesign = _hall.design(slot)
	if kept == null:
		return
	_hall.close()
	_sailing_slot = slot
	launch_design(kept.copy())


## A boat comes out of the hall of fame and on to the bench, to be changed.
func _on_hall_bench(slot: int) -> void:
	var kept: BoatDesign = _hall.take(slot)
	if kept == null:
		return
	_design = kept
	_hall.close()
	_open_bench()
	# The boat on the bench has changed hands: write it down.
	keep_player()


func _on_title_design() -> void:
	_title.close()
	_maker.open()


## The gutter being sailed, or null when the tuning lists none.
func gutter() -> Gutter:
	if own_gutter != null and gutter_index >= tuning.gutters.size():
		return own_gutter
	if tuning.gutters.is_empty():
		return null
	return tuning.gutters[clampi(gutter_index, 0, tuning.gutters.size() - 1)]


## Goes to a gutter by its place in the list. One past the club's last is
## the kid's own. The scene is loaded again as that gutter.
func go_to_gutter(index: int, sail_at_once: bool = false) -> void:
	gutter_index = index
	if index < tuning.gutters.size():
		opened[tuning.gutters[index].id] = true
	# A run in hand ends here. What is left of a boat off the bench goes
	# back on the mat and its losses come out of the pocket, just as if the
	# kid had walked back to the bench. A boat out of the hall of fame
	# stays in the hall, and the bench keeps its own.
	if _boat != null and not _bench.is_open():
		if _sailing_slot >= 0:
			_leave_run()
			_sailing_slot = -1
		else:
			_open_bench()
	_design_kept = _bench.design
	_spent_kept = _bench.spent
	_sail_at_once = sail_at_once
	get_tree().reload_current_scene()


## The kid has made a gutter and wants to sail it.
func _on_gutter_made(made: Gutter) -> void:
	own_gutter = made
	_maker.close()
	keep_player()
	go_to_gutter(tuning.gutters.size(), true)


## Goes to the gutter this many along from the one being sailed. Only
## gutters the kid has opened, unless told otherwise.
func change_gutter(step: int, even_if_shut: bool = false) -> void:
	var to: int = mini(gutter_index, tuning.gutters.size() - 1) + step
	while to >= 0 and to < tuning.gutters.size():
		if even_if_shut or is_open(to):
			go_to_gutter(to)
			return
		to += signi(step)


## True if the kid has opened the gutter in this place in the list.
func is_open(index: int) -> bool:
	return index >= 0 and index < tuning.gutters.size() and opened.has(tuning.gutters[index].id)


## The furthest gutter down the list that is open.
func _furthest() -> int:
	for index: int in range(tuning.gutters.size() - 1, 0, -1):
		if is_open(index):
			return index
	return 0


## Turns the scene into the gutter being sailed: puts the tuning's own
## numbers back, sets this gutter's in their place, gives the street its
## path and takes out what this street does not have.
func _become_gutter() -> void:
	if _tuning_kept == null:
		# The first time through: whoever played last is playing again.
		# TITLE=0 in the environment plays as a passer-by nothing is kept for.
		_take_player(Profile.passer_by() if OS.get_environment("TITLE") == "0" else Profile.start())
		# GUTTER=2 in the environment starts on the second gutter,
		# and GUTTER=creek on the one with that id, for the command line checks.
		var asked: String = OS.get_environment("GUTTER")
		if asked.is_valid_int():
			gutter_index = clampi(asked.to_int() - 1, 0, maxi(tuning.gutters.size() - 1, 0))
		for index: int in tuning.gutters.size():
			if not asked.is_empty() and String(tuning.gutters[index].id) == asked:
				gutter_index = index
		if not tuning.gutters.is_empty():
			opened[tuning.gutters[gutter_index].id] = true
	_tuning_kept = tuning
	for number: StringName in _own_numbers:
		tuning.set(number, _own_numbers[number])
	_own_numbers.clear()
	var here: Gutter = gutter()
	if here != null:
		for number: StringName in here.changes:
			_own_numbers[number] = tuning.get(number)
			tuning.set(number, here.changes[number])
	# A street has as many cracks as it has places for them.
	for child: Node in get_children():
		var crack: Crack = child as Crack
		if crack != null and crack.index >= tuning.crack_distances.size():
			remove_child(crack)
			crack.free()
			continue
		# And as many rows of stepping stones.
		var row: SteppingStones = child as SteppingStones
		if row != null and not row.is_wanted():
			remove_child(row)
			row.free()
			continue
		# And folded grates.
		var folded: FoldedGrate = child as FoldedGrate
		if folded != null and not folded.is_wanted():
			remove_child(folded)
			folded.free()
	# A candle lights the water round it after dark, and hardly at all by day.
	Flame.tune(tuning)
	var culvert: Node = get_node_or_null(^"Culvert")
	if culvert != null and tuning.culvert_length <= 0.0:
		remove_child(culvert)
		culvert.free()
	if here == null:
		return
	if _home_path == null:
		_home_path = (get_node(^"Street/GutterPath") as Path3D).curve
	if here.path != null:
		(get_node(^"Street/GutterPath") as Path3D).curve = here.path
	for absent: StringName in here.without:
		var node: Node = get_node_or_null(NodePath(absent))
		if node != null:
			remove_child(node)
			node.free()
	# A street with no pothole has whole ground where one would have been.
	(get_node(^"Street") as Street).pothole = get_node_or_null(^"Pothole") != null


func _physics_process(delta: float) -> void:
	if _boat == null or not _outcome.is_empty():
		return
	if _leaf_dam != null and not _leaf_dam.is_cleared():
		_leaf_dam.check_load(get_node_or_null(^"Car") as Car, delta)
	# Safety net: a boat that somehow leaves the street is simply lost.
	if _boat.global_position.y < _street.position_at(_street.length).y - 2.0:
		_end_run("Your boat is lost.")


func _process(_delta: float) -> void:
	_readout.visible = _numbers_shown and not _report.visible
	if _readout.visible:
		_readout.text = _readout_text()
	_hud.message = _message_text()
	_hud.boat = _boat if _outcome.is_empty() else null


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or _title.is_open() or _maker.is_open() or _hall.is_open() or _book.is_open():
		return
	match key.keycode:
		KEY_N:
			if not key.echo:
				nudge()
		KEY_SPACE:
			if key.echo:
				pass
			elif _aground:
				# Leave it where it lies.
				_let_go_of_handle()
				_end_run("Your boat is stranded.")
			elif _bench.is_open():
				_bench.request_launch()
			else:
				_open_bench()
		KEY_P:
			if not key.echo and _bench.is_open():
				launch()
		KEY_BRACKETRIGHT:
			if not key.echo:
				change_gutter(1, true)
		KEY_BRACKETLEFT:
			if not key.echo:
				change_gutter(-1, true)
		KEY_UP:
			_storm.nudge(1.0)
		KEY_DOWN:
			_storm.nudge(-1.0)
		KEY_T:
			if not key.echo:
				_storm.toggle_auto()
		KEY_R:
			if not key.echo and not _bench.is_open():
				_kid.gather_rocks()
		KEY_F1:
			if not key.echo:
				_arrows.visible = not _arrows.visible
		KEY_F3:
			if not key.echo:
				_numbers_shown = not _numbers_shown
		KEY_F4:
			if not key.echo and not key.alt_pressed:
				_hud.say("Graphics · " + _graphics.cycle(), 2.0)
		KEY_F11:
			if not key.echo:
				_toggle_fullscreen()


## Drops a fresh paper boat into the top of the gutter and removes the old one.
func launch(fold_id: StringName = &"boat") -> void:
	var paper: PaperBoat = boat_scene.instantiate() as PaperBoat
	paper.fold = tuning.folds.get(fold_id) as OrigamiFold
	paper.fold_gave.connect(func(stage: int) -> void:
		_hud.say(["A fold is coming undone.", "The paper is opening out.", "It is a flat sheet now."][stage - 1], 4.5)
	)
	paper.tipped_over.connect(func() -> void: _hud.say("It is over on its side, and water is coming in.", 4.5))
	_put_in(paper)
	# The bench has been left with a boat on it: write that down.
	keep_player()


## Launches a boat built to a design.
func launch_design(design: BoatDesign) -> void:
	var boat: BuiltBoat = BuiltBoat.build(design, tuning, _water)
	boat.broke.connect(_on_piece_broke)
	boat.loosened.connect(func(member: int) -> void: _hud.say("%s is coming loose." % _a_part(design, member)))
	boat.gave_way.connect(_on_gave_way.bind(boat))
	boat.weakening.connect(func(member: int, _why: StringName) -> void:
		_hud.say("The tape on the %s is going soggy." % design.kinds[member].display_name.to_lower(), 4.0)
	)
	boat.swamped_part.connect(func(member: int) -> void: _hud.say("%s filled with water." % _a_part(design, member)))
	boat.rigging_news.connect(func(words: String) -> void: _hud.say(words, 4.5))
	boat.melted_away.connect(func(member: int) -> void:
		var kind: BoatPart = design.kinds[member]
		_hud.say("The %s %s." % [kind.display_name.to_lower(), kind.melt_word], 4.5)
	)
	boat.clumped_part.connect(func(member: int) -> void:
		_hud.say("The %s fell into a soggy clump." % design.kinds[member].display_name.to_lower(), 4.5)
	)
	_put_in(boat)
	# The boat on the bench is in the water now: write that down.
	keep_player()


## Goes back to the build bench, with the boat as the last run left it.
func _open_bench() -> void:
	if _sailing_slot >= 0:
		# That boat came from the hall of fame, and goes back to it.
		_open_hall()
		return
	var was_sailing: bool = _boat != null
	var lost: Array[Array] = _leave_run()
	_hall.close()
	_bench.open(_design, lost)
	_bench.show_pages(_book.new_pages())
	_bench.show_gutter(gutter(), gutter_index, tuning.gutters.size())
	if was_sailing:
		# What came back is on the mat and what did not is out of the
		# pocket: write that down.
		keep_player()


## Ends whatever run is going on. Returns what a boat off the bench lost on it.
func _leave_run() -> Array[Array]:
	var lost: Array[Array] = []
	var built: BuiltBoat = _boat as BuiltBoat
	if built != null and _sailing_slot < 0:
		_design = built.ship.what_is_left(lost)
	if _storm.is_over():
		# The rain had stopped, so this is a new day with a full pocket.
		_storm.restart()
		_bench.refill()
	_run += 1
	_finds.clear()
	if _happenings != null:
		_happenings.target = null
	_hud.hush()
	_clear_boats()
	_outcome = ""
	_report.visible = false
	_kid.active = false
	_storm.set_physics_process(false)
	return lost


func _clear_boats() -> void:
	_let_go_of_handle()
	if _boat != null:
		_boat.queue_free()
		_boat = null
	for piece: Node in get_tree().get_nodes_in_group(PIECES):
		piece.queue_free()


## Sets a boat down in the top of the gutter and starts the run.
func _put_in(boat: FloatingBody) -> void:
	_title.close()
	_bench.close()
	_hall.close()
	_report.visible = false
	_kid.active = true
	_storm.set_physics_process(true)
	_camera.current = true
	if _boat != null:
		_boat.queue_free()
	for piece: Node in get_tree().get_nodes_in_group(PIECES):
		piece.queue_free()
	if _storm.is_over():
		# The rain had stopped, so this boat starts a new day.
		_storm.restart()
	if _leaf_dam != null:
		_leaf_dam.restore()
	_boat = boat
	_boat.tuning = tuning
	_boat.flow = _water
	_let_go_of_handle()
	_nudges_left = tuning.nudge_count
	_boat.sank.connect(_on_boat_sank)
	_boat.stranded.connect(_on_boat_stranded)
	_outcome = ""
	_going_down = false

	var water: FlowSample = _water.sample_course(tuning.launch_distance, tuning.channel_offset)
	var drop_point: Vector3 = _street.to_world(tuning.launch_distance, tuning.channel_offset)
	drop_point.y = maxf(water.surface_y, water.ground_y) + tuning.launch_drop_height + _boat.float_depth
	var downstream: Vector3 = _street.tangent_at(tuning.launch_distance)
	_boat.transform = Transform3D(Basis.looking_at(downstream, Vector3.UP), drop_point)
	add_child(_boat)
	_boat.reset_physics_interpolation()
	_boat.add_to_group(&"player_boat")
	_debris.target = _boat
	_camera.follow(_boat, true)
	_run += 1
	_finds.page = _book.page_in(gutter_index + 1) if gutter_index < tuning.gutters.size() else &""
	_finds.scatter()
	if _happenings != null:
		_happenings.target = _boat
		_happenings.restart()


func _end_run(outcome: String) -> void:
	if not _outcome.is_empty():
		return
	_outcome = outcome
	var built: BuiltBoat = _boat as BuiltBoat
	Profile.current.voyages += 1
	if built != null:
		built.ship.design.voyages += 1
		if _sailing_slot >= 0 and _sailing_slot < Profile.current.hall.size():
			# What is left of it goes back in the hall of fame.
			var lost: Array[Array] = []
			var left: BoatDesign = built.ship.what_is_left(lost)
			if left.count() == 0:
				Profile.current.hall.remove_at(_sailing_slot)
				_news = (_news + " Nothing of %s came back." % left.name).strip_edges()
			else:
				Profile.current.hall[_sailing_slot] = left.to_data(tuning)
		# Nothing the game was saying is left showing through the report.
		_hud.hush()
		_report.show_run(
			built.ship, outcome, _news, tuning.nudge_time_cost, _cred_won,
			"Back to the puddle" if _sailing_slot >= 0 else "Back to the bench",
		)
	_news = ""
	_cred_won = 0
	keep_player()


## A sinking boat is watched going under, in a froth of bubbles, before the report comes up.
func _on_boat_sank() -> void:
	var run: int = _run
	_hud.say("It is going under.", tuning.sink_watch)
	var bubbles: GPUParticles3D = Spray.drops(48, 0.5, 0.005)
	var rising: ParticleProcessMaterial = Spray.flight(bubbles)
	rising.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	rising.emission_sphere_radius = 0.05
	rising.direction = Vector3.UP
	rising.spread = 50.0
	rising.initial_velocity_min = 0.15
	rising.initial_velocity_max = 0.5
	bubbles.emitting = true
	_boat.add_child(bubbles)
	_water.splash(_boat.global_position, 0.08, 0.004)
	await get_tree().create_timer(tuning.sink_watch, false, true).timeout
	if run == _run and _boat != null:
		_end_run("Your boat sank.")


func _on_boat_stranded() -> void:
	if _nudges_left <= 0:
		_end_run("Your boat is stranded.")
		return
	# The kid can lift it back in, at a price.
	_aground = true
	_handle = BoatHandle.new()
	add_child(_handle)
	_handle.global_position = _boat.global_position
	_handle.poked.connect(nudge)


## Lifts a stranded boat back into the water beside where it lies. It
## costs time, and handling: fingers work a lashing loose on a built boat
## and leave a paper one soggier.
func nudge() -> void:
	if not _aground or _boat == null:
		return
	_let_go_of_handle()
	_nudges_left -= 1
	var along: float = clampf(_boat.course.x, tuning.launch_distance, _street.length - 1.0)
	var water: FlowSample = _water.sample_course(along, tuning.channel_offset)
	var drop_point: Vector3 = _street.to_world(along, tuning.channel_offset)
	drop_point.y = maxf(water.surface_y, water.ground_y) + tuning.launch_drop_height + _boat.float_depth
	_boat.global_transform = Transform3D(Basis.looking_at(_street.tangent_at(along), Vector3.UP), drop_point)
	_boat.linear_velocity = Vector3.ZERO
	_boat.angular_velocity = Vector3.ZERO
	_boat.reset_physics_interpolation()
	_boat.refloat()
	var built: BuiltBoat = _boat as BuiltBoat
	if built != null:
		built.ship.nudges += 1
		built.ship.time += tuning.nudge_time_cost
		if built.handle() >= 0:
			built.ship.fumbled += 1
	else:
		_boat.sogginess = minf(_boat.sogginess + tuning.nudge_soggy, 1.0)


func _let_go_of_handle() -> void:
	_aground = false
	if _handle != null:
		_handle.queue_free()
		_handle = null


func _on_piece_broke(piece: BuiltBoat) -> void:
	piece.add_to_group(PIECES)
	# If a lashing let go for a reason of its own, say what it was.
	var why: StringName = &""
	var with_glue: bool = false
	for member: int in piece.members:
		if why == &"":
			why = piece.ship.why_lost(member)
		for joint: Vector2i in piece.ship.tie_of:
			if joint.x == member or joint.y == member:
				var tie: Binder = piece.ship.tie_of[joint]
				with_glue = with_glue or (tie != null and tie.brittle)
	var cause: String = _why_it_went(why, with_glue)
	if piece.members.size() == 1:
		_hud.say(("%s came off. %s" % [_a_part(piece.ship.design, piece.members[0]), cause]).strip_edges(), 3.5 if cause.is_empty() else 5.0)
	else:
		_hud.say(("%d parts came off. %s" % [piece.members.size(), cause]).strip_edges(), 3.5 if cause.is_empty() else 5.0)


## A lashing let go for a reason of its own, and what it was holding is
## still on the boat by another lashing. A part that came off has been
## spoken for already.
func _on_gave_way(member: int, why: StringName, boat: BuiltBoat) -> void:
	if boat.ship.gone[member] != 0 or not boat.members.has(member):
		return
	var called: String = boat.ship.design.kinds[member].display_name.to_lower()
	match why:
		ShipLog.PEELED:
			_hud.say("The tape on the %s peeled off. Something else still holds it." % called, 4.5)
		ShipLog.SLIPPED:
			_hud.say("A knot on the %s came undone. Something else still holds it." % called, 4.5)
		ShipLog.TORE:
			_hud.say("The wet %s tore at one lashing." % called, 4.5)
		ShipLog.SHRANK:
			_hud.say("The %s is slipping out of its lashings." % called, 4.5)


## What to say about why a lashing let go. Empty for a plain knock or a plain wave.
func _why_it_went(why: StringName, with_glue: bool) -> String:
	match why:
		ShipLog.PEELED:
			return "Wet tape does not stick."
		ShipLog.SLIPPED:
			return "The knots worked loose."
		ShipLog.TORE:
			return "The glue held. The paper did not." if with_glue else "Wet paper tears."
		ShipLog.SHRANK:
			return "There was nothing left to hold on to."
		ShipLog.SNAPPED:
			return "A hard knock snaps glue."
	return ""


## "A twig", "The leaf sail": a part of a boat, to start a sentence with.
func _a_part(design: BoatDesign, member: int) -> String:
	var what: String = design.kinds[member].display_name.to_lower()
	var others: int = 0
	for kind: BoatPart in design.kinds:
		others += 1 if kind == design.kinds[member] else 0
	return ("A %s" if others > 1 else "The %s") % what


## A torn page of the origami book came out of the water.
func _on_page_found(fold_id: StringName) -> void:
	var fold: OrigamiFold = tuning.folds.get(fold_id) as OrigamiFold
	if fold == null or Profile.current == null:
		return
	Profile.current.pages[fold_id] = true
	keep_player()
	_hud.say("You caught a torn page. The %s is in your origami book now." % fold.display_name.to_lower(), 6.5)


func _on_found(kind: BoatPart) -> void:
	_hud.say("You found %s %s. It is in your pocket." % [Pocket.a(kind.display_name), kind.display_name.to_lower()], 5.0)


func _on_drain_swallowed(body: Node3D) -> void:
	if body.is_in_group(PIECES):
		(body as BuiltBoat).go_down_drain(_drain.throat())
		return
	if body != _boat or not _outcome.is_empty():
		return
	if _going_down:
		return
	_going_down = true
	_boats_down_drain += 1
	_boat.go_down_drain(_drain.throat(), _drain.way_down())
	_news = " ".join(_reward_voyage())
	keep_player()
	# Watch it go from inside the catch basin, then say how the run went.
	_kid.active = false
	_let_go_of_handle()
	_hud.say(ENDINGS[tuning.ending][0], 4.0)
	var run: int = _run
	await get_tree().create_timer(tuning.drain_swallow_time * 0.7, false).timeout
	if run != _run:
		return
	_drain.look_inside()
	await get_tree().create_timer(tuning.drain_swallow_time * 0.3 + tuning.drain_fall_time + tuning.drain_drift_time, false).timeout
	if run != _run:
		return
	_end_run(ENDINGS[tuning.ending][1])


## A boat has reached the storm drain. A boat the kid built earns street
## cred for it, wins the gutter's prize the first time, may be handed a
## part by another kid, and opens the next gutter. Returns what to say.
func _reward_voyage() -> PackedStringArray:
	var told: PackedStringArray = PackedStringArray()
	var player: Profile = Profile.current
	var built: BuiltBoat = _boat as BuiltBoat
	var is_club_gutter: bool = gutter_index < tuning.gutters.size()
	var first_time: bool = is_club_gutter and not player.cleared.has(gutter().id)
	player.drains += 1
	if built != null:
		var ship: ShipLog = built.ship
		var whole: float = float(ship.kept()) / float(maxi(ship.design.count(), 1))
		var cred: float = _street.length * tuning.cred_per_metre * (1.0 - tuning.cred_whole_share * (1.0 - whole))
		cred *= 1.0 + tuning.cred_gutter_step * float(mini(gutter_index, tuning.gutters.size()))
		_cred_won = maxi(int(round(cred)) - ship.nudges * tuning.cred_nudge_cost, 1)
		if first_time:
			_cred_won += tuning.cred_first_clear
		# Passengers pay their fare if they are still aboard, and candles if they are still alight.
		var fares: int = 0
		var riders: int = 0
		var flames: int = 0
		# A passenger needs something to ride on. One that floated down
		# alone, or with only other passengers, was not carried and pays
		# nothing. A candle is a thing, not a passenger: a tea light may
		# sail alone, and a passenger may ride on one.
		var has_a_boat: bool = false
		var walked: bool = false
		for part: int in ship.design.count():
			var kind: BoatPart = ship.design.kinds[part]
			if ship.gone[part] == 0 and (kind.fare <= 0.0 or kind.burns):
				has_a_boat = true
		for part: int in ship.design.count():
			var kind: BoatPart = ship.design.kinds[part]
			if kind.fare <= 0.0 or ship.gone[part] != 0 or (kind.burns and ship.lit[part] == 0):
				continue
			if not kind.burns and not has_a_boat:
				walked = true
				continue
			fares += int(round(kind.fare * tuning.fare_share))
			if kind.burns:
				flames += 1
			else:
				riders += 1
		# Passengers pay for a voyage. They never pay more than a share of
		# what the voyage itself was worth, so a cork with a crowd on it is
		# not worth more than a good boat.
		if tuning.fare_cap > 0.0:
			var voyage: int = _cred_won - (tuning.cred_first_clear if first_time else 0)
			fares = mini(fares, int(round(float(voyage) * tuning.fare_cap)))
		if fares > 0:
			_cred_won += fares
			var who: String = "Your passenger got there" if riders == 1 else "Your passengers got there"
			if riders == 0:
				who = "Your candle was still alight" if flames == 1 else "Your candles were still alight"
			elif flames > 0:
				who += " with a candle alight"
			told.append("%s. %d more street cred." % [who, fares])
		if walked:
			told.append("A passenger with no boat pays no fare.")
		var rank_before: int = Profile.rank_index(player.cred, tuning)
		player.cred += _cred_won
		ship.design.drains += 1
		ship.design.cred += _cred_won
		if ship.design.best <= 0.0 or ship.time < ship.design.best:
			ship.design.best = ship.time
		if is_club_gutter and (not player.best.has(gutter().id) or ship.time < player.best[gutter().id]):
			if player.best.has(gutter().id):
				told.append("Your quickest run here.")
			player.best[gutter().id] = ship.time
		var prize: BoatPart = tuning.parts.get(gutter().prize) as BoatPart
		if first_time and prize != null:
			Pocket.give(prize, prize.pocket)
			told.append("You won %s." % Pocket.some(prize))
		elif _chance.randf() < tuning.gift_chance:
			var gift: BoatPart = Pocket.lucky(tuning)
			if gift != null:
				Pocket.give(gift)
				told.append("A kid from the street gave you %s." % Pocket.some(gift, 1))
		for rank: int in range(rank_before + 1, Profile.rank_index(player.cred, tuning) + 1):
			told.append("You are %s %s now." % [Pocket.a(tuning.cred_ranks[rank]), _lower_first(tuning.cred_ranks[rank])])
			# Each rank lets the kid raid the kitchen for something new to try.
			var raids: PackedStringArray = PackedStringArray()
			for gifts: Array[StringName] in [tuning.cred_rank_gifts, tuning.cred_rank_extras]:
				var raid: BoatPart = tuning.parts.get(gifts[rank]) as BoatPart if rank < gifts.size() else null
				if raid != null:
					Pocket.give(raid)
					raids.append(Pocket.some(raid, 2).trim_prefix("2 ").trim_prefix("sheets of "))
			if not raids.is_empty():
				told.append("You may raid the kitchen for %s now." % " and ".join(raids))
		# How far off the next rank is, when there is room to say so.
		var to_go: int = player.to_next_rank(tuning)
		if to_go > 0 and told.size() <= 1 and Profile.rank_index(player.cred, tuning) == rank_before:
			var next: String = tuning.cred_ranks[rank_before + 1]
			told.append("%d more street cred makes you %s %s." % [to_go, Pocket.a(next), _lower_first(next)])
	if first_time and built != null:
		player.cleared[gutter().id] = true
		var needed: int = mini(tuning.gutters_for_maker, tuning.gutters.size())
		if player.cleared.size() == needed:
			told.append("That is %d gutters. You can make your own now." % needed)
	if is_club_gutter:
		var next: int = gutter_index + 1
		if next < tuning.gutters.size() and not is_open(next):
			opened[tuning.gutters[next].id] = true
			told.append("You know the way to %s now." % _lower_first(tuning.gutters[next].display_name))
	return told


func _lower_first(text: String) -> String:
	return text.left(1).to_lower() + text.substr(1)


func _toggle_fullscreen() -> void:
	var window: Window = get_window()
	if window.mode == Window.MODE_FULLSCREEN:
		window.mode = Window.MODE_MAXIMIZED
	else:
		window.mode = Window.MODE_FULLSCREEN


func _message_text() -> String:
	if _aground:
		var price: String = "%.0f s and a lashing worked loose" % tuning.nudge_time_cost
		if not _boat is BuiltBoat:
			price = "it gets soggier in your hands"
		return "Stranded. Click your boat or press N to lift it back in.\nIt costs you: %s. %d left.   Space: leave it." % [
			price, _nudges_left,
		]
	if _outcome.is_empty() or _report.visible:
		return ""
	var told: String = _outcome
	var paper: PaperBoat = _boat as PaperBoat
	if paper != null:
		# How the paper did, and what that shows.
		var folds: String = "its folds held"
		if paper.undone > 0.5:
			folds = "it had opened out"
		elif paper.undone > 0.02:
			folds = "its folds had begun to let go"
		told += "\nThe paper was %d%% soaked and %s." % [int(round(paper.sogginess * 100.0)), folds]
		if paper.fold != null and not paper.fold.lesson.is_empty():
			told += " " + paper.fold.lesson
	if _storm.is_over():
		return "%s\nThe rain has stopped. Press Space for a new day." % told
	return "%s\nPress Space to go back to the bench." % told


func _readout_text() -> String:
	if _bench.is_open():
		return "Storm %.2f   %d fps   [ and ] any gutter" % [_storm.intensity, int(Engine.get_frames_per_second())]
	var clock: String = "%s of %s" % [_minutes(_storm.elapsed), _minutes(tuning.storm_length)]
	if _storm.is_over():
		clock = "the rain has stopped"
	elif not _storm.auto:
		clock = "held"
	var lines: String = "Storm %.2f, %s   %d fps%s" % [
		_storm.intensity,
		clock,
		int(Engine.get_frames_per_second()),
		"" if _water.simulated else "   WATER NOT SIMULATED: needs the Forward+ or Mobile renderer",
	]
	if _boat != null:
		var under: FlowSample = _water.sample(_boat.global_position)
		lines += "\n%s   %.1f of %.0f m   %.2f m/s on water %.1f cm deep running %.2f m/s   draws %.1f mm   soggy %d%%   junk afloat: %d   boats down the drain: %d" % [
			_boat.material.display_name,
			_boat.course.x,
			_street.length,
			_boat.linear_velocity.length(),
			under.depth * 100.0,
			under.velocity.length(),
			_boat.draft * 1000.0,
			int(round(_boat.sogginess * 100.0)),
			_debris.count(),
			_boats_down_drain,
		]
	lines += "\nUp/Down hold storm   T storm clock   F1 arrows   F3 these numbers   F11 window   [ ] any gutter"
	return lines


func _minutes(seconds: float) -> String:
	var whole: int = int(seconds)
	@warning_ignore("integer_division")
	return "%d:%02d" % [whole / 60, whole % 60]
