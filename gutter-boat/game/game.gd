extends Node3D
## The thin game loop. Ties the street, the water, the storm, the boat and the
## camera together, launches boats, and handles the debug keys.

@export var tuning: Tuning
## The scene launched as the boat. Swap in test_cube.tscn to tune the water with a plain block.
@export var boat_scene: PackedScene

var _boat: FloatingBody = null
## How the current run ended, or empty while it is still going.
var _outcome: String = ""

@onready var _street: Street = $Street
@onready var _storm: Storm = $Storm
@onready var _water: FlowField = $Water
@onready var _arrows: FlowDebugArrows = $Water/DebugArrows
@onready var _camera: FollowCamera = $Camera
@onready var _readout: Label = $Hud/Readout


func _ready() -> void:
	launch()


func _physics_process(_delta: float) -> void:
	if _boat == null:
		return
	# Until the storm drain exists, a boat that reaches the end of the block
	# (or falls off the world) is swapped for a fresh one at the top.
	var finished: bool = _boat.course.x >= _street.length - tuning.finish_margin
	var lost: bool = _boat.global_position.y < _street.position_at(_street.length).y - 2.0
	if _outcome.is_empty() and (finished or lost):
		launch()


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
		KEY_T:
			if not key.echo:
				_storm.toggle_auto()
		KEY_R:
			if not key.echo:
				launch()
		KEY_F1:
			if not key.echo:
				_arrows.visible = not _arrows.visible
		KEY_F11:
			if not key.echo:
				_toggle_fullscreen()


## Drops a fresh boat into the top of the gutter and removes the old one.
func launch() -> void:
	if _boat != null:
		_boat.queue_free()
	if _storm.is_over():
		# The rain had stopped, so this boat starts a new day.
		_storm.restart()
	_boat = boat_scene.instantiate() as FloatingBody
	_boat.tuning = tuning
	_boat.flow = _water
	_boat.sank.connect(_on_boat_sank)
	_boat.stranded.connect(_on_boat_stranded)
	_outcome = ""

	var water: FlowSample = _water.sample_course(tuning.launch_distance, tuning.channel_offset)
	var drop_point: Vector3 = _street.to_world(tuning.launch_distance, tuning.channel_offset)
	drop_point.y = maxf(water.surface_y, water.ground_y) + tuning.launch_drop_height + _boat.float_depth
	var downstream: Vector3 = _street.tangent_at(tuning.launch_distance)
	_boat.transform = Transform3D(Basis.looking_at(downstream, Vector3.UP), drop_point)
	add_child(_boat)
	_boat.reset_physics_interpolation()
	_camera.follow(_boat, true)


func _on_boat_sank() -> void:
	_outcome = "Sank"


func _on_boat_stranded() -> void:
	_outcome = "Stranded"


func _toggle_fullscreen() -> void:
	var window: Window = get_window()
	if window.mode == Window.MODE_FULLSCREEN:
		window.mode = Window.MODE_MAXIMIZED
	else:
		window.mode = Window.MODE_FULLSCREEN


func _readout_text() -> String:
	var clock: String = "%s of %s" % [_minutes(_storm.elapsed), _minutes(tuning.storm_length)]
	if _storm.is_over():
		clock = "the rain has stopped"
	elif not _storm.auto:
		clock = "held"
	var lines: String = "Storm %.2f, %s   water %.1f cm deep, %.2f m/s   %d fps" % [
		_storm.intensity,
		clock,
		_water.channel_depth() * 100.0,
		_water.channel_speed(),
		int(Engine.get_frames_per_second()),
	]
	if _boat != null:
		lines += "\n%s   %.1f of %.0f m   %.2f m/s   soggy %d%%" % [
			_boat.material.display_name,
			_boat.course.x,
			_street.length,
			_boat.linear_velocity.length(),
			int(round(_boat.sogginess * 100.0)),
		]
		if not _outcome.is_empty():
			lines += "   %s. Press R for a fresh boat" % _outcome
	lines += "\nR relaunch   Up/Down hold storm   T storm clock   F1 arrows   F11 fullscreen"
	return lines


func _minutes(seconds: float) -> String:
	var whole: int = int(seconds)
	@warning_ignore("integer_division")
	return "%d:%02d" % [whole / 60, whole % 60]
