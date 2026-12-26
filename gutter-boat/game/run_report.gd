class_name RunReport
extends Control
## The end of a run with a boat the kid built, in the style guide's look: a
## page head that says how it ended, a row of big figures (how far, how
## long, how fast, how much of the boat came home, the hardest bump), a
## panel that says what was lost, what was damaged but held, what went
## well and what to see to, and the boat as it was laid out on the bench,
## marked part by part with what became of it.

## The kid wants to go back to the bench.
signal bench_requested

## How a part came off, for each reason a lashing can let go by itself.
const HOW_IT_WENT: Dictionary[StringName, String] = {
	ShipLog.PEELED: "came unstuck when the tape got wet",
	ShipLog.SLIPPED: "slipped out of knots that had worked loose",
	ShipLog.TORE: "tore away when the paper was soaked",
	ShipLog.SHRANK: "slipped out as it got smaller",
	ShipLog.SNAPPED: "snapped off at the glue",
}
## What each of those teaches.
const WHAT_IT_TEACHES: Dictionary[StringName, String] = {
	ShipLog.PEELED: "Sticky tape holds well while it is dry. Water gets under it and it lets go.",
	ShipLog.SLIPPED: "Rough water and hard knocks work knots loose. A second lashing shares the work.",
	ShipLog.TORE: "A lashing is only as strong as what it holds. Wet paper tears, whatever holds it.",
	ShipLog.SHRANK: "Ice and sugar get smaller in the water, and slip out of whatever held them.",
	ShipLog.SNAPPED: "Super glue sets hard. Water cannot pull it off, but a hard knock snaps it.",
}
## A part this soaked or more is worth a mention.
const WORTH_SAYING: float = 0.3
## What there is to learn from what the wind did to a boat.
const FLIP_LESSON: String = "A parasol leaning away from the wind lets it in underneath. Inside out, it keeps no rain off."
const TEAR_LESSON: String = "Wet paper is weak. A gust that dry paper shrugs off tears it."
const WIND_LESSON: String = "The wind is stronger higher up. The tallest sail takes the most of it."
const TIP_LESSON: String = "Something tall on a small foot falls over once its lashing is loose."
const PAGE_MAX: float = 1200.0 * Style.U
const HEAD_HIGH: float = 128.0 * Style.U
const STAT_HIGH: float = 98.0 * Style.U

## What each lift back into the water adds to the time, to say so.
var _nudge_cost: float = 5.0
var _ship: ShipLog = null
var _outcome: String = ""
var _news: String = ""
## Street cred the run earned.
var _cred: int = 0
var _text: RichTextLabel = null
var _back: UiButton = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group(Style.STYLED)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_text)
	_back = UiButton.new("Back to the bench", true)
	_back.tall = Style.CONTROL_HEIGHT * 1.3
	_back.font_size = Style.T_LEDE
	_back.tint = 3
	_back.pressed.connect(func() -> void: bench_requested.emit())
	add_child(_back)
	resized.connect(_lay_out)
	visible = false
	restyle()


func restyle() -> void:
	_text.add_theme_font_override(&"normal_font", Style.sans())
	_text.add_theme_font_override(&"bold_font", Style.sans(700.0))
	_text.add_theme_color_override(&"default_color", Style.ink())
	var bar: VScrollBar = _text.get_v_scroll_bar()
	bar.custom_minimum_size.x = 5.0 * Style.U
	bar.add_theme_stylebox_override(&"scroll", Style.box(Style.line(), Style.RADIUS_TAG))
	for state: StringName in [&"grabber", &"grabber_highlight", &"grabber_pressed"]:
		bar.add_theme_stylebox_override(state, Style.box(Style.ink(), Style.RADIUS_TAG))
	if _ship != null:
		_text.text = _marked(_write(_ship))
	_fit_text()
	queue_redraw()


## Shows what became of a boat.
func show_run(
	ship: ShipLog, outcome: String, news: String = "", nudge_cost: float = 5.0, cred: int = 0, back_to: String = "Back to the bench",
) -> void:
	_ship = ship
	_back.text = back_to
	_cred = cred
	_nudge_cost = nudge_cost
	_outcome = outcome
	_news = news
	_text.text = _marked(_write(ship))
	visible = true
	_lay_out()
	queue_redraw()


## Section headings become small uppercase labels.
func _marked(text: String) -> String:
	var lines: PackedStringArray = text.split("\n")
	for index: int in lines.size():
		var line: String = lines[index]
		if line.begins_with("[") and line.ends_with("]"):
			lines[index] = "[b][color=#%s]%s[/color][/b]" % [
				Style.muted().to_html(false), "  ".join(line.substr(1, line.length() - 2).to_upper().split(" ")),
			]
	return "\n".join(lines)


func _page() -> Rect2:
	var wide: float = minf(PAGE_MAX, size.x - Style.GUTTER * 2.0)
	return Rect2((size.x - wide) * 0.5, Style.GUTTER, wide, size.y - Style.GUTTER * 2.0)


func _panels() -> Array[Rect2]:
	var page: Rect2 = _page()
	var top: float = page.position.y + HEAD_HIGH + STAT_HIGH + Style.GRID_GAP * 2.0
	var high: float = page.end.y - top - Style.CONTROL_HEIGHT * 1.3 - Style.GRID_GAP
	var left_wide: float = page.size.x * 0.58
	return [
		Rect2(page.position.x, top, left_wide, high),
		Rect2(page.position.x + left_wide + Style.GRID_GAP, top, page.size.x - left_wide - Style.GRID_GAP, high),
	]


func _lay_out() -> void:
	if _text == null:
		return
	var panels: Array[Rect2] = _panels()
	var pad: float = Style.SHEET_PAD * 1.4
	_text.position = panels[0].position + Vector2(pad, pad)
	_text.size = panels[0].size - Vector2(pad, pad) * 2.0
	_fit_text()
	_back.size = _back.get_combined_minimum_size()
	_back.position = Vector2(_page().position.x, _page().end.y - _back.size.y)


## Sets the report as big as its panel has room for. One that is too long
## even when set small can be rolled up and down with the mouse wheel, or
## by its bar, so that none of it is cut off.
func _fit_text() -> void:
	if _text == null:
		return
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for smaller: int in [0, 4, 8, 12]:
		_text.add_theme_font_size_override(&"normal_font_size", Style.T_BODY - smaller)
		@warning_ignore("integer_division")
		_text.add_theme_font_size_override(&"bold_font_size", Style.T_LABEL - smaller / 2)
		if _text.get_content_height() <= int(_text.size.y):
			return
	# Too long for the panel at any size: back to a size that reads well, and it rolls.
	_text.add_theme_font_size_override(&"normal_font_size", Style.T_BODY - 4)
	_text.add_theme_font_size_override(&"bold_font_size", Style.T_LABEL - 2)
	_text.scroll_active = true
	_text.mouse_filter = Control.MOUSE_FILTER_STOP


func _draw() -> void:
	if _ship == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(Style.cream(), 0.94))
	var page: Rect2 = _page()
	var design: BoatDesign = _ship.design
	# The page head: how it ended.
	var good: bool = _ship.kept() == design.count()
	var tint: int = 3 if good else 2
	var head: Rect2 = Rect2(page.position, Vector2(page.size.x, HEAD_HIGH))
	Style.draw_box(self, head, Style.pale(tint), Style.RADIUS_BLOCK)
	var title: Font = Style.display(54.0)
	var at: Vector2 = head.position + Vector2(Style.BLOCK_PAD * 1.2, HEAD_HIGH * 0.5 + Style.T_PAGE * 0.12)
	# The news goes on two lines under the heading. A lot of news is set
	# smaller and goes on three, with the heading moved up to make room.
	var news_wide: float = head.size.x - Style.BLOCK_PAD * 2.4 - HEAD_HIGH
	var news_size: int = int(16.0 * Style.U)
	var news_lines: int = 2
	var news_drop: float = 24.0 * Style.U
	if _news.is_empty():
		at.y += Style.T_PAGE * 0.2
	elif Style.lines_of(Style.sans(), _news, news_wide, news_size) > news_lines:
		news_lines = 3
		news_size = int(14.0 * Style.U)
		news_drop = 22.0 * Style.U
		while news_size > int(10.0 * Style.U) and Style.lines_of(Style.sans(), _news, news_wide, news_size) > news_lines:
			news_size -= 2
		at.y -= Style.T_PAGE * 0.24
	else:
		at.y -= Style.T_PAGE * 0.1
	Style.draw_words(self, title, at, _outcome, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_PAGE, Style.INK_ON_PASTEL)
	if not _news.is_empty():
		Style.draw_lines(
			self, Style.sans(), at + Vector2(0.0, news_drop), _news, HORIZONTAL_ALIGNMENT_LEFT, news_wide, news_size, news_lines,
			Style.soft(tint),
		)
	var across: float = HEAD_HIGH - Style.BLOCK_PAD * 0.9
	Shapes.draw(
		self, Shapes.Kind.BOAT, Rect2(head.end - Vector2(Style.BLOCK_PAD * 1.3 + across, HEAD_HIGH - Style.BLOCK_PAD * 0.45), Vector2(across, across)),
		Style.lit(tint), Style.INK_ON_PASTEL, Style.PAPER_ON_PASTEL, deg_to_rad(0.0 if good else 24.0),
	)
	# The big figures.
	var average: float = _ship.distance / maxf(_ship.time, 0.1)
	var seconds: int = int(_ship.time)
	@warning_ignore("integer_division")
	var stats: Array[Array] = [
		["How far", "%d m" % int(_ship.distance)], ["How long", "%d:%02d" % [seconds / 60, seconds % 60]],
		["Fastest", "%.1f" % _ship.top_speed], ["Average", "%.1f" % average],
		["Came home", "%d of %d" % [_ship.kept(), design.count()]], ["Hardest bump", "%.1f" % _ship.worst_knock],
		["Street cred", "+%d" % _cred],
	]
	var stat_wide: float = (page.size.x - Style.GRID_GAP * float(stats.size() - 1)) / float(stats.size())
	var figure: Font = Style.display(44.0)
	for index: int in stats.size():
		var block: Rect2 = Rect2(
			page.position.x + float(index) * (stat_wide + Style.GRID_GAP), head.end.y + Style.GRID_GAP, stat_wide, STAT_HIGH
		)
		var stat_tint: int = Style.tint(index)
		Style.draw_box(self, block, Style.pale(stat_tint), Style.RADIUS_SHEET)
		Style.draw_label(self, block.position + Vector2(Style.SHEET_PAD, Style.SHEET_PAD + Style.T_LABEL * 0.8), stats[index][0] as String, Style.soft(stat_tint))
		# A long figure is set smaller, so that it stays inside its own block.
		var words: String = stats[index][1]
		var room: float = stat_wide - Style.SHEET_PAD * 2.0
		var figure_size: int = Style.T_FIGURE
		var needs: float = figure.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, figure_size).x
		if needs > room:
			figure_size = int(floorf(float(figure_size) * room / needs))
		Style.draw_words(
			self, figure, block.position + Vector2(Style.SHEET_PAD, STAT_HIGH - Style.SHEET_PAD * 0.8), words,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, figure_size, Style.INK_ON_PASTEL,
		)
	var panels: Array[Rect2] = _panels()
	for panel: Rect2 in panels:
		Style.draw_box(self, panel, Style.paper(), Style.RADIUS_SHEET, Style.ink(), Style.STROKE)
	_draw_boat(panels[1])


## The boat as it was built, marked part by part with what became of it.
func _draw_boat(panel: Rect2) -> void:
	var design: BoatDesign = _ship.design
	var pad: float = Style.SHEET_PAD * 1.4
	Style.draw_label(self, panel.position + Vector2(pad, pad + Style.T_LABEL * 0.8), "Your boat", Style.muted())
	if design.count() == 0:
		return
	var reach: Rect2 = Rect2(design.spots[0], Vector2.ZERO)
	for part: int in design.count():
		for corner: Vector2 in design.outline(part):
			reach = reach.expand(corner)
	var key_high: float = Style.T_CAPTION * 2.2
	var room: Vector2 = panel.size - Vector2(pad * 2.0, pad * 2.0 + Style.T_LABEL * 2.0 + key_high * 2.2)
	var scale_by: float = minf(room.x / maxf(reach.size.x, 0.02), room.y / maxf(reach.size.y, 0.02))
	scale_by = minf(scale_by, 14000.0)
	var middle: Vector2 = panel.position + Vector2(panel.size.x * 0.5, pad + Style.T_LABEL * 2.0 + room.y * 0.5)
	var centre: Vector2 = reach.get_center()
	var lost_edge: Color = Style.WAIT_TEXT
	var swamped: Color = Style.lit(3)
	var loose_edge: Color = Style.lit(1)
	for part: int in design.count():
		var shape: PackedVector2Array = design.outline(part)
		for corner: int in shape.size():
			var from_centre: Vector2 = shape[corner] - centre
			# The bow is at the top.
			shape[corner] = middle + Vector2(from_centre.x, -from_centre.y) * scale_by
		var fill: Color = design.kinds[part].color.lerp(Style.INK_ON_PASTEL, _ship.soak[part] * 0.6)
		var edge: Color = Style.INK_ON_PASTEL
		var edge_width: float = Style.STROKE_FINE
		if _ship.flooded[part] != 0:
			fill = swamped
		if _ship.loose[part] != 0:
			edge = loose_edge
			edge_width = Style.STROKE * 2.0
		if _ship.gone[part] != 0:
			fill = Style.WAIT_SOFT
			edge = lost_edge
			edge_width = Style.STROKE * 1.4
		draw_colored_polygon(shape, fill)
		shape.append(shape[0])
		draw_polyline(shape, edge, edge_width, true)
	# What the marks mean, in words.
	var font: Font = Style.sans(600.0)
	var keys: Array[Array] = [
		[Style.WAIT_SOFT, lost_edge, "lost"], [Style.paper(), loose_edge, "knocked loose"], [swamped, swamped, "full of water"],
		[Style.INK_ON_PASTEL.lerp(Color(0.5, 0.36, 0.22), 0.4), Style.INK_ON_PASTEL, "soaked"],
	]
	var at: Vector2 = Vector2(panel.position.x + pad, panel.end.y - pad - key_high * 2.0)
	for index: int in keys.size():
		var key: Array = keys[index]
		if index == 2:
			at = Vector2(panel.position.x + pad, at.y + key_high)
		var swatch: Rect2 = Rect2(at, Vector2(Style.T_CAPTION, Style.T_CAPTION))
		Style.draw_box(self, swatch, key[0] as Color, Style.T_CAPTION * 0.25, key[1] as Color, Style.STROKE)
		Style.draw_words(
			self, font, at + Vector2(Style.T_CAPTION * 1.5, Style.T_CAPTION * 0.86), key[2] as String, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			Style.T_CAPTION, Style.ink(),
		)
		at.x += Style.T_CAPTION * 2.6 + font.get_string_size(key[2] as String, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x


func _write(ship: ShipLog) -> String:
	var design: BoatDesign = ship.design
	var text: String = ""
	if ship.nudges > 0:
		text += "You lifted it back in %s: %.0f s added" % [_times(ship.nudges), float(ship.nudges) * _nudge_cost]
		if ship.fumbled > 0:
			text += ", and your fingers worked %d lashing%s loose" % [ship.fumbled, "" if ship.fumbled == 1 else "s"]
		text += ".\n"

	# What was lost, by kind and by what did it. A part that was torn off
	# may have taken others with it, and those have no story of their own.
	var lost: Dictionary[String, Array] = {}
	var swamped: Dictionary[BoatPart, Array] = {}
	var told: Dictionary[int, bool] = {}
	# What melted, dissolved or fell to bits, and what there is to learn from it.
	var changed: Array[String] = []
	var found_out: Array[String] = []
	for event: Dictionary in ship.events:
		var part: int = event["part"]
		var kind: BoatPart = design.kinds[part]
		var where: float = event["distance"]
		if event["what"] == ShipLog.LOST and ship.gone[part] != 0:
			var how: String = "torn off by the water" if event["by_water"] else "knocked off"
			var why: StringName = event.get("why", &"")
			if HOW_IT_WENT.has(why):
				how = HOW_IT_WENT[why]
				if not found_out.has(WHAT_IT_TEACHES[why]):
					found_out.append(WHAT_IT_TEACHES[why])
			var key: String = "%s|%s" % [kind.display_name, how]
			if not lost.has(key):
				lost[key] = [kind, how, []]
			(lost[key][2] as Array).append(where)
			told[part] = true
		elif event["what"] == ShipLog.SWAMPED and ship.gone[part] == 0:
			if not swamped.has(kind):
				swamped[kind] = []
			swamped[kind].append(where)
		elif event["what"] == ShipLog.MELTED or event["what"] == ShipLog.CLUMPED:
			var went: String = kind.melt_word if event["what"] == ShipLog.MELTED else "fell into a clump"
			changed.append("    The %s %s at %.0f m, after %.0f s\n" % [kind.display_name.to_lower(), went, where, event["time"] as float])
			told[part] = true
			if not kind.lesson.is_empty() and not found_out.has(kind.lesson):
				found_out.append(kind.lesson)
		elif event["what"] == ShipLog.BLOWN_OFF and ship.gone[part] != 0:
			var blown: String = "%s|blown off by the wind" % kind.display_name
			if not lost.has(blown):
				lost[blown] = [kind, "blown off by the wind", []]
			(lost[blown][2] as Array).append(where)
			told[part] = true
			if not found_out.has(WIND_LESSON):
				found_out.append(WIND_LESSON)
		elif event["what"] == ShipLog.FLIPPED or event["what"] == ShipLog.TATTERED or event["what"] == ShipLog.TIPPED:
			var did: String = "blew inside out"
			var lesson: String = FLIP_LESSON
			if event["what"] == ShipLog.TATTERED:
				did = "tore in the wind"
				lesson = TEAR_LESSON if ship.soak[part] > 0.5 else WIND_LESSON
			elif event["what"] == ShipLog.TIPPED:
				did = "fell over in the wind"
				lesson = TIP_LESSON
			changed.append("    The %s %s at %.0f m, after %.0f s\n" % [kind.display_name.to_lower(), did, where, event["time"] as float])
			if not found_out.has(lesson):
				found_out.append(lesson)
		elif event["what"] == ShipLog.SNUFFED:
			changed.append("    The %s went out at %.0f m, after %.0f s\n" % [kind.display_name.to_lower(), where, event["time"] as float])
			if not kind.lesson.is_empty() and not found_out.has(kind.lesson):
				found_out.append(kind.lesson)
	# Who was aboard, and whether they still are.
	var aboard: Array[String] = []
	for part: int in design.count():
		var rider: BoatPart = design.kinds[part]
		if rider.fare <= 0.0:
			continue
		var called: String = rider.display_name.to_lower()
		if ship.gone[part] != 0:
			aboard.append("    The %s went overboard\n" % called)
		elif rider.burns:
			aboard.append("    The %s %s\n" % [called, "stayed alight" if ship.lit[part] != 0 else "stayed aboard, but went out"])
		else:
			aboard.append("    The %s stayed aboard\n" % called)
			if not rider.lesson.is_empty() and not found_out.has(rider.lesson):
				found_out.append(rider.lesson)
	var gone_by_kind: Dictionary[BoatPart, int] = {}
	var went_along: Dictionary[BoatPart, int] = {}
	for part: int in design.count():
		if ship.gone[part] == 0:
			continue
		var kind: BoatPart = design.kinds[part]
		gone_by_kind[kind] = gone_by_kind.get(kind, 0) + 1
		if not told.has(part):
			went_along[kind] = went_along.get(kind, 0) + 1
	var replace: Array[String] = []
	if not lost.is_empty() or not went_along.is_empty():
		text += "\n[Lost]\n"
		for key: String in lost:
			var kind: BoatPart = lost[key][0]
			var places: Array = lost[key][2]
			text += "    %s, %s at %s\n" % [_some(places.size(), kind), lost[key][1], _places(places)]
		for kind: BoatPart in went_along:
			text += "    %s, carried off with them\n" % _some(went_along[kind], kind)
	for kind: BoatPart in gone_by_kind:
		replace.append(_some(gone_by_kind[kind], kind))

	var loose_by_kind: Dictionary[BoatPart, int] = {}
	var soaked_by_kind: Dictionary[BoatPart, Array] = {}
	var sound_by_kind: Dictionary[BoatPart, int] = {}
	var total_by_kind: Dictionary[BoatPart, int] = {}
	for part: int in design.count():
		var kind: BoatPart = design.kinds[part]
		total_by_kind[kind] = total_by_kind.get(kind, 0) + 1
		if ship.gone[part] != 0:
			continue
		if ship.loose[part] != 0:
			loose_by_kind[kind] = loose_by_kind.get(kind, 0) + 1
		elif ship.flooded[part] == 0:
			sound_by_kind[kind] = sound_by_kind.get(kind, 0) + 1
		if ship.soak[part] >= WORTH_SAYING:
			if not soaked_by_kind.has(kind):
				soaked_by_kind[kind] = []
			soaked_by_kind[kind].append(ship.soak[part])
	var relash: Array[String] = []
	var empty_out: Array[String] = []
	if not loose_by_kind.is_empty() or not swamped.is_empty() or not soaked_by_kind.is_empty():
		text += "\n[Damaged but held]\n"
	for kind: BoatPart in swamped:
		var places: Array = swamped[kind]
		text += "    %s filled with water at %s\n" % [_some(places.size(), kind), _places(places)]
		empty_out.append(_some(places.size(), kind))
	for kind: BoatPart in loose_by_kind:
		text += "    %s knocked loose\n" % _some(loose_by_kind[kind], kind)
		relash.append(_some(loose_by_kind[kind], kind))
	for kind: BoatPart in soaked_by_kind:
		var soaks: Array = soaked_by_kind[kind]
		var worst: float = soaks.max()
		text += "    %s soaked, up to %d%% heavier\n" % [_some(soaks.size(), kind), int(worst * kind.soak_gain * 100.0)]

	# A cup glued shut is worth knowing about.
	for part: int in design.count():
		if ship.gone[part] == 0 and design.is_sealed(part, ship.holding):
			var sealed: String = "Glue a cup shut and the air cannot get out or the water in. That is how a float works."
			if not found_out.has(sealed):
				found_out.append(sealed)
	if not changed.is_empty():
		text += "\n[Changed in the water]\n" + "".join(changed)
	if not aboard.is_empty():
		text += "\n[Passengers and candles]\n" + "".join(aboard)
	for part: int in design.count():
		var kind: BoatPart = design.kinds[part]
		if kind.wicks and ship.soak[part] >= 0.5 and not kind.lesson.is_empty() and not found_out.has(kind.lesson):
			found_out.append(kind.lesson)

	text += "\n[What went well]\n"
	var praised: bool = false
	for kind: BoatPart in total_by_kind:
		if sound_by_kind.get(kind, 0) == total_by_kind[kind]:
			var all: String = "The %s" % kind.display_name.to_lower()
			if total_by_kind[kind] == 2:
				all = "Both %ss" % kind.display_name.to_lower()
			elif total_by_kind[kind] > 2:
				all = "All %d %ss" % [total_by_kind[kind], kind.display_name.to_lower()]
			text += "    %s held\n" % all
			praised = true
	if ship.events.is_empty():
		text += "    Nothing broke. Not a lashing out of place\n"
	elif not praised:
		text += "    It got %.0f m\n" % ship.distance
	if ship.worst_knock > 0.0:
		text += "    Hardest knock %.1f m/s\n" % ship.worst_knock

	if not replace.is_empty() or not relash.is_empty() or not empty_out.is_empty():
		text += "\n[Before the next run]\n"
		if not replace.is_empty():
			text += "    Replace: %s\n" % ", ".join(replace)
		if not relash.is_empty():
			text += "    Lash again: %s\n" % ", ".join(relash)
		if not empty_out.is_empty():
			text += "    Tip the water out of: %s\n" % ", ".join(empty_out)
	if not found_out.is_empty():
		text += "\n[What you found out]\n"
		for lesson: String in found_out:
			text += "    %s\n" % lesson
	return text.strip_edges()


## "once", "twice", "3 times".
func _times(count: int) -> String:
	if count == 1:
		return "once"
	return "twice" if count == 2 else "%d times" % count


## "1 twig", "3 twigs".
func _some(count: int, kind: BoatPart) -> String:
	return "%d %s%s" % [count, kind.display_name.to_lower(), "" if count == 1 else "s"]


## "17 m", "12 m and 30 m".
func _places(distances: Array) -> String:
	var seen: Array[String] = []
	for distance: float in distances:
		var place: String = "%.0f m" % distance
		if not seen.has(place):
			seen.append(place)
	return " and ".join(seen)
