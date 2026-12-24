extends Node3D
## The thin game loop. Ties the street, the water, the storm, the boat and the
## camera together, launches boats, and handles the debug keys.

@export var tuning: Tuning
## The scene launched as the boat. For now a wooden test cube.
@export var boat_scene: PackedScene

var _boat: FloatingBody = null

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
	if finished or lost:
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
	_boat = boat_scene.instantiate() as FloatingBody
	_boat.tuning = tuning
	_boat.flow = _water
	_boat.material = tuning.test_block

	var water: FlowSample = _water.sample_course(tuning.launch_distance, tuning.channel_offset)
	var drop_point: Vector3 = _street.to_world(tuning.launch_distance, tuning.channel_offset)
	drop_point.y = maxf(water.surface_y, water.ground_y) + tuning.launch_drop_height + _boat.float_depth
	var downstream: Vector3 = _street.tangent_at(tuning.launch_distance)
	_boat.transform = Transform3D(Basis.looking_at(downstream, Vector3.UP), drop_point)
	add_child(_boat)
	_boat.reset_physics_interpolation()
	_camera.follow(_boat, true)


func _toggle_fullscreen() -> void:
	var window: Window = get_window()
	if window.mode == Window.MODE_FULLSCREEN:
		window.mode = Window.MODE_MAXIMIZED
	else:
		window.mode = Window.MODE_FULLSCREEN


func _readout_text() -> String:
	var lines: String = "Storm %.2f   water %.1f cm deep, %.2f m/s   %d fps" % [
		_storm.intensity,
		_water.channel_depth() * 100.0,
		_water.channel_speed(),
		int(Engine.get_frames_per_second()),
	]
	if _boat != null:
		lines += "\n%s   %.1f of %.0f m   %.2f m/s   %d%% under water" % [
			_boat.material.display_name,
			_boat.course.x,
			_street.length,
			_boat.linear_velocity.length(),
			int(round(_boat.wet_fraction * 100.0)),
		]
	lines += "\nUp/Down storm   R relaunch   F1 arrows   F11 fullscreen"
	return lines
