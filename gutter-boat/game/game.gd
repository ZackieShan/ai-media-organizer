extends Node3D
## The thin game loop. Ties the street, the water, the storm and the camera
## together and handles the debug keys.

@export var tuning: Tuning

@onready var _street: Street = $Street
@onready var _storm: Storm = $Storm
@onready var _water: FlowField = $Water
@onready var _arrows: FlowDebugArrows = $Water/DebugArrows
@onready var _camera: FollowCamera = $Camera
@onready var _readout: Label = $Hud/Readout


func _process(_delta: float) -> void:
	_readout.text = _readout_text()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_UP:
			_storm.nudge(1.0)
		KEY_DOWN:
			_storm.nudge(-1.0)
		KEY_F1:
			if not key.echo:
				_arrows.visible = not _arrows.visible
		KEY_F11:
			if not key.echo:
				_toggle_fullscreen()


func _toggle_fullscreen() -> void:
	var window: Window = get_window()
	if window.mode == Window.MODE_FULLSCREEN:
		window.mode = Window.MODE_MAXIMIZED
	else:
		window.mode = Window.MODE_FULLSCREEN


func _readout_text() -> String:
	return "Storm %.2f   water %.1f cm deep, %.2f m/s   %d fps\nUp/Down storm   F1 arrows   F11 fullscreen" % [
		_storm.intensity,
		_water.channel_depth() * 100.0,
		_water.channel_speed(),
		int(Engine.get_frames_per_second()),
	]
