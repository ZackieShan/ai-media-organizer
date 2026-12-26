class_name PausePanel
extends CanvasLayer
## Esc stops the game and puts up a panel: keep playing, go back to the
## club's front page, or stop. The game fills the screen and keeps the
## pointer inside it, so this is the way out. Stopping needs the button
## held down, so a stray click cannot end the game.

## The kid wants the front page.
signal club_requested

var _veil: ColorRect = null
var _panel: PanelContainer = null
var _title: Label = null


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_veil = ColorRect.new()
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)
	var middle: CenterContainer = CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.add_child(middle)
	_panel = PanelContainer.new()
	middle.add_child(_panel)
	var stack: VBoxContainer = VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", int(Style.GRID_GAP))
	_panel.add_child(stack)
	_title = Style.heading("Having a rest", Style.T_PAGE)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_title)
	var keep: UiButton = UiButton.new("Keep playing", true)
	keep.tall = Style.CONTROL_HEIGHT * 1.3
	keep.font_size = Style.T_LEDE
	keep.tint = 3
	keep.pressed.connect(close)
	stack.add_child(keep)
	var club: UiButton = UiButton.new("Back to the club")
	club.tall = Style.CONTROL_HEIGHT * 1.3
	club.font_size = Style.T_LEDE
	club.pressed.connect(func() -> void:
		close()
		club_requested.emit()
	)
	stack.add_child(club)
	var stop: UiButton = UiButton.new("Hold to stop")
	stop.hold = true
	stop.tall = Style.CONTROL_HEIGHT * 1.3
	stop.font_size = Style.T_LEDE
	stop.held.connect(func() -> void: get_tree().quit())
	stack.add_child(stop)
	add_to_group(Style.STYLED)
	restyle()
	_veil.visible = false


func restyle() -> void:
	_veil.color = Color(Style.cream(), 0.82)
	var sheet: StyleBoxFlat = Style.sheet()
	sheet.set_content_margin_all(Style.SHEET_PAD * 2.2)
	sheet.shadow_color = Style.ink()
	sheet.shadow_size = 1
	sheet.shadow_offset = Style.SHADOW_MENU
	_panel.add_theme_stylebox_override(&"panel", sheet)
	_title.add_theme_color_override(&"font_color", Style.ink())


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	if _veil.visible:
		close()
	else:
		open()
	get_viewport().set_input_as_handled()


func open() -> void:
	_veil.visible = true
	get_tree().paused = true


func close() -> void:
	_veil.visible = false
	get_tree().paused = false
