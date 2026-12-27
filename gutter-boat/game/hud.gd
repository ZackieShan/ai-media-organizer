class_name Hud
extends Control
## What the kid sees over the gutter during a run, made to be read by
## someone who cannot read much yet, in the style guide's look: outlined
## paper panels, small uppercase labels, pill meters and big figures.
##
## Top left: breath and rocks. Top middle: the gutter as a track with the
## boat on it, and the wind. Top right: the clock, the speed, and what
## shape the boat is in, part by part. While the pointer is held down it
## draws the breath as an arrow. Until the kid has blown once and set a
## rock down once, it says how. Along the bottom it says what has just
## happened, when something has.
##
## It only redraws when something it shows has changed.

const MARGIN: float = 22.0 * Style.U
const PANEL_WIDE: float = 330.0 * Style.U
const ROW: float = 30.0 * Style.U
const METER_HIGH: float = 16.0 * Style.U
## Speed that fills the speed meter.
const FAST: float = 2.0
## How many dots go on one row of the boat panel before a new row starts.
const DOTS_ACROSS: int = 20

## The sheets and bubbles the HUD has up, where they are on the screen.
## Filled in each time it draws. Tags over things in the water keep out
## from under them, and the layout checks read it.
static var covered: Array[Rect2] = []

## True once the kid has done each thing, so the hint for it stops. They
## outlast a change of gutter.
static var has_blown: bool = false
static var has_set_rock: bool = false

var tuning: Tuning
var kid: Kid
var pointer: PointerInput
var street: Street
var wind: Wind
## The boat on the water, or null at the bench.
var boat: FloatingBody = null
## What has just happened, for the bottom of the screen. Empty for nothing.
var message: String = ""
## Something good that has just happened, shown for a few seconds.
var cheer: String = ""

var _top_speed: float = 0.0
var _followed: FloatingBody = null
var _shown: String = ""
var _cheer_left: float = 0.0
## The panels along the top, as they were last drawn.
var _top_sheets: Array[Rect2] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(Style.STYLED)
	kid.blew.connect(func() -> void: has_blown = true)
	kid.rock_set.connect(func() -> void: has_set_rock = true)


func restyle() -> void:
	queue_redraw()


## Says something good at the bottom of the screen for a few seconds.
func say(words: String, seconds: float = 3.5) -> void:
	cheer = words
	_cheer_left = seconds


## Stops saying whatever it was saying.
func hush() -> void:
	cheer = ""
	_cheer_left = 0.0


func _process(delta: float) -> void:
	if boat != _followed:
		_followed = boat
		_top_speed = 0.0
	if boat != null:
		_top_speed = maxf(_top_speed, boat.linear_velocity.length())
	if _cheer_left > 0.0:
		_cheer_left -= delta
		if _cheer_left <= 0.0:
			cheer = ""
	# Nothing to redraw for when no frames are being drawn (the command line checks).
	if not RenderingServer.render_loop_enabled:
		return
	var now: String = _what_shows()
	if now != _shown:
		_shown = now
		queue_redraw()


## Everything the HUD shows, rounded to what can be seen. When this has not
## changed there is nothing to redraw.
func _what_shows() -> String:
	if boat == null or not kid.active:
		return "%s|%s" % [message, cheer]
	var parts: String = ""
	var built: BuiltBoat = boat as BuiltBoat
	var clock: int = 0
	if built != null:
		var ship: ShipLog = built.ship
		parts = "%s%s%s%d%d" % [ship.gone, ship.loose, ship.flooded, int(ship.worst_knock * 10.0), int(_soaked() * 50.0)]
		clock = int(ship.time)
	var blowing: Vector2 = Vector2.ZERO
	if wind != null:
		blowing = Vector2(wind.velocity.x, wind.velocity.z).snappedf(0.25)
	var drag: String = ""
	if pointer.is_down:
		drag = "%s%s" % [pointer.screen_position.snappedf(6.0), kid.is_blowing()]
	return "%d|%d|%d|%d|%d|%d|%s|%s|%s|%s|%s|%s|%s" % [
		int(kid.lungs * 120.0), kid.rocks_in_hand, int(boat.course.x * 4.0), int(boat.linear_velocity.length() * 10.0),
		int(_top_speed * 10.0), clock, parts, blowing, drag, has_blown, has_set_rock, message, cheer,
	]


## True if a box on the screen lies under, or right beside, one of the HUD's sheets.
static func covers(box: Rect2) -> bool:
	for sheet: Rect2 in covered:
		if sheet.grow(Style.CHIP_GAP).intersects(box):
			return true
	return false


func _draw() -> void:
	covered.clear()
	_top_sheets.clear()
	if boat != null and kid.active:
		_draw_hands()
		_draw_course()
		_draw_boat()
		_draw_breath_arrow()
		_draw_hint()
	_draw_message()


## Top left: breath and rocks.
func _draw_hands() -> void:
	var box: Rect2 = Rect2(MARGIN, MARGIN, PANEL_WIDE, Style.SHEET_PAD * 2.0 + ROW * 2.0)
	_sheet(box)
	var at: Vector2 = box.position + Vector2(Style.SHEET_PAD, Style.SHEET_PAD)
	var label_wide: float = 86.0 * Style.U
	var meter_wide: float = box.size.x - Style.SHEET_PAD * 2.0 - label_wide
	_label("Breath", at, ROW)
	var low: bool = kid.lungs < 0.25
	Style.draw_meter(
		self, Rect2(at + Vector2(label_wide, (ROW - METER_HIGH) * 0.5), Vector2(meter_wide, METER_HIGH)), kid.lungs,
		Style.lit(2) if low else Style.lit(3),
	)
	at.y += ROW
	_label("Rocks", at, ROW)
	var reach: float = METER_HIGH * 0.55
	for rock: int in tuning.rock_count:
		var step: float = minf(reach * 2.5, (meter_wide - reach * 2.0) / float(maxi(tuning.rock_count - 1, 1)))
		var middle: Vector2 = at + Vector2(label_wide + reach + float(rock) * step, ROW * 0.5)
		if rock < kid.rocks_in_hand:
			draw_circle(middle, reach, Style.ink())
			draw_circle(middle, reach - Style.STROKE, Style.pale2(4))
		else:
			# Set down already: an empty place, drawn quietly.
			draw_circle(middle, reach, Style.line())
			draw_circle(middle, reach - Style.STROKE, Style.paper())
		if rock == tuning.rock_count - 1:
			Style.note(self, Rect2(at + Vector2(label_wide, ROW * 0.5 - reach), Vector2(middle.x + reach - at.x - label_wide, reach * 2.0)), "rocks")


## Top middle: the gutter as a track, with the boat on it and the drain at the end.
func _draw_course() -> void:
	var wide: float = minf(size.x - 2.0 * (MARGIN + PANEL_WIDE + Style.GRID_GAP), 560.0 * Style.U)
	if wide < 200.0 * Style.U:
		return
	var box: Rect2 = Rect2((size.x - wide) * 0.5, MARGIN, wide, Style.SHEET_PAD * 2.0 + ROW * 2.0)
	_sheet(box)
	var inside: float = wide - Style.SHEET_PAD * 2.0
	var track: Rect2 = Rect2(
		box.position + Vector2(Style.SHEET_PAD, Style.SHEET_PAD + (ROW - METER_HIGH) * 0.5),
		Vector2(inside - METER_HIGH * 1.6, METER_HIGH),
	)
	var share: float = clampf(boat.course.x / maxf(street.drain_start(), 1.0), 0.0, 1.0)
	Style.draw_meter(self, track, share, Style.lit(3))
	# The drain: an ink block at the end of the track.
	Style.draw_box(
		self, Rect2(track.end + Vector2(METER_HIGH * 0.3, -METER_HIGH * 1.15), Vector2(METER_HIGH * 1.3, METER_HIGH * 1.3)),
		Style.ink(), Style.RADIUS_TAG * 0.4,
	)
	# The boat: the little hull and sail, riding the track.
	var across: float = ROW * 1.15
	var spot: Vector2 = Vector2(lerpf(track.position.x + METER_HIGH * 0.5, track.end.x - METER_HIGH * 0.5, share), track.position.y)
	Shapes.draw(
		self, Shapes.Kind.BOAT, Rect2(spot - Vector2(across * 0.5, across * 0.78), Vector2(across, across)), Style.lit(2),
		Style.ink(), Style.paper(),
	)
	var at: Vector2 = box.position + Vector2(Style.SHEET_PAD, Style.SHEET_PAD + ROW)
	_label("%d of %d m" % [int(boat.course.x), int(street.drain_start())], at, ROW)
	_draw_wind(Vector2(box.end.x - Style.SHEET_PAD, at.y + ROW * 0.5))


## An arrow that points the way the wind is blowing, as seen on the
## screen, and a word for how hard.
func _draw_wind(right_middle: Vector2) -> void:
	if wind == null:
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var blowing: Vector3 = wind.velocity
	blowing.y = 0.0
	var speed: float = blowing.length()
	var strength: float = clampf(speed / maxf(tuning.wind_speed_downpour, 0.1), 0.0, 1.0)
	var word: String = "Still air"
	if strength > 0.66:
		word = "Strong wind"
	elif strength > 0.33:
		word = "Windy"
	elif speed >= 0.2:
		word = "Light wind"
	var wide: float = Style.label_width(word)
	var reach: float = ROW * 0.42
	var middle: Vector2 = right_middle - Vector2(reach, 0.0)
	Style.draw_label(self, Vector2(middle.x - reach - Style.CHIP_GAP - wide, right_middle.y + Style.T_LABEL * 0.36), word, Style.muted())
	if speed < 0.2:
		draw_circle(middle, reach * 0.3, Style.ink())
		return
	var from: Vector3 = boat.global_position
	var on_screen: Vector2 = camera.unproject_position(from + blowing / speed * 0.3) - camera.unproject_position(from)
	if on_screen.length() < 1.0:
		return
	var along: Vector2 = on_screen.normalized() * reach * lerpf(0.6, 1.0, strength)
	_arrow(middle - along, middle + along, reach * 0.36, Style.ink(), Color.TRANSPARENT)


## Top right: the clock, how fast, and what shape the boat is in.
func _draw_boat() -> void:
	var built: BuiltBoat = boat as BuiltBoat
	var inner: float = PANEL_WIDE - Style.SHEET_PAD * 2.0
	var label_wide: float = 86.0 * Style.U
	var meter_wide: float = inner - label_wide
	var caption: Font = Style.sans(600.0)
	# What shape the boat is in is worked out first, because a big boat
	# needs more rows of dots and more lines of words, and the panel grows
	# to hold them.
	var count: int = 0
	var loose: int = 0
	var flooded: int = 0
	var said: String = ""
	var dot_step: float = METER_HIGH * 1.25
	var dot_rows: int = 1
	var said_lines: int = 1
	if built != null:
		var ship: ShipLog = built.ship
		count = ship.gone.size()
		for part: int in count:
			if ship.gone[part] != 0:
				continue
			if ship.flooded[part] != 0:
				flooded += 1
			elif ship.loose[part] != 0:
				loose += 1
		# The same in words: colour and shape never carry it alone.
		var words: PackedStringArray = PackedStringArray(["%d of %d on" % [ship.kept(), count]])
		if loose > 0:
			words.append("%d loose" % loose)
		if flooded > 0:
			words.append("%d full of water" % flooded)
		if ship.worst_knock >= 0.1:
			words.append("hardest bump %.1f" % ship.worst_knock)
		said = ", ".join(words)
		said_lines = clampi(Style.lines_of(caption, said, inner, Style.T_CAPTION), 1, 3)
		dot_step = minf(dot_step, meter_wide / float(clampi(count, 1, DOTS_ACROSS)))
		@warning_ignore("integer_division")
		dot_rows = maxi((count + DOTS_ACROSS - 1) / DOTS_ACROSS, 1)
	var dot_row_high: float = dot_step * 1.15
	var line_high: float = caption.get_height(Style.T_CAPTION)
	var high: float = Style.SHEET_PAD * 2.0 + ROW * 3.9
	if built != null:
		high += ROW * 2.0 + dot_row_high * float(dot_rows - 1) + line_high * float(said_lines - 1)
	var box: Rect2 = Rect2(size.x - MARGIN - PANEL_WIDE, MARGIN, PANEL_WIDE, high)
	_sheet(box)
	var at: Vector2 = box.position + Vector2(Style.SHEET_PAD, Style.SHEET_PAD)
	var speed: float = boat.linear_velocity.length()
	# The one big figure: the speed.
	var figure: Font = Style.display(44.0)
	_label("Speed", at, ROW * 1.9)
	var number: String = "%.1f" % speed
	Style.draw_words(
		self, figure, at + Vector2(label_wide, ROW * 0.95 + Style.T_FIGURE * 0.34), number, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		Style.T_FIGURE, Style.ink(),
	)
	var number_wide: float = maxf(
		figure.get_string_size("0.0", HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_FIGURE).x,
		figure.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_FIGURE).x,
	)
	Style.draw_words(
		self, caption, at + Vector2(label_wide + number_wide + Style.CHIP_GAP, ROW * 0.95 + Style.T_FIGURE * 0.34),
		"metres a second", HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION, Style.muted(),
	)
	at.y += ROW * 1.9
	_label("Fastest", at, ROW)
	Style.draw_meter(
		self, Rect2(at + Vector2(label_wide, (ROW - METER_HIGH) * 0.5), Vector2(meter_wide - 60.0 * Style.U, METER_HIGH)),
		_top_speed / FAST, Style.lit(1),
	)
	Style.draw_words(
		self, Style.sans(700.0), at + Vector2(inner - 48.0 * Style.U, ROW * 0.5 + Style.T_CAPTION * 0.36),
		"%.1f" % _top_speed, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION, Style.ink(),
	)
	at.y += ROW
	_label("Soaked", at, ROW)
	Style.draw_meter(
		self, Rect2(at + Vector2(label_wide, (ROW - METER_HIGH) * 0.5), Vector2(meter_wide, METER_HIGH)), _soaked(), Style.lit(3)
	)
	if built == null:
		return
	at.y += ROW
	var ship_now: ShipLog = built.ship
	_label("Boat", at, ROW)
	# A dot for every part. Twenty to a row, then a new row, so that the
	# dots of a big boat stay big enough to see.
	var reach: float = dot_step * 0.4
	for part: int in count:
		@warning_ignore("integer_division")
		var middle: Vector2 = at + Vector2(
			label_wide + reach + float(part % DOTS_ACROSS) * dot_step, ROW * 0.5 + float(part / DOTS_ACROSS) * dot_row_high
		)
		if ship_now.gone[part] != 0:
			# Gone: an empty square.
			draw_rect(Rect2(middle - Vector2(reach, reach) * 0.8, Vector2(reach, reach) * 1.6), Style.ink(), false, Style.STROKE * 0.8)
		elif ship_now.flooded[part] != 0:
			# Full of water: a diamond.
			draw_colored_polygon(PackedVector2Array([
				middle + Vector2(0.0, -reach), middle + Vector2(reach, 0.0), middle + Vector2(0.0, reach), middle + Vector2(-reach, 0.0),
			]), Style.lit(3))
		elif ship_now.loose[part] != 0:
			# Knocked loose: half filled.
			draw_circle(middle, reach, Style.ink())
			draw_circle(middle, reach - Style.STROKE * 0.8, Style.paper())
			draw_rect(Rect2(middle - Vector2(reach * 0.62, 0.0), Vector2(reach * 1.24, reach * 0.62)), Style.lit(1))
		else:
			draw_circle(middle, reach, Style.up())
	Style.note(
		self, Rect2(
			at + Vector2(label_wide, ROW * 0.5 - reach),
			Vector2(float(mini(count, DOTS_ACROSS) - 1) * dot_step + reach * 2.0, float(dot_rows - 1) * dot_row_high + reach * 2.0),
		), "dots",
	)
	at.y += ROW + dot_row_high * float(dot_rows - 1)
	Style.draw_lines(
		self, caption, at + Vector2(0.0, ROW * 0.45 + Style.T_CAPTION * 0.36), said, HORIZONTAL_ALIGNMENT_LEFT, inner,
		Style.T_CAPTION, 3, Style.muted(),
	)
	# The clock, top right of the panel.
	var seconds: int = int(ship_now.time)
	@warning_ignore("integer_division")
	var clock: String = "%d:%02d" % [seconds / 60, seconds % 60]
	var clock_wide: float = Style.sans(700.0).get_string_size(clock, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x
	Style.draw_words(
		self, Style.sans(700.0), Vector2(box.end.x - Style.SHEET_PAD - clock_wide, box.position.y + Style.SHEET_PAD + Style.T_CAPTION),
		clock, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION, Style.ink(),
	)


## How soaked the boat is, from 0 to 1.
func _soaked() -> float:
	var built: BuiltBoat = boat as BuiltBoat
	if built == null:
		return boat.sogginess
	var ship: ShipLog = built.ship
	var wet: float = 0.0
	for part: int in ship.gone.size():
		if ship.gone[part] == 0:
			wet += ship.soak[part]
	return wet / float(maxi(ship.kept(), 1))


## While the pointer is held down: the breath, from where it went down to where it is now.
func _draw_breath_arrow() -> void:
	if not pointer.is_down:
		return
	var from: Vector2 = kid.press_screen()
	var to: Vector2 = pointer.screen_position
	var reach: float = 11.0 * Style.U
	draw_circle(from, reach, Style.ink())
	draw_circle(from, reach - Style.STROKE, Style.paper())
	if from.distance_to(to) < reach * 1.6:
		return
	_arrow(from, to, reach, Style.pale2(3) if kid.is_blowing() else Style.paper(), Style.ink())


## How to blow, then how to set a rock down, until each has been done once.
func _draw_hint() -> void:
	if not message.is_empty() or not cheer.is_empty():
		return
	var words: String = ""
	var shape: Shapes.Kind = Shapes.Kind.BREATH
	var tint: int = 3
	if not has_blown:
		words = "Hold the mouse button and drag. That blows on your boat."
	elif not has_set_rock:
		words = "Click in the water to put a rock there. The water goes round it."
		shape = Shapes.Kind.STONE
		tint = 4
	if words.is_empty():
		return
	_bubble(words, size.y - MARGIN, shape, tint)


## What has just happened, along the bottom, and anything to cheer about above it.
func _draw_message() -> void:
	var bottom: float = size.y - MARGIN
	if not message.is_empty():
		bottom = _draw_status(bottom) - Style.GRID_GAP
	if not cheer.is_empty():
		_bubble(cheer, bottom, Shapes.Kind.BOXES, 1)


func _draw_status(bottom: float) -> float:
	var font: Font = Style.sans(600.0)
	var room: float = size.x - MARGIN * 2.0 - Style.SHEET_PAD * 3.2
	var lines: PackedStringArray = PackedStringArray()
	for line: String in message.split("\n"):
		lines.append_array(_wrapped(line, font, Style.T_LEDE, room))
	var wide: float = 0.0
	for line: String in lines:
		wide = maxf(wide, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_LEDE).x)
	var high: float = float(lines.size()) * Style.T_LEDE * 1.5 + Style.SHEET_PAD * 2.0
	var box: Rect2 = Rect2((size.x - wide) * 0.5 - Style.SHEET_PAD * 1.6, bottom - high, wide + Style.SHEET_PAD * 3.2, high)
	Style.draw_box(self, Rect2(box.position + Style.SHADOW_MENU, box.size), Style.ink(), Style.RADIUS_SHEET)
	Style.draw_box(self, box, Style.paper(), Style.RADIUS_SHEET, Style.ink(), Style.STROKE)
	covered.append(get_global_transform() * box)
	var pen: Vector2 = box.position + Vector2(Style.SHEET_PAD * 1.6, Style.SHEET_PAD + Style.T_LEDE * 1.05)
	for line: String in lines:
		var line_wide: float = font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_LEDE).x
		Style.draw_words(self, font, pen + Vector2((wide - line_wide) * 0.5, 0.0), line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_LEDE, Style.ink())
		pen.y += Style.T_LEDE * 1.5
	return box.position.y


## A pastel pill with a shape and a sentence, floating over the gutter. A
## sentence too long for the screen goes onto a second line.
func _bubble(words: String, bottom: float, shape: Shapes.Kind, tint: int) -> void:
	var font: Font = Style.sans(600.0)
	var high: float = 58.0 * Style.U
	var across: float = high * 0.7
	var lines: PackedStringArray = _wrapped(words, font, Style.T_LEDE, size.x - MARGIN * 2.0 - across - high * 1.1)
	var wide: float = 0.0
	for line: String in lines:
		wide = maxf(wide, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_LEDE).x)
	var step: float = Style.T_LEDE * 1.3
	var tall: float = high + step * float(lines.size() - 1)
	var box: Rect2 = Rect2((size.x - wide - across) * 0.5 - high * 0.5, bottom - tall, wide + across + high * 1.1, tall)
	# It keeps out from under the panels along the top, however tall a big boat has made them.
	for sheet: Rect2 in _top_sheets:
		if sheet.grow(Style.GRID_GAP * 0.5).intersects(box):
			box.position.y = maxf(box.position.y, sheet.end.y + Style.GRID_GAP * 0.5)
	Style.draw_box(self, Rect2(box.position + Style.SHADOW_MENU, box.size), Style.ink(), high * 0.5)
	Style.draw_box(self, box, Style.pale(tint), high * 0.5)
	covered.append(get_global_transform() * box)
	Shapes.draw(
		self, shape, Rect2(box.position + Vector2(high * 0.3, (tall - across) * 0.5), Vector2(across, across)), Style.lit(tint),
		Style.INK_ON_PASTEL, Style.PAPER_ON_PASTEL,
	)
	for index: int in lines.size():
		Style.draw_words(
			self, font, box.position + Vector2(high * 0.5 + across, high * 0.5 + Style.T_LEDE * 0.35 + step * float(index)), lines[index],
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_LEDE, Style.INK_ON_PASTEL,
		)


## Breaks a sentence into as many lines as it needs to be no wider than [param room].
func _wrapped(words: String, font: Font, font_size: int, room: float) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var line: String = ""
	for word: String in words.split(" "):
		var longer: String = word if line.is_empty() else line + " " + word
		if not line.is_empty() and font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x > room:
			lines.append(line)
			line = word
		else:
			line = longer
	lines.append(line)
	return lines


## Outlined paper: one of the panels along the top.
func _sheet(box: Rect2) -> void:
	Style.draw_box(self, box, Style.paper(), Style.RADIUS_SHEET, Style.ink(), Style.STROKE)
	covered.append(get_global_transform() * box)
	_top_sheets.append(box)


## A small uppercase label, centred up and down in its row.
func _label(words: String, at: Vector2, row: float) -> void:
	Style.draw_label(self, at + Vector2(0.0, row * 0.5 + Style.T_LABEL * 0.36), words, Style.muted())


func _arrow(from: Vector2, to: Vector2, thick: float, fill: Color, edge: Color) -> void:
	var along: Vector2 = (to - from).normalized()
	var side: Vector2 = along.orthogonal()
	var neck: Vector2 = to - along * thick * 2.4
	var shape: PackedVector2Array = PackedVector2Array([
		from + side * thick * 0.5, neck + side * thick * 0.5, neck + side * thick * 1.5, to,
		neck - side * thick * 1.5, neck - side * thick * 0.5, from - side * thick * 0.5,
	])
	draw_colored_polygon(shape, fill)
	if edge.a > 0.0:
		draw_polyline(shape + PackedVector2Array([shape[0]]), edge, Style.STROKE, true)
