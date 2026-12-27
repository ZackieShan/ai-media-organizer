class_name GutterMaker
extends CanvasLayer
## The make-a-gutter page, in the style guide's look. The kid picks how
## long the gutter is, how steep, how it bends, where it is and how hard
## it rains, then puts things in it: press a thing to drop it in, drag it
## along the gutter to move it, drag it out to take it away. The page
## turns that into a [Gutter] like the ones in the tuning resource, and
## the game sails it like any other.
##
## What was made last is kept, so the kid can come back and change it.

## The kid wants to sail what is on the page.
signal made(gutter: Gutter)
## Back to the front page.
signal closed

## A thing that can go in a gutter: what the kid calls it, the nodes of the
## main scene it stands for, and the tuning number that says where it is.
const THINGS: Array[Dictionary] = [
	{&"id": &"leaves", &"name": "Leaves", &"nodes": [&"LeafDam"], &"number": &"leaf_dam_distance"},
	{&"id": &"branch", &"name": "Branch", &"nodes": [&"Branch"], &"number": &"branch_distance"},
	{&"id": &"bricks", &"name": "Bricks", &"nodes": [&"Bricks"], &"number": &"bricks_distance"},
	{&"id": &"can", &"name": "Trash can", &"nodes": [&"Can"], &"number": &"can_distance"},
	{&"id": &"dip", &"name": "Driveway", &"nodes": [&"DrivewayDip"], &"number": &"dip_distance"},
	{&"id": &"gravel", &"name": "Gravel", &"nodes": [&"Gravel"], &"number": &"gravel_distance"},
	{&"id": &"pothole", &"name": "Pothole", &"nodes": [&"Pothole"], &"number": &"pothole_distance"},
	{&"id": &"crack_a", &"name": "Crack", &"nodes": [], &"number": &"crack_distances"},
	{&"id": &"crack_b", &"name": "Crack", &"nodes": [], &"number": &"crack_distances"},
	{&"id": &"hose", &"name": "Hose", &"nodes": [&"Hose"], &"number": &"hose_distance"},
	{&"id": &"pipe", &"name": "Downspout", &"nodes": [&"CurbPipe"], &"number": &"pipe_distance"},
	{&"id": &"grate", &"name": "Grate", &"nodes": [&"Grate"], &"number": &"grate_distance"},
	{&"id": &"hydrant", &"name": "Hydrant", &"nodes": [&"Hydrant"], &"number": &"hydrant_distance"},
	{&"id": &"main", &"name": "Burst pipe", &"nodes": [&"BurstMain"], &"number": &"main_distance"},
]
const CRACK_NODES: Array[StringName] = [&"CrackUpper", &"CrackLower", &"CrackThird"]
const FROG_NODES: Array[StringName] = [&"FrogUpper", &"FrogMiddle", &"FrogLower"]
## The choices, each with a label, its options and its tint.
const CHOICES: Array[Dictionary] = [
	{&"id": &"long", &"label": "How long", &"options": ["Short", "Medium", "Long"], &"tint": 1},
	{&"id": &"steep", &"label": "How steep", &"options": ["Nearly flat", "Sloping", "Steep"], &"tint": 2},
	{&"id": &"bends", &"label": "Bends", &"options": ["Straight", "One bend", "Wiggly"], &"tint": 3},
	{&"id": &"where", &"label": "Where", &"options": ["Street", "Alley", "Park", "Hill", "After dark"], &"tint": 4},
	{&"id": &"rain", &"label": "Rain", &"options": ["Light", "Heavy", "Wild"], &"tint": 3},
]
## The club gutter each of the "Where" options takes its look from, by id.
const LOOKS: Array[StringName] = [&"home", &"alley", &"park", &"hill", &"low"]
const EXTRAS: Array[Array] = [[&"cars", "Cars"], [&"frogs", "Frogs"], [&"junk", "Junk"]]
const PAGE_MAX: float = 1200.0 * Style.U

## What is picked for each choice, by its place among the options. Kept between visits.
static var choice: Dictionary[StringName, int] = {&"long": 1, &"steep": 1, &"bends": 2, &"where": 0, &"rain": 1}
## The things in the gutter: how far along each is, from 0 at the top to 1 at the drain.
static var placed: Dictionary[StringName, float] = {&"leaves": 0.3, &"pipe": 0.55, &"branch": 0.75}
static var extras: Dictionary[StringName, bool] = {&"cars": true, &"frogs": true, &"junk": true}

var tuning: Tuning

var _canvas: MakerCanvas = null


func _ready() -> void:
	layer = 31
	_canvas = MakerCanvas.new()
	_canvas.maker = self
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_canvas)
	visible = false


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	get_viewport().disable_3d = true
	_canvas.refresh()


func close() -> void:
	if not visible:
		return
	visible = false
	get_viewport().disable_3d = false


## What is on the page, as plain data for a player's file.
static func to_keep() -> Dictionary:
	var kept: Dictionary = {"choice": {}, "placed": {}, "extras": {}}
	for id: StringName in choice:
		(kept["choice"] as Dictionary)[String(id)] = choice[id]
	for id: StringName in placed:
		(kept["placed"] as Dictionary)[String(id)] = placed[id]
	for id: StringName in extras:
		(kept["extras"] as Dictionary)[String(id)] = extras[id]
	return kept


## Sets the page up from a player's file, or as new if they have none.
static func take_from(kept: Dictionary) -> void:
	choice = {&"long": 1, &"steep": 1, &"bends": 2, &"where": 0, &"rain": 1}
	placed = {&"leaves": 0.3, &"pipe": 0.55, &"branch": 0.75}
	extras = {&"cars": true, &"frogs": true, &"junk": true}
	if kept.is_empty():
		return
	var chosen: Dictionary = kept.get("choice", {})
	for id: StringName in choice:
		if chosen.has(String(id)):
			var options: int = 3
			for picking: Dictionary in CHOICES:
				if picking[&"id"] == id:
					options = (picking[&"options"] as Array).size()
			choice[id] = clampi(int(chosen[String(id)]), 0, options - 1)
	placed.clear()
	var things: Dictionary = kept.get("placed", {})
	# A gutter kept from before the tire was taken out has a branch where it was.
	if things.has("tire") and not things.has("branch"):
		things["branch"] = things["tire"]
	for thing: Dictionary in THINGS:
		var id: StringName = thing[&"id"]
		if things.has(String(id)):
			placed[id] = clampf(float(things[String(id)]), 0.0, 1.0)
	var switches: Dictionary = kept.get("extras", {})
	for id: StringName in extras:
		if switches.has(String(id)):
			extras[id] = bool(switches[String(id)])


## How long the gutter on the page is.
func length() -> float:
	return tuning.maker_lengths[choice[&"long"]]


## The line the gutter on the page follows.
func path() -> Curve3D:
	return make_path(length(), tuning.maker_slopes[choice[&"steep"]], choice[&"bends"], tuning)


## How far down the gutter a thing sits, for its share of the way.
func distance_at(share: float) -> float:
	return lerpf(tuning.maker_first, length() - tuning.maker_end_room, clampf(share, 0.0, 1.0))


## True if a thing cannot go in the gutter as it is set up.
func shut_out(id: StringName) -> bool:
	# No room for cars, or a hydrant, between the alley's walls.
	return choice[&"where"] == 1 and id in [&"cars", &"hydrant", &"main"]


## True if a thing is in the gutter as it is set up.
func is_in(id: StringName) -> bool:
	return placed.has(id) and not shut_out(id)


## How many things are in the gutter.
func count() -> int:
	var things: int = 0
	for id: StringName in placed:
		things += 0 if shut_out(id) else 1
	return things


## How much of the way down the gutter each thing needs to itself.
func room_each() -> float:
	return tuning.maker_spacing / maxf(length() - tuning.maker_first - tuning.maker_end_room, 1.0)


## How many things the gutter has room for: a short one holds fewer.
func most() -> int:
	return int(floor(1.0 / room_each() + 0.001)) + 1


func is_full() -> bool:
	return count() >= most()


## Gives every thing in the gutter the room it needs. Things set down too
## close together are moved apart, in the order they are in, and when
## there are more than the gutter can hold the last of them go back in
## the tray. [param keep] is the thing just set down, which stays in.
func settle(keep: StringName = &"") -> void:
	var live: Array[StringName] = []
	for thing: Dictionary in THINGS:
		if is_in(thing[&"id"] as StringName):
			live.append(thing[&"id"] as StringName)
	var over: int = live.size() - most()
	for index: int in range(live.size() - 1, -1, -1):
		if over <= 0:
			break
		if live[index] != keep:
			placed.erase(live[index])
			live.remove_at(index)
			over -= 1
	live.sort_custom(func(a: StringName, b: StringName) -> bool: return placed[a] < placed[b])
	var room: float = room_each()
	for index: int in range(1, live.size()):
		placed[live[index]] = maxf(placed[live[index]], placed[live[index - 1]] + room)
	if not live.is_empty() and placed[live[live.size() - 1]] > 1.0:
		placed[live[live.size() - 1]] = 1.0
		for index: int in range(live.size() - 2, -1, -1):
			placed[live[index]] = maxf(minf(placed[live[index]], placed[live[index + 1]] - room), 0.0)


## Turns what is on the page into a gutter.
func build() -> Gutter:
	settle()
	var gutter: Gutter = Gutter.new()
	gutter.display_name = "My gutter"
	gutter.path = path()
	# The look of the place comes from one of the club's own gutters.
	var like: Gutter = tuning.gutters[0]
	for one: Gutter in tuning.gutters:
		if one.id == LOOKS[choice[&"where"]]:
			like = one
	for number: StringName in like.changes:
		var name: String = String(number)
		if not (name.ends_with("_distance") or name.ends_with("_distances")):
			gutter.changes[number] = like.changes[number]
	var things: int = count()
	var cracks: PackedFloat32Array = PackedFloat32Array()
	for thing: Dictionary in THINGS:
		var id: StringName = thing[&"id"]
		var number: StringName = thing[&"number"]
		if number == &"crack_distances":
			if is_in(id):
				cracks.append(distance_at(placed[id]))
			continue
		if is_in(id):
			gutter.changes[number] = distance_at(placed[id])
		else:
			for node: StringName in thing[&"nodes"]:
				gutter.without.append(node)
	cracks.sort()
	gutter.changes[&"crack_distances"] = cracks
	for index: int in range(cracks.size(), CRACK_NODES.size()):
		gutter.without.append(CRACK_NODES[index])
	if extras[&"frogs"]:
		gutter.changes[&"frog_distances"] = PackedFloat32Array([distance_at(0.15), distance_at(0.5), distance_at(0.8)])
	else:
		gutter.without.append_array(FROG_NODES)
	if not extras[&"cars"] or shut_out(&"cars"):
		gutter.without.append(&"Car")
	if not extras[&"junk"]:
		gutter.changes[&"debris_limit"] = 0
		gutter.changes[&"debris_start_count"] = 0
	# The rain: the club's storm, lighter or wilder, and long enough to get down the gutter in.
	var rain: float = tuning.maker_rain[choice[&"rain"]]
	var storm: Curve = Curve.new()
	for step: int in 13:
		var at: float = float(step) / 12.0
		storm.add_point(Vector2(at, clampf(tuning.storm_curve.sample_baked(at) * rain, 0.0, 1.0)))
	gutter.changes[&"storm_curve"] = storm
	gutter.changes[&"storm_length"] = tuning.maker_storm_base + length() * tuning.maker_storm_per_metre
	var steep: String = (CHOICES[1][&"options"] as Array)[choice[&"steep"]]
	gutter.blurb = "You made this one. %d m, %s, with %s in it." % [
		int(length()), steep.to_lower(), "nothing" if things == 0 else ("1 thing" if things == 1 else "%d things" % things),
	]
	return gutter


## A line for a gutter to follow: [param length] metres long, falling
## [param slope] for each metre, straight (0), with one bend (1) or
## wiggling (2). It starts at the top heading away, like the club's own.
static func make_path(length: float, slope: float, bends: int, with: Tuning) -> Curve3D:
	var curve: Curve3D = Curve3D.new()
	curve.bake_interval = 0.1
	var pieces: int = maxi(int(round(length / with.maker_piece)), 2)
	var piece: float = length / float(pieces)
	var at: Vector3 = Vector3(0.0, length * slope, 0.0)
	var steps: int = 24
	for point: int in pieces + 1:
		var heading: float = _heading(float(point) / float(pieces), length, bends, with)
		var along: Vector3 = Vector3(sin(heading), -slope, -cos(heading))
		curve.add_point(at, -along * piece / 3.0, along * piece / 3.0)
		# Walk on to the next point a little at a time, turning as the bend does.
		for step: int in steps:
			var share: float = (float(point) + (float(step) + 0.5) / float(steps)) / float(pieces)
			var turned: float = _heading(share, length, bends, with)
			at += Vector3(sin(turned), -slope, -cos(turned)) * piece / float(steps)
	return curve


## Which way the gutter is heading at a share of the way down it, in radians from straight on.
static func _heading(share: float, length: float, bends: int, with: Tuning) -> float:
	match bends:
		1:
			return with.maker_bend * smoothstep(0.25, 0.75, share)
		2:
			return with.maker_wiggle * sin(share * TAU * maxf(round(length / with.maker_wiggle_every), 1.0))
	return 0.0


## The page itself: lays out the buttons, draws the sheets, the gutter seen
## from above and the things, and lets the things be picked up and moved.
class MakerCanvas:
	extends Control

	const TOKEN: float = 25.0 * Style.U
	const ROW_HIGH: float = 88.0 * Style.U
	const STRIP_HIGH: float = 180.0 * Style.U
	const TRAY_HIGH: float = 104.0 * Style.U

	var maker: GutterMaker = null

	var _back: UiButton = null
	var _sail: UiButton = null
	var _clear: UiButton = null
	var _options: Dictionary[StringName, Array] = {}
	var _extra_buttons: Dictionary[StringName, UiButton] = {}
	## The gutter's line on the strip, from the top to the drain.
	var _line: PackedVector2Array = PackedVector2Array()
	## How many pixels of the strip a metre of gutter takes.
	var _per_metre: float = 1.0
	## Where the name of each thing in the gutter goes, worked out each time
	## the page is drawn, and which names sit a row away from their thing.
	var _name_spots: Dictionary[StringName, Rect2] = {}
	var _name_far: Dictionary[StringName, bool] = {}
	## The thing being dragged, where the pointer is, and where it went down.
	var _held: StringName = &""
	var _held_at: Vector2 = Vector2.ZERO
	var _pressed_at: Vector2 = Vector2.ZERO

	func _ready() -> void:
		add_to_group(Style.STYLED)
		_back = UiButton.new("← Club")
		_back.pressed.connect(func() -> void: maker.closed.emit())
		add_child(_back)
		_sail = UiButton.new("Sail it", true)
		_sail.tall = Style.CONTROL_HEIGHT * 1.3
		_sail.font_size = Style.T_LEDE
		_sail.tint = 3
		_sail.pressed.connect(func() -> void: maker.made.emit(maker.build()))
		add_child(_sail)
		_clear = UiButton.new("Empty it")
		_clear.pressed.connect(func() -> void:
			GutterMaker.placed.clear()
			refresh()
		)
		add_child(_clear)
		for picking: Dictionary in GutterMaker.CHOICES:
			var id: StringName = picking[&"id"]
			var group: ButtonGroup = ButtonGroup.new()
			var buttons: Array[UiButton] = []
			var options: Array = picking[&"options"]
			for index: int in options.size():
				var button: UiButton = UiButton.new(options[index] as String)
				button.toggle_mode = true
				button.button_group = group
				button.tint = picking[&"tint"]
				button.font_size = Style.T_CAPTION
				button.pressed.connect(_pick.bind(id, index))
				add_child(button)
				buttons.append(button)
			_options[id] = buttons
		for extra: Array in GutterMaker.EXTRAS:
			var button: UiButton = UiButton.new(extra[1] as String)
			button.toggle_mode = true
			button.tint = 1
			button.toggled.connect(func(on: bool) -> void: GutterMaker.extras[extra[0] as StringName] = on)
			add_child(button)
			_extra_buttons[extra[0] as StringName] = button
		resized.connect(refresh)

	func restyle() -> void:
		queue_redraw()

	func _pick(id: StringName, index: int) -> void:
		GutterMaker.choice[id] = index
		refresh()

	## Sets the buttons to what is chosen, lays the page out and draws it again.
	func refresh() -> void:
		if _back == null or maker.tuning == null:
			return
		# A shorter gutter holds fewer things, and each needs its own room.
		maker.settle()
		for id: StringName in _options:
			var buttons: Array = _options[id]
			for index: int in buttons.size():
				(buttons[index] as UiButton).set_pressed_no_signal(index == GutterMaker.choice[id])
				(buttons[index] as UiButton).queue_redraw()
		for id: StringName in _extra_buttons:
			_extra_buttons[id].set_pressed_no_signal(GutterMaker.extras[id] and not maker.shut_out(id))
			_extra_buttons[id].disabled = maker.shut_out(id)
			_extra_buttons[id].modulate.a = 0.4 if maker.shut_out(id) else 1.0
			_extra_buttons[id].queue_redraw()
		var page: Rect2 = _page()
		_back.size = _back.get_combined_minimum_size()
		_back.position = Vector2(page.position.x, 22.0 * Style.U)
		for index: int in GutterMaker.CHOICES.size():
			var sheet: Rect2 = _choice_sheet(index)
			var buttons: Array = _options[GutterMaker.CHOICES[index][&"id"] as StringName]
			var gap: float = Style.CHIP_GAP * 0.7
			var wide: float = (sheet.size.x - Style.SHEET_PAD * 1.4 - gap * float(buttons.size() - 1)) / float(buttons.size())
			for place: int in buttons.size():
				var button: UiButton = buttons[place]
				button.custom_minimum_size = Vector2(wide, 0.0)
				button.size = Vector2(wide, Style.BUTTON_HEIGHT)
				button.position = Vector2(
					sheet.position.x + Style.SHEET_PAD * 0.7 + float(place) * (wide + gap), sheet.end.y - Style.SHEET_PAD * 0.7 - Style.BUTTON_HEIGHT
				)
		var foot: float = _things_sheet().end.y + Style.GRID_GAP
		var pen: float = page.position.x
		for id: StringName in _extra_buttons:
			var button: UiButton = _extra_buttons[id]
			button.size = button.get_combined_minimum_size()
			button.position = Vector2(pen, foot + (_sail.tall - button.size.y) * 0.5)
			pen += button.size.x + Style.CHIP_GAP
		_clear.size = _clear.get_combined_minimum_size()
		_clear.position = Vector2(pen + Style.GRID_GAP, foot + (_sail.tall - _clear.size.y) * 0.5)
		_sail.size = _sail.get_combined_minimum_size()
		_sail.position = Vector2(page.end.x - _sail.size.x, foot)
		_trace()
		queue_redraw()

	func _page() -> Rect2:
		var wide: float = minf(GutterMaker.PAGE_MAX, size.x - Style.GUTTER * 2.0)
		return Rect2((size.x - wide) * 0.5, 0.0, wide, size.y)

	func _head() -> Rect2:
		var page: Rect2 = _page()
		return Rect2(page.position.x, 84.0 * Style.U, page.size.x, 92.0 * Style.U)

	## The sheet a choice sits in. Three across the first row, two across the second.
	func _choice_sheet(index: int) -> Rect2:
		var page: Rect2 = _page()
		var top: float = _head().end.y + Style.GRID_GAP * 0.7
		var gap: float = Style.GRID_GAP * 0.7
		if index < 3:
			var wide: float = (page.size.x - gap * 2.0) / 3.0
			return Rect2(page.position.x + float(index) * (wide + gap), top, wide, ROW_HIGH)
		var first: float = (page.size.x - gap) * 0.62
		if index == 3:
			return Rect2(page.position.x, top + ROW_HIGH + gap, first, ROW_HIGH)
		return Rect2(page.position.x + first + gap, top + ROW_HIGH + gap, page.size.x - first - gap, ROW_HIGH)

	func _things_sheet() -> Rect2:
		var page: Rect2 = _page()
		var top: float = _choice_sheet(3).end.y + Style.GRID_GAP * 0.7
		return Rect2(page.position.x, top, page.size.x, STRIP_HIGH + TRAY_HIGH)

	func _strip() -> Rect2:
		var sheet: Rect2 = _things_sheet()
		return Rect2(sheet.position, Vector2(sheet.size.x, STRIP_HIGH))

	## Works out the gutter's line on the strip: seen from above, turned so
	## its two ends are level, and scaled to fit.
	func _trace() -> void:
		var curve: Curve3D = maker.path()
		var long: float = curve.get_baked_length()
		var first: Vector3 = curve.sample_baked(0.0)
		var last: Vector3 = curve.sample_baked(long)
		var chord: Vector2 = Vector2(last.x - first.x, last.z - first.z)
		var turn: float = -chord.angle()
		var strip: Rect2 = _strip()
		var room: float = strip.size.x - 150.0 * Style.U
		# Every gutter is drawn to the same scale, so a short one looks short.
		var scale_by: float = room / maker.tuning.maker_lengths[maker.tuning.maker_lengths.size() - 1]
		_per_metre = scale_by
		_line = PackedVector2Array()
		var steps: int = 72
		var flat: PackedVector2Array = PackedVector2Array()
		var low: float = INF
		var high: float = -INF
		for step: int in steps + 1:
			var spot: Vector3 = curve.sample_baked(long * float(step) / float(steps))
			var seen: Vector2 = Vector2(spot.x - first.x, spot.z - first.z).rotated(turn) * scale_by
			flat.append(seen)
			low = minf(low, seen.y)
			high = maxf(high, seen.y)
		# The line sits a little low, so that the things on it, which ride a
		# little high, have as much room over them for a name as under them.
		var from: Vector2 = Vector2(
			strip.position.x + (strip.size.x - chord.length() * scale_by) * 0.5, strip.get_center().y + TOKEN * 0.2 - (low + high) * 0.5
		)
		for seen: Vector2 in flat:
			_line.append(from + seen)

	## Where on the strip a share of the way down the gutter is.
	func _on_line(share: float) -> Vector2:
		var spot: float = clampf(share, 0.0, 1.0) * float(_line.size() - 1)
		var before: int = mini(int(spot), _line.size() - 2)
		return _line[before].lerp(_line[before + 1], spot - float(before))

	## The share of the way down the gutter nearest a point on the page, within where things can go.
	func _share_near(point: Vector2) -> float:
		var best: float = 0.0
		var nearest: float = INF
		for index: int in _line.size():
			var away: float = _line[index].distance_squared_to(point)
			if away < nearest:
				nearest = away
				best = float(index) / float(_line.size() - 1)
		return best

	## Where each thing is drawn: on the gutter if it is in, in the tray if not.
	func _token_spot(id: StringName) -> Vector2:
		if id == _held:
			return _held_at
		if maker.is_in(id):
			return _on_line(_line_share(GutterMaker.placed[id])) + Vector2(0.0, -TOKEN * 0.2)
		var sheet: Rect2 = _things_sheet()
		var place: int = 0
		for thing: Dictionary in GutterMaker.THINGS:
			if thing[&"id"] == id:
				break
			place += 1
		var step: float = (sheet.size.x - Style.SHEET_PAD * 2.0) / float(GutterMaker.THINGS.size())
		return Vector2(sheet.position.x + Style.SHEET_PAD + step * (float(place) + 0.5), sheet.position.y + STRIP_HIGH + TRAY_HIGH * 0.42)

	## Things sit between the top of the gutter and the drain, not on either.
	func _line_share(placed_share: float) -> float:
		return maker.distance_at(placed_share) / maker.length()

	## How big a thing is drawn: full size in the tray and in the hand, and
	## on the gutter no bigger than the room a thing has, so that two side
	## by side never touch.
	func _token_reach(id: StringName) -> float:
		if id == _held or not maker.is_in(id):
			return TOKEN
		return minf(TOKEN, maker.tuning.maker_spacing * _per_metre * 0.5 - Style.STROKE)

	func _gui_input(event: InputEvent) -> void:
		var button: InputEventMouseButton = event as InputEventMouseButton
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if button != null and button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				for thing: Dictionary in GutterMaker.THINGS:
					var id: StringName = thing[&"id"]
					if not maker.shut_out(id) and _token_spot(id).distance_to(button.position) <= TOKEN * 1.25:
						_held = id
						_held_at = button.position
						_pressed_at = button.position
						queue_redraw()
						accept_event()
						return
			elif _held != &"":
				_let_go(button.position)
				accept_event()
		elif motion != null and _held != &"":
			_held_at = motion.position
			queue_redraw()

	## Sets down what is held: in the gutter if it is over it, back in the
	## tray if not. A press without a drag drops a thing from the tray into
	## the biggest gap, and takes a thing in the gutter out again.
	func _let_go(at: Vector2) -> void:
		var id: StringName = _held
		_held = &""
		var was_in: bool = GutterMaker.placed.has(id)
		var first: float = maker.tuning.maker_first / maker.length()
		var last: float = 1.0 - maker.tuning.maker_end_room / maker.length()
		if at.distance_to(_pressed_at) < TOKEN * 0.4:
			if was_in:
				GutterMaker.placed.erase(id)
			elif not maker.is_full():
				GutterMaker.placed[id] = _biggest_gap()
				maker.settle(id)
		elif _strip().grow(TOKEN).has_point(at):
			# A full gutter takes no more: the thing goes back in the tray.
			if was_in or not maker.is_full():
				GutterMaker.placed[id] = clampf(inverse_lerp(first, last, _share_near(at)), 0.0, 1.0)
				maker.settle(id)
		else:
			GutterMaker.placed.erase(id)
		queue_redraw()

	## The middle of the longest empty stretch of gutter.
	func _biggest_gap() -> float:
		var taken: Array[float] = [0.0, 1.0]
		for id: StringName in GutterMaker.placed:
			if not maker.shut_out(id):
				taken.append(GutterMaker.placed[id])
		taken.sort()
		var best: float = 0.5
		var widest: float = 0.0
		for index: int in taken.size() - 1:
			if taken[index + 1] - taken[index] > widest:
				widest = taken[index + 1] - taken[index]
				best = (taken[index] + taken[index + 1]) * 0.5
		return best

	## Finds a clear place on the strip for the name of each thing in the
	## gutter: right under it if there is room, right over it if not, and a
	## row further off when its neighbours are in the way. Nothing here lies
	## over a thing, another name, the boat, the drain or the words on the
	## strip.
	func _place_names(taken: Array[Rect2]) -> void:
		_name_spots.clear()
		_name_far.clear()
		var font: Font = Style.sans(600.0)
		var small: int = Style.T_CAPTION - 6
		var high: float = float(small) * 1.35
		var gap: float = Style.STROKE * 1.5
		var within: Rect2 = _strip().grow(-Style.STROKE * 3.0)
		var order: Array[StringName] = []
		for thing: Dictionary in GutterMaker.THINGS:
			var id: StringName = thing[&"id"]
			if maker.is_in(id) and id != _held:
				order.append(id)
				var reach: float = _token_reach(id)
				taken.append(Rect2(_token_spot(id) - Vector2(reach, reach), Vector2(reach, reach) * 2.0).grow(gap * 0.5))
		order.sort_custom(func(a: StringName, b: StringName) -> bool: return GutterMaker.placed[a] < GutterMaker.placed[b])
		for id: StringName in order:
			var name: String = ""
			for thing: Dictionary in GutterMaker.THINGS:
				if thing[&"id"] == id:
					name = thing[&"name"]
			var wide: float = font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, small).x + float(small) * 0.8
			var middle: Vector2 = _token_spot(id)
			var reach: float = _token_reach(id)
			for step: int in 8:
				@warning_ignore("integer_division")
				var row: int = step / 2
				var away: float = reach + gap + float(row) * (high + gap)
				var pill: Rect2 = Rect2(middle.x - wide * 0.5, middle.y + away if step % 2 == 0 else middle.y - away - high, wide, high)
				var is_clear: bool = within.encloses(pill)
				for other: Rect2 in taken:
					if other.intersects(pill.grow(gap * 0.5)):
						is_clear = false
				if is_clear:
					_name_spots[id] = pill
					_name_far[id] = row > 0
					taken.append(pill)
					break

	func _draw() -> void:
		if maker.tuning == null or _line.is_empty():
			return
		draw_rect(Rect2(Vector2.ZERO, size), Style.cream())
		# The page head.
		var head: Rect2 = _head()
		Style.draw_box(self, head, Style.pale(4), Style.RADIUS_BLOCK)
		var at: Vector2 = head.position + Vector2(Style.BLOCK_PAD * 1.1, head.size.y * 0.5 + Style.T_PAGE * 0.1)
		Style.draw_words(self, Style.display(54.0), at, "Make a gutter", HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_PAGE, Style.INK_ON_PASTEL)
		Style.draw_words(
			self, Style.sans(), at + Vector2(0.0, 24.0 * Style.U), "Pick how it runs. Put things in it. Then sail it.",
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(17.0 * Style.U), Style.soft(4),
		)
		var across: float = head.size.y - Style.BLOCK_PAD * 0.7
		Shapes.draw(
			self, Shapes.Kind.BEND, Rect2(head.end - Vector2(Style.BLOCK_PAD * 1.2 + across, head.size.y - Style.BLOCK_PAD * 0.35), Vector2(across, across)),
			Style.lit(4), Style.INK_ON_PASTEL, Style.PAPER_ON_PASTEL,
		)
		# The choices.
		for index: int in GutterMaker.CHOICES.size():
			var sheet: Rect2 = _choice_sheet(index)
			Style.draw_box(self, sheet, Style.paper(), Style.RADIUS_SHEET, Style.ink(), Style.STROKE)
			var label: String = GutterMaker.CHOICES[index][&"label"]
			if index == 0:
				label += "   %d m" % int(maker.length())
			Style.draw_label(self, sheet.position + Vector2(Style.SHEET_PAD, Style.SHEET_PAD * 0.75 + Style.T_LABEL * 0.8), label, Style.muted())
		# The gutter from above, and the tray under it.
		var things: Rect2 = _things_sheet()
		Style.draw_box(self, things, Style.paper(), Style.RADIUS_SHEET, Style.ink(), Style.STROKE)
		var strip: Rect2 = _strip().grow(-Style.STROKE * 2.0)
		Style.draw_box(self, strip, Style.pale(3), Style.RADIUS_SHEET - Style.STROKE * 2.0)
		var strip_label: Vector2 = strip.position + Vector2(Style.SHEET_PAD, Style.SHEET_PAD * 0.6 + Style.T_LABEL * 0.8)
		Style.draw_label(self, strip_label, "Your gutter, from above", Style.soft(3))
		draw_polyline(_line, Style.INK_ON_PASTEL, 22.0 * Style.U, true)
		draw_polyline(_line, Style.lit(3), 22.0 * Style.U - Style.STROKE * 2.0, true)
		for end: Vector2 in [_line[0], _line[_line.size() - 1]]:
			draw_circle(end, 11.0 * Style.U, Style.INK_ON_PASTEL)
			draw_circle(end, 11.0 * Style.U - Style.STROKE, Style.lit(3))
		# The top of the gutter has the boat. The bottom has the drain.
		var boat: float = 46.0 * Style.U
		var boat_box: Rect2 = Rect2(_line[0] - Vector2(boat * 0.5, boat * 0.8), Vector2(boat, boat))
		Shapes.draw(self, Shapes.Kind.BOAT, boat_box, Style.lit(2), Style.INK_ON_PASTEL, Style.PAPER_ON_PASTEL)
		var drain: Rect2 = Rect2(_line[_line.size() - 1] - Vector2(12.0, 12.0) * Style.U, Vector2(24.0, 24.0) * Style.U)
		Style.draw_box(self, drain, Style.INK_ON_PASTEL, 6.0 * Style.U)
		for bar: int in 3:
			draw_rect(Rect2(drain.position + Vector2(5.0 + 5.5 * float(bar), 5.0) * Style.U, Vector2(2.6, 14.0) * Style.U), Style.lit(3))
		Style.draw_label(
			self, Vector2(things.position.x + Style.SHEET_PAD, things.position.y + STRIP_HIGH + Style.T_LABEL * 1.3),
			"Press a thing to put it in. Drag it to move it.", Style.muted(), Style.T_LABEL - 4,
		)
		# What is in it, in words.
		var count: int = maker.count()
		var said: String = "Nothing in it yet" if count == 0 else ("1 thing in it" if count == 1 else "%d things in it" % count)
		if maker.is_full():
			said += ". It is full."
		var said_wide: float = Style.sans(600.0).get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x
		var tag: Rect2 = Rect2(
			strip.end.x - said_wide - Style.SHEET_PAD * 2.2, strip.position.y + Style.SHEET_PAD * 0.5, said_wide + Style.SHEET_PAD * 1.2,
			Style.T_CAPTION * 1.9,
		)
		Style.draw_box(self, tag, Style.PAPER_ON_PASTEL, tag.size.y * 0.5)
		Style.draw_words(
			self, Style.sans(600.0), tag.position + Vector2(Style.SHEET_PAD * 0.6, tag.size.y * 0.5 + Style.T_CAPTION * 0.35), said,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION, Style.INK_ON_PASTEL,
		)
		# The things, with the one in the hand on top. Names find their own clear places.
		_place_names([
			boat_box, drain.grow(Style.STROKE), tag,
			Rect2(strip_label - Vector2(0.0, Style.T_LABEL), Vector2(Style.label_width("Your gutter, from above"), Style.T_LABEL * 1.4)),
		])
		for thing: Dictionary in GutterMaker.THINGS:
			if thing[&"id"] != _held:
				_draw_token(thing)
		for thing: Dictionary in GutterMaker.THINGS:
			if thing[&"id"] == _held:
				_draw_token(thing)

	## One thing: a round paper token with its picture, and its name by it.
	## One that cannot go in, because of where the gutter is or because the
	## gutter is full, waits in the tray, drawn faintly.
	func _draw_token(thing: Dictionary) -> void:
		var id: StringName = thing[&"id"]
		var middle: Vector2 = _token_spot(id)
		var is_in: bool = maker.is_in(id) and id != _held
		var shut: bool = maker.shut_out(id) or (maker.is_full() and not maker.is_in(id) and id != _held)
		var tint: int = Style.tint(GutterMaker.THINGS.find(thing))
		var ink: Color = Color(Style.INK_ON_PASTEL, 0.3 if shut else 1.0)
		var reach: float = _token_reach(id)
		if id == _held:
			draw_circle(middle + Style.SHADOW_LIFT, reach, Style.lit(tint))
		draw_circle(middle, reach, ink)
		draw_circle(middle, reach - Style.STROKE, Style.pale2(tint) if is_in or id == _held else Style.PAPER_ON_PASTEL)
		draw_set_transform(middle, 0.0, Vector2.ONE * reach / 50.0)
		_draw_picture(id, ink, Style.lit(tint))
		draw_set_transform(Vector2.ZERO)
		Style.note(self, Rect2(middle - Vector2(reach, reach), Vector2(reach, reach) * 2.0), "token " + String(id))
		var name: String = thing[&"name"]
		var font: Font = Style.sans(600.0)
		var small: int = Style.T_CAPTION - 6
		var wide: float = font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, small).x
		var under: Vector2 = middle + Vector2(-wide * 0.5, reach + float(small) * 1.15)
		if is_in:
			# On the gutter the name sits on a paper pill, so it reads over the water.
			if not _name_spots.has(id):
				if Style.watching:
					Style.seen.append([
						self, Style.Seen.WORDS, Rect2(under, Vector2(wide, float(small))), name, "left out: no clear place for it",
						Engine.get_process_frames(),
					])
				return
			var pill: Rect2 = _name_spots[id]
			if _name_far[id]:
				# A name that had to go a row away is tied to its thing by a thin line.
				var toward: float = signf(pill.get_center().y - middle.y)
				draw_line(
					middle + Vector2(0.0, reach * toward), Vector2(middle.x, pill.get_center().y), Style.INK_ON_PASTEL, Style.STROKE_FINE
				)
			Style.draw_box(self, pill, Style.PAPER_ON_PASTEL, float(small) * 0.6)
			under = pill.position + Vector2(float(small) * 0.4, float(small) * 0.95)
		Style.draw_words(self, font, under, name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, small, Color(Style.INK_ON_PASTEL if is_in else Style.ink(), 0.35 if shut else 1.0))

	## A chunky picture of a thing, drawn in a box 100 across around the middle.
	func _draw_picture(id: StringName, ink: Color, lit: Color) -> void:
		match id:
			&"leaves":
				for leaf: Array in [[Vector2(-12.0, 6.0), -0.5], [Vector2(12.0, 2.0), 0.6], [Vector2(0.0, -12.0), 0.1]]:
					var spine: Vector2 = Vector2.UP.rotated(leaf[1] as float)
					var side: Vector2 = spine.orthogonal()
					var at: Vector2 = leaf[0]
					draw_colored_polygon(PackedVector2Array([
						at + spine * 17.0, at + side * 9.0, at - spine * 17.0, at - side * 9.0,
					]), lit if at.y < 0.0 else ink)
			&"branch":
				draw_line(Vector2(-26.0, 10.0), Vector2(24.0, -10.0), ink, 9.0, true)
				draw_line(Vector2(0.0, 0.0), Vector2(14.0, 16.0), ink, 5.0, true)
				draw_line(Vector2(8.0, -4.0), Vector2(4.0, -20.0), ink, 5.0, true)
				draw_colored_polygon(_oval(Vector2(4.0, -22.0), Vector2(5.0, 8.0)), lit)
				draw_colored_polygon(_oval(Vector2(17.0, 18.0), Vector2(8.0, 5.0)), lit)
			&"bricks":
				for brick: Rect2 in [Rect2(-26.0, 2.0, 24.0, 12.0), Rect2(2.0, 2.0, 24.0, 12.0), Rect2(-12.0, -13.0, 24.0, 12.0)]:
					draw_rect(brick, ink if brick.position.y > 0.0 else lit)
			&"can":
				draw_colored_polygon(PackedVector2Array([Vector2(-24.0, -12.0), Vector2(14.0, -15.0), Vector2(14.0, 15.0), Vector2(-24.0, 12.0)]), ink)
				draw_colored_polygon(_oval(Vector2(14.0, 0.0), Vector2(6.0, 15.0)), lit)
				draw_line(Vector2(-10.0, -13.0), Vector2(-10.0, 13.0), lit, 2.0)
				draw_line(Vector2(2.0, -14.0), Vector2(2.0, 14.0), lit, 2.0)
			&"dip":
				draw_colored_polygon(PackedVector2Array([Vector2(-30.0, -8.0), Vector2(30.0, -8.0), Vector2(18.0, 14.0), Vector2(-18.0, 14.0)]), ink)
				draw_rect(Rect2(-30.0, -18.0, 60.0, 8.0), lit)
			&"gravel":
				for stone: Vector2 in [Vector2(-16.0, 8.0), Vector2(0.0, 12.0), Vector2(16.0, 6.0), Vector2(-8.0, -6.0), Vector2(9.0, -9.0)]:
					draw_circle(stone, 7.0, ink if int(stone.x) % 3 != 0 else lit)
			&"pothole":
				draw_colored_polygon(_oval(Vector2(0.0, 2.0), Vector2(26.0, 15.0)), ink)
				draw_colored_polygon(_oval(Vector2(0.0, 5.0), Vector2(15.0, 7.0)), lit)
			&"crack_a", &"crack_b":
				draw_polyline(PackedVector2Array([
					Vector2(-24.0, -18.0), Vector2(-6.0, -6.0), Vector2(-14.0, 4.0), Vector2(8.0, 8.0), Vector2(2.0, 18.0), Vector2(24.0, 20.0),
				]), ink, 6.0, true)
			&"hose":
				draw_arc(Vector2(-4.0, 2.0), 16.0, 0.6, TAU, 28, lit, 7.0, true)
				draw_line(Vector2(9.0, 11.0), Vector2(28.0, 11.0), ink, 7.0, true)
				draw_circle(Vector2(28.0, 22.0), 4.0, ink)
			&"pipe":
				draw_rect(Rect2(-18.0, -26.0, 13.0, 40.0), ink)
				draw_rect(Rect2(-18.0, 4.0, 34.0, 13.0), ink)
				draw_circle(Vector2(22.0, 22.0), 5.0, lit)
				draw_circle(Vector2(26.0, 8.0), 4.0, lit)
			&"grate":
				draw_rect(Rect2(-22.0, -18.0, 44.0, 36.0), ink)
				for bar: int in 4:
					draw_rect(Rect2(-16.0 + 9.5 * float(bar), -12.0, 5.0, 24.0), lit)
			&"hydrant":
				draw_rect(Rect2(-11.0, -12.0, 22.0, 34.0), ink)
				draw_circle(Vector2(0.0, -14.0), 12.0, ink)
				draw_rect(Rect2(-20.0, -4.0, 40.0, 9.0), ink)
				draw_rect(Rect2(-16.0, 20.0, 32.0, 6.0), lit)
				draw_circle(Vector2(0.0, 2.0), 4.0, lit)
			&"main":
				for jet: float in [-0.7, 0.0, 0.7]:
					draw_line(Vector2(0.0, 18.0), Vector2(jet * 26.0, -20.0 + absf(jet) * 14.0), lit, 7.0, true)
				draw_rect(Rect2(-24.0, 14.0, 48.0, 10.0), ink)

	func _oval(middle: Vector2, reach: Vector2) -> PackedVector2Array:
		var points: PackedVector2Array = PackedVector2Array()
		for corner: int in 20:
			var angle: float = TAU * float(corner) / 20.0
			points.append(middle + Vector2(cos(angle), sin(angle)) * reach)
		return points
