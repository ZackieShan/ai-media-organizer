class_name UiButton
extends BaseButton
## A pill button in the style guide's look: paper with an ink outline. It
## rises a little under the pointer and presses in when clicked, with a
## spring. A primary one is filled with ink. One that can be chosen
## (toggle_mode) lifts, tilts a degree and drops a hard shadow when
## hovered, and fills with its tint's deeper pastel while chosen. A hold
## button fills from the left while held and only does its thing once full.

## The hold button was held until it filled.
signal held

## What it says. A verb or a place, one or two words.
var text: String = "":
	set(value):
		text = value
		update_minimum_size()
		queue_redraw()
## Filled with ink: the one main thing to do here.
var primary: bool = false
## The tint it takes when chosen or, if primary, when hovered. 0 is the home tint.
var tint: int = 0
## Needs holding down for [constant HOLD_TIME] before it does anything.
var hold: bool = false
## What it says while held.
var holding_text: String = "Keep holding"
## How tall it is. The guide's button, unless told otherwise.
var tall: float = Style.BUTTON_HEIGHT
var font_size: int = Style.T_CONTROL
## Draws a picture at the left of the words: called with (canvas, box, colour).
var picture: Callable = Callable()
## True for a button that shares a row with others and should take as little room as it can.
var narrow: bool = false
## A small second line under the words, such as how many are left.
var caption: String = "":
	set(value):
		caption = value
		update_minimum_size()
		queue_redraw()

const HOLD_TIME: float = 0.9

var _rise: float = 0.0
var _press: float = 0.0
var _fill: float = 0.0
var _moving: Tween = null
var _done: bool = false


func _init(words: String = "", is_primary: bool = false) -> void:
	text = words
	primary = is_primary
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _ready() -> void:
	add_to_group(Style.STYLED)
	mouse_entered.connect(_spring.bind(1.0, -1.0))
	mouse_exited.connect(_spring.bind(0.0, 0.0))
	button_down.connect(_spring.bind(-1.0, 1.0))
	button_up.connect(_spring.bind(-1.0, 0.0))
	toggled.connect(func(_on: bool) -> void: queue_redraw())
	set_process(hold)


func restyle() -> void:
	queue_redraw()


func _get_minimum_size() -> Vector2:
	var words: Vector2 = Style.sans(600.0).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var wide: float = words.x
	if hold:
		wide = maxf(wide, Style.sans(600.0).get_string_size(holding_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x)
	if not caption.is_empty():
		wide = maxf(wide, Style.sans(600.0).get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x)
	if picture.is_valid():
		wide += tall * 0.9
	if narrow:
		# One of several sharing a row: only as wide as its words.
		return Vector2(wide + tall * 0.3, tall)
	return Vector2(wide + tall * 0.9, tall)


func _process(delta: float) -> void:
	if not hold:
		return
	var before: float = _fill
	if button_pressed or (is_pressed() and not disabled):
		_fill = minf(_fill + delta / HOLD_TIME, 1.0)
		if _fill >= 1.0 and not _done:
			_done = true
			held.emit()
	else:
		# Let go early and it empties.
		_fill = maxf(_fill - delta / 0.25, 0.0)
		_done = false
	if before != _fill:
		queue_redraw()


## Springs the rise and the press toward where they should be. A negative
## number leaves that one alone.
func _spring(rise: float, press: float) -> void:
	if _moving != null:
		_moving.kill()
	_moving = create_tween().set_parallel(true)
	_moving.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if rise >= 0.0:
		_moving.tween_method(_set_rise, _rise, rise, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if press >= 0.0:
		_moving.tween_method(_set_press, _press, press, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _set_rise(value: float) -> void:
	_rise = value
	queue_redraw()


func _set_press(value: float) -> void:
	_press = value
	queue_redraw()


func _draw() -> void:
	var chosen: bool = toggle_mode and button_pressed
	var rise: float = 0.0 if disabled else _rise
	var face: Rect2 = Rect2(Vector2.ZERO, size)
	var fill: Color = Style.paper()
	var edge: Color = Style.ink()
	var words: Color = Style.ink()
	if primary:
		fill = Style.ink().lerp(Style.lit(tint), clampf(rise, 0.0, 1.0))
		words = Style.paper()
	if chosen:
		fill = Style.pale2(tint)
		edge = Style.INK_ON_PASTEL
		words = Style.INK_ON_PASTEL
	if disabled:
		fill = Style.paper()
		edge = Style.line()
		words = Style.muted()
	# Something you can choose lifts up and to the left over a hard shadow.
	# A plain button just rises.
	var shift: Vector2 = Vector2(0.0, -2.0 * Style.U * rise)
	var turn: float = 0.0
	if toggle_mode and not disabled:
		shift = Vector2(-2.0, -2.0) * Style.U * rise
		turn = deg_to_rad(-1.0) * rise
		if rise > 0.02:
			draw_set_transform(size * 0.5 + Style.SHADOW_LIFT * clampf(rise, 0.0, 1.0) + shift, turn, Vector2.ONE)
			Style.draw_box(self, Rect2(-size * 0.5, size), Style.ink(), size.y * 0.5)
	var squeeze: float = 1.0 - 0.05 * _press
	draw_set_transform(size * 0.5 + shift, turn, Vector2(squeeze, squeeze))
	face.position = -size * 0.5
	Style.draw_box(self, face, fill, size.y * 0.5, edge, Style.STROKE)
	if hold and _fill > 0.0:
		var inside: Rect2 = face.grow(-Style.STROKE)
		var wide: float = maxf(inside.size.x * _fill, inside.size.y)
		Style.draw_box(self, Rect2(inside.position, Vector2(wide, inside.size.y)), Style.hold_fill(), inside.size.y * 0.5)
	var font: Font = Style.sans(600.0)
	var says: String = holding_text if hold and _fill > 0.02 and _fill < 1.0 else text
	var wide_words: float = font.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	if not caption.is_empty():
		# The words and the line under them sit in the middle together.
		wide_words = maxf(wide_words, font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x)
	var left: float = -wide_words * 0.5
	if picture.is_valid():
		var room: float = size.y * 0.62
		left += room * 0.55
		picture.call(self, Rect2(Vector2(left - room * 1.2, -room * 0.5), Vector2(room, room)), words)
	var rise_of_text: float = font.get_ascent(font_size) - font.get_height(font_size) * 0.5
	if caption.is_empty():
		draw_string(font, Vector2(left, rise_of_text), says, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, words)
	else:
		draw_string(font, Vector2(left, rise_of_text - font_size * 0.42), says, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, words)
		var small: Color = words if (chosen or primary) else Style.muted()
		draw_string(
			font, Vector2(left, rise_of_text + Style.T_CAPTION * 0.62), caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			Style.T_CAPTION, small,
		)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
