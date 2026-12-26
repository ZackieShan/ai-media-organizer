class_name NameSheet
extends Control
## A sheet of paper that asks for a name: the player's, or a boat's. It
## covers the page behind it, takes typing straight away, and can offer
## another name for anyone who would rather not type.

## A name was given.
signal named(text: String)
## The sheet was put away without one.
signal dropped

const WIDE: float = 560.0 * Style.U
const HIGH: float = 318.0 * Style.U

var _heading: String = ""
var _lede: String = ""
var _field: LineEdit = null
var _ok: UiButton = null
var _other: UiButton = null
var _drop: UiButton = null
var _suggest: Callable = Callable()
var _fallback: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group(Style.STYLED)
	_field = LineEdit.new()
	_field.max_length = 18
	_field.context_menu_enabled = false
	_field.caret_blink = true
	_field.text_submitted.connect(func(_text: String) -> void: _give())
	add_child(_field)
	_ok = UiButton.new("That is it", true)
	_ok.pressed.connect(_give)
	add_child(_ok)
	_other = UiButton.new("Another name")
	_other.pressed.connect(_offer)
	add_child(_other)
	_drop = UiButton.new("Not now")
	_drop.pressed.connect(func() -> void:
		visible = false
		dropped.emit()
	)
	add_child(_drop)
	resized.connect(_lay_out)
	visible = false
	restyle()


## Puts the sheet up. [param suggest] is a function that makes up a name;
## [param fallback] is used if nothing is typed.
func ask(
	heading: String, lede: String, starting: String, ok_word: String, fallback: String, suggest: Callable = Callable(),
	can_drop: bool = true,
) -> void:
	_heading = heading
	_lede = lede
	_fallback = fallback
	_suggest = suggest
	_field.text = starting
	_field.placeholder_text = fallback
	_ok.text = ok_word
	_other.visible = suggest.is_valid()
	_drop.visible = can_drop
	visible = true
	_lay_out()
	_field.grab_focus()
	_field.caret_column = _field.text.length()
	queue_redraw()


func restyle() -> void:
	var box: StyleBoxFlat = Style.box(Style.paper(), Style.RADIUS_CONTROL, Style.ink(), Style.STROKE)
	box.content_margin_left = 22.0 * Style.U
	box.content_margin_right = 22.0 * Style.U
	_field.add_theme_stylebox_override(&"normal", box)
	_field.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	_field.add_theme_font_override(&"font", Style.sans(600.0))
	_field.add_theme_font_size_override(&"font_size", Style.T_LEDE)
	_field.add_theme_color_override(&"font_color", Style.ink())
	_field.add_theme_color_override(&"font_placeholder_color", Style.line())
	_field.add_theme_color_override(&"caret_color", Style.coral())
	_field.add_theme_color_override(&"selection_color", Style.HIGHLIGHT)
	_field.add_theme_color_override(&"font_selected_color", Style.INK_ON_PASTEL)
	queue_redraw()


func _offer() -> void:
	_field.text = str(_suggest.call())
	_field.caret_column = _field.text.length()
	_field.grab_focus()


func _give() -> void:
	var text: String = _field.text.strip_edges()
	if text.is_empty():
		text = _fallback
	visible = false
	named.emit(text)


func _sheet() -> Rect2:
	return Rect2((size - Vector2(WIDE, HIGH)) * 0.5, Vector2(WIDE, HIGH))


func _lay_out() -> void:
	var sheet: Rect2 = _sheet()
	var pad: float = Style.BLOCK_PAD
	_field.position = sheet.position + Vector2(pad, 142.0 * Style.U)
	_field.size = Vector2(sheet.size.x - pad * 2.0, 64.0 * Style.U)
	var at: Vector2 = Vector2(sheet.position.x + pad, sheet.end.y - pad - Style.CONTROL_HEIGHT)
	for button: UiButton in [_ok, _other, _drop]:
		if not button.visible:
			continue
		button.tall = Style.CONTROL_HEIGHT
		button.size = button.get_combined_minimum_size()
		button.position = at
		at.x += button.size.x + Style.CHIP_GAP


func _draw() -> void:
	var veil: Color = Style.INK_ON_PASTEL
	veil.a = 0.45
	draw_rect(Rect2(Vector2.ZERO, size), veil)
	var sheet: Rect2 = _sheet()
	Style.draw_box(self, Rect2(sheet.position + Style.SHADOW_MENU, sheet.size), Style.lit(1), Style.RADIUS_BLOCK)
	Style.draw_box(self, sheet, Style.paper(), Style.RADIUS_BLOCK, Style.ink(), Style.STROKE)
	var at: Vector2 = sheet.position + Vector2(Style.BLOCK_PAD, Style.BLOCK_PAD + Style.T_PANEL * 0.8)
	Style.draw_words(self, Style.display(36.0), at, _heading, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_PANEL, Style.ink())
	Style.draw_lines(
		self, Style.sans(), at + Vector2(0.0, 30.0 * Style.U), _lede, HORIZONTAL_ALIGNMENT_LEFT, sheet.size.x - Style.BLOCK_PAD * 2.0,
		Style.T_BODY, 2, Style.muted(),
	)
