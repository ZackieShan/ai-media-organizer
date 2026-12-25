class_name RunReport
extends Control
## The end of a run with a boat the kid built: how far it got, what was
## lost, what was damaged but held, what did well, and what to see to
## before the next run. Beside it is the boat as it was laid out on the
## bench, coloured part by part by what became of it.

const PAPER: Color = Color(0.1, 0.13, 0.18, 0.9)
const LOST_FILL: Color = Color(0.95, 0.2, 0.15, 0.22)
const LOST_EDGE: Color = Color(1.0, 0.3, 0.22)
const LOOSE_EDGE: Color = Color(1.0, 0.78, 0.15)
const SWAMPED: Color = Color(0.3, 0.6, 0.95)
const SOAKED: Color = Color(0.3, 0.22, 0.17)
const EDGE: Color = Color(0.05, 0.06, 0.08)
## A part this soaked or more is worth a mention.
const WORTH_SAYING: float = 0.3

## What each lift back into the water adds to the time, to say so.
var _nudge_cost: float = 5.0
var _ship: ShipLog = null
var _text: Label = null
var _title: Label = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = _label(84)
	_title.position = Vector2(220.0, 200.0)
	_text = _label(46)
	_text.position = Vector2(220.0, 360.0)
	_text.size = Vector2(1900.0, 1500.0)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	visible = false


## Shows what became of a boat.
func show_run(ship: ShipLog, outcome: String, news: String = "", nudge_cost: float = 5.0) -> void:
	_ship = ship
	_nudge_cost = nudge_cost
	_title.text = outcome
	_text.text = _write(ship) if news.is_empty() else "%s\n\n%s" % [news, _write(ship)]
	visible = true
	queue_redraw()


func _draw() -> void:
	if _ship == null:
		return
	draw_rect(Rect2(140.0, 140.0, size.x - 280.0, size.y - 280.0), PAPER)
	var design: BoatDesign = _ship.design
	if design.count() == 0:
		return
	# Fit the boat as it was built into the right-hand side.
	var reach: Rect2 = Rect2(design.spots[0], Vector2.ZERO)
	for part: int in design.count():
		for corner: Vector2 in design.outline(part):
			reach = reach.expand(corner)
	var room: Vector2 = Vector2(1200.0, 1300.0)
	var scale_by: float = minf(room.x / maxf(reach.size.x, 0.02), room.y / maxf(reach.size.y, 0.02))
	scale_by = minf(scale_by, 14000.0)
	var middle: Vector2 = Vector2(size.x - 140.0 - 180.0 - room.x * 0.5, size.y * 0.5 - 40.0)
	var centre: Vector2 = reach.get_center()
	for part: int in design.count():
		var shape: PackedVector2Array = design.outline(part)
		for corner: int in shape.size():
			var from_centre: Vector2 = shape[corner] - centre
			# The bow is at the top.
			shape[corner] = middle + Vector2(from_centre.x, -from_centre.y) * scale_by
		var fill: Color = design.kinds[part].color.lerp(SOAKED, _ship.soak[part] * 0.7)
		var edge: Color = EDGE
		var edge_width: float = 4.0
		if _ship.flooded[part] != 0:
			fill = SWAMPED
		if _ship.loose[part] != 0:
			edge = LOOSE_EDGE
			edge_width = 10.0
		if _ship.gone[part] != 0:
			fill = LOST_FILL
			edge = LOST_EDGE
			edge_width = 8.0
		draw_colored_polygon(shape, fill)
		shape.append(shape[0])
		draw_polyline(shape, edge, edge_width, true)
	var font: Font = get_theme_default_font()
	var keys: Array[Array] = [
		[LOST_EDGE, "lost"], [LOOSE_EDGE, "knocked loose"], [SWAMPED, "swamped"], [SOAKED, "soaked"],
	]
	var at: Vector2 = Vector2(middle.x - room.x * 0.5, size.y - 140.0 - 110.0)
	for key: Array in keys:
		draw_rect(Rect2(at, Vector2(44.0, 44.0)), key[0] as Color)
		draw_string(font, at + Vector2(60.0, 38.0), key[1] as String, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 40)
		at.x += 110.0 + font.get_string_size(key[1] as String, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 40).x


func _write(ship: ShipLog) -> String:
	var design: BoatDesign = ship.design
	var text: String = "%.0f m down the block in %.0f s. Top speed %.1f m/s.\n" % [
		ship.distance, ship.time, ship.top_speed,
	]
	text += "%d of %d parts came home.\n" % [ship.kept(), design.count()]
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
	for event: Dictionary in ship.events:
		var part: int = event["part"]
		var kind: BoatPart = design.kinds[part]
		var where: float = event["distance"]
		if event["what"] == ShipLog.LOST and ship.gone[part] != 0:
			var how: String = "torn off by the water" if event["by_water"] else "knocked off"
			var key: String = "%s|%s" % [kind.display_name, how]
			if not lost.has(key):
				lost[key] = [kind, how, []]
			(lost[key][2] as Array).append(where)
			told[part] = true
		elif event["what"] == ShipLog.SWAMPED and ship.gone[part] == 0:
			if not swamped.has(kind):
				swamped[kind] = []
			swamped[kind].append(where)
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
	if not gone_by_kind.is_empty():
		text += "\nLost\n"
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
		text += "\nDamaged but held\n"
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

	text += "\nWhat went well\n"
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
		text += "\nBefore the next run\n"
		if not replace.is_empty():
			text += "    Replace: %s\n" % ", ".join(replace)
		if not relash.is_empty():
			text += "    Lash again: %s\n" % ", ".join(relash)
		if not empty_out.is_empty():
			text += "    Tip the water out of: %s\n" % ", ".join(empty_out)
	text += "\nSpace: back to the bench"
	return text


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


func _label(font_size: int) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", Color(1.0, 0.98, 0.92))
	add_child(label)
	return label
