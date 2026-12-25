class_name PausePanel
extends CanvasLayer
## Esc stops the game and puts up two big buttons: keep playing, or stop.
## The game fills the screen and keeps the pointer inside it, so this is
## the way out.

const DIM: Color = Color(0.04, 0.06, 0.1, 0.72)

var _sheet: Control = null


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sheet = ColorRect.new()
	(_sheet as ColorRect).color = DIM
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_sheet)
	var middle: CenterContainer = CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet.add_child(middle)
	var stack: VBoxContainer = VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 70)
	middle.add_child(stack)
	var title: Label = Label.new()
	title.text = "Having a rest"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 150)
	stack.add_child(title)
	stack.add_child(_button("Keep playing", close))
	stack.add_child(_button("Stop playing", func() -> void: get_tree().quit()))
	_sheet.visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	if _sheet.visible:
		close()
	else:
		open()
	get_viewport().set_input_as_handled()


func open() -> void:
	_sheet.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	_sheet.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED


func _button(text: String, pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(1100.0, 260.0)
	button.add_theme_font_size_override(&"font_size", 110)
	button.pressed.connect(pressed)
	return button
