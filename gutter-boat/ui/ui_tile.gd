class_name UiTile
extends BaseButton
## One of the big things to press on a page, in the style guide's two kinds
## of surface.
##
## A tile is a pastel block: a fill and no border, a heading, a line under
## it and one chunky shape. Under the pointer it lifts and tilts a little,
## its shape turns and its arrow widens into a word.
##
## A card is outlined paper: a heading, a line, a row of tags and a status
## with its word. Under the pointer it moves up and left and drops a hard
## shadow in its tint.

## Outlined paper instead of a pastel block.
var card: bool = false
var tint: int = 1
var heading: String = ""
var line: String = ""
var shape: Shapes.Kind = Shapes.Kind.BOAT
## The word the arrow widens into.
var action: String = "Open"
## Small tags along the bottom of a card.
var tags: PackedStringArray = PackedStringArray()
## A status: its word, and whether it is the good kind (a round dot) or
## waiting on something (a diamond).
var status: String = ""
var status_ok: bool = true
## Tilts left if odd, right if even.
var index: int = 0
## How long after the page opens it rises into place.
var arrives_after: float = 0.0

var _lift: float = 0.0
var _press: float = 0.0
var _arrived: float = 0.0
var _moving: Tween = null
var _float: float = 0.0


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _ready() -> void:
	add_to_group(Style.STYLED)
	mouse_entered.connect(_spring.bind(1.0, -1.0))
	mouse_exited.connect(_spring.bind(0.0, 0.0))
	button_down.connect(_spring.bind(-1.0, 1.0))
	button_up.connect(_spring.bind(-1.0, 0.0))
	visibility_changed.connect(_arrive)
	_arrive()


func restyle() -> void:
	queue_redraw()


func _process(delta: float) -> void:
	# The shape floats slowly, six seconds a cycle.
	_float = fmod(_float + delta / 6.0, 1.0)
	if not card:
		queue_redraw()


## Rises into place a little after the page opens.
func _arrive() -> void:
	if not is_visible_in_tree():
		return
	_arrived = 0.0
	var rise: Tween = create_tween()
	rise.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	rise.tween_interval(arrives_after)
	rise.tween_method(_set_arrived, 0.0, 1.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	queue_redraw()


func _spring(lift: float, press: float) -> void:
	if _moving != null:
		_moving.kill()
	_moving = create_tween().set_parallel(true)
	_moving.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if lift >= 0.0:
		_moving.tween_method(_set_lift, _lift, lift, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if press >= 0.0:
		_moving.tween_method(_set_press, _press, press, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _set_lift(value: float) -> void:
	_lift = value
	queue_redraw()


func _set_press(value: float) -> void:
	_press = value
	queue_redraw()


func _set_arrived(value: float) -> void:
	_arrived = value
	queue_redraw()


func _draw() -> void:
	if _arrived <= 0.0:
		return
	var lift: float = 0.0 if disabled else _lift
	var shift: Vector2 = Vector2(0.0, 14.0 * Style.U * (1.0 - _arrived))
	var turn: float = 0.0
	var squeeze: float = (1.0 - 0.02 * _press) * lerpf(0.97, 1.0, _arrived)
	if card:
		shift += Vector2(-3.0, -4.0) * Style.U * lift
	else:
		shift += Vector2(0.0, -8.0 * Style.U * lift)
		turn = deg_to_rad(-1.2 if index % 2 == 0 else 1.2) * lift
	modulate.a = clampf(_arrived * 1.6, 0.0, 1.0)
	var face: Rect2 = Rect2(-size * 0.5, size)
	if card and lift > 0.02:
		# The hard shadow, in the card's tint.
		draw_set_transform(size * 0.5 + shift + Style.SHADOW_MENU * clampf(lift, 0.0, 1.0), 0.0, Vector2.ONE)
		Style.draw_box(self, face, Style.lit(tint), Style.RADIUS_SHEET)
	draw_set_transform(size * 0.5 + shift, turn, Vector2(squeeze, squeeze))
	if card:
		_draw_card(face, lift)
	else:
		_draw_tile(face, lift)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tile(face: Rect2, lift: float) -> void:
	# A tile that cannot be pressed yet is paler, and says so in its pill.
	Style.draw_box(self, face, Style.pale(tint).lerp(Style.cream(), 0.55) if disabled else Style.pale(tint), Style.RADIUS_BLOCK)
	var pad: float = Style.BLOCK_PAD
	var title: Font = Style.display(36.0)
	var at: Vector2 = face.position + Vector2(pad, pad + title.get_ascent(Style.T_TILE))
	draw_string(
		title, at, heading, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_TILE, Style.MUTED_ON_PASTEL if disabled else Style.INK_ON_PASTEL
	)
	var body: Font = Style.sans()
	var room: float = face.size.x * 0.62 - pad
	draw_multiline_string(
		body, at + Vector2(0.0, Style.T_BODY * 1.55), line, HORIZONTAL_ALIGNMENT_LEFT, room, Style.T_BODY, 3,
		Style.soft(tint),
	)
	# The shape, on the right. It floats, and turns when the tile lifts.
	# It keeps below the heading, which may run the whole width of the tile.
	var across: float = minf(face.size.y - pad * 1.6 - float(Style.T_TILE) * 1.1, face.size.x * 0.34)
	var bob: float = sin(_float * TAU) * 5.0 * Style.U
	var where: Rect2 = Rect2(
		face.end - Vector2(pad * 0.9 + across, pad * 0.6 + across) + Vector2(0.0, bob), Vector2(across, across)
	)
	var base_turn: float = deg_to_rad(-1.2 if index % 2 == 0 else 1.2) * lift
	var squeeze: float = (1.0 - 0.02 * _press) * lerpf(0.97, 1.0, _arrived)
	var shift: Vector2 = Vector2(0.0, 14.0 * Style.U * (1.0 - _arrived) - 8.0 * Style.U * lift)
	var middle: Vector2 = size * 0.5 + shift + (where.get_center() * squeeze).rotated(base_turn)
	Shapes.draw(
		self, shape, Rect2(middle - where.size * squeeze * 0.5, where.size * squeeze),
		Style.pale2(tint) if disabled else Style.lit(tint), Style.MUTED_ON_PASTEL if disabled else Style.INK_ON_PASTEL,
		Style.PAPER_ON_PASTEL, base_turn + deg_to_rad(8.0) * lift + deg_to_rad(3.0) * sin(_float * TAU),
	)
	draw_set_transform(size * 0.5 + shift, base_turn, Vector2(squeeze, squeeze))
	# The arrow, which widens into its word.
	var high: float = Style.BUTTON_HEIGHT
	var word: Font = Style.sans(600.0)
	var wide_word: float = word.get_string_size(action, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CONTROL).x
	var open: float = 1.0 if disabled else clampf(lift, 0.0, 1.0)
	var pill: Rect2 = Rect2(
		Vector2(face.position.x + pad, face.end.y - pad - high), Vector2(high + (wide_word + high * 0.5) * open, high)
	)
	Style.draw_box(self, pill, Style.MUTED_ON_PASTEL if disabled else Style.INK_ON_PASTEL, high * 0.5)
	var tip: Vector2 = Vector2(pill.end.x - high * 0.5, pill.get_center().y)
	if disabled:
		# Waiting on something: a diamond, and the word.
		var reach: float = high * 0.17
		draw_colored_polygon(
			PackedVector2Array([tip + Vector2(0.0, -reach), tip + Vector2(reach, 0.0), tip + Vector2(0.0, reach), tip + Vector2(-reach, 0.0)]),
			Style.PAPER_ON_PASTEL,
		)
	else:
		_arrow(tip, high * 0.22, Style.PAPER_ON_PASTEL)
	if open > 0.5:
		var ink: Color = Color(Style.PAPER_ON_PASTEL, (open - 0.5) * 2.0)
		draw_string(
			word, Vector2(pill.position.x + high * 0.45, pill.get_center().y + Style.T_CONTROL * 0.34), action,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CONTROL, ink,
		)


func _draw_card(face: Rect2, _lift_now: float) -> void:
	Style.draw_box(self, face, Style.paper(), Style.RADIUS_SHEET, Style.ink(), Style.STROKE)
	var pad: float = Style.SHEET_PAD * 1.3
	var title: Font = Style.display(25.0)
	var at: Vector2 = face.position + Vector2(pad, pad + title.get_ascent(Style.T_CARD))
	# A long name is set a little smaller so that it fits.
	var named: float = title.get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CARD).x
	var title_size: int = int(float(Style.T_CARD) * minf((face.size.x - pad * 2.0) / maxf(named, 1.0), 1.0))
	draw_string(title, at, heading, HORIZONTAL_ALIGNMENT_LEFT, -1.0, title_size, Style.ink())
	# Tags along the bottom, in the card's pastel, on as many rows as they need.
	var caption: Font = Style.sans(600.0)
	var tag_high: float = Style.T_CAPTION * 1.7
	var room: float = face.size.x - pad * 2.0
	var rows: Array[PackedStringArray] = []
	var used: float = 0.0
	for tag: String in tags:
		var wide: float = caption.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x + Style.T_CAPTION * 1.1
		if rows.is_empty() or used + wide > room:
			rows.append(PackedStringArray())
			used = 0.0
		rows[rows.size() - 1].append(tag)
		used += wide + Style.CHIP_GAP
	var row_step: float = tag_high + Style.CHIP_GAP * 0.7
	var tags_top: float = face.end.y - pad - tag_high - row_step * float(maxi(rows.size() - 1, 0))
	for row: int in rows.size():
		var pen: Vector2 = Vector2(face.position.x + pad, tags_top + row_step * float(row))
		for tag: String in rows[row]:
			var wide: float = caption.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x
			var box: Rect2 = Rect2(pen, Vector2(wide + Style.T_CAPTION * 1.1, tag_high))
			Style.draw_box(self, box, Style.pale(tint), Style.RADIUS_TAG)
			draw_string(
				caption, box.position + Vector2(Style.T_CAPTION * 0.55, Style.T_CAPTION * 1.2), tag, HORIZONTAL_ALIGNMENT_LEFT,
				-1.0, Style.T_CAPTION, Style.INK_ON_PASTEL,
			)
			pen.x += box.size.x + Style.CHIP_GAP
	# The status: a mark and its word, above the tags.
	var mark: Vector2 = Vector2(face.position.x + pad + Style.T_CAPTION * 0.4, tags_top - Style.T_CAPTION * 1.1)
	if not status.is_empty():
		if status_ok:
			draw_circle(mark, Style.T_CAPTION * 0.32, Style.up())
		else:
			var reach: float = Style.T_CAPTION * 0.38
			draw_colored_polygon(PackedVector2Array([
				mark + Vector2(0.0, -reach), mark + Vector2(reach, 0.0), mark + Vector2(0.0, reach), mark + Vector2(-reach, 0.0),
			]), Style.lit(2))
		draw_string(
			caption, mark + Vector2(Style.T_CAPTION * 0.8, Style.T_CAPTION * 0.36), status, HORIZONTAL_ALIGNMENT_LEFT,
			-1.0, Style.T_CAPTION, Style.ink(),
		)
	# The line under the heading takes whatever room is left above that.
	var body: Font = Style.sans()
	var body_size: int = Style.T_CAPTION + 2
	var body_top: float = at.y + Style.T_CAPTION * 1.9
	var lines: int = int((mark.y - Style.T_CAPTION * 0.9 - (body_top - body.get_ascent(body_size))) / body.get_height(body_size))
	if lines > 0:
		draw_multiline_string(
			body, Vector2(at.x, body_top), line, HORIZONTAL_ALIGNMENT_LEFT, room, body_size, lines, Style.muted(),
		)


func _arrow(tip: Vector2, reach: float, color: Color) -> void:
	var thick: float = reach * 0.55
	draw_line(tip + Vector2(-reach * 1.3, 0.0), tip + Vector2(reach * 0.9, 0.0), color, thick, true)
	draw_polyline(
		PackedVector2Array([tip + Vector2(0.0, -reach), tip + Vector2(reach, 0.0), tip + Vector2(0.0, reach)]), color,
		thick, true,
	)
