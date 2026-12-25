extends Node3D
## The thin game loop. Ties the street, the water, the storm, the obstacles,
## the boat and the camera together. It launches boats, decides when a run is
## over, and handles the launch key and the debug keys.

@export var tuning: Tuning
## The scene launched as the boat. Swap in test_cube.tscn to tune the water with a plain block.
@export var boat_scene: PackedScene

var _boat: FloatingBody = null
## How the current run ended, or empty while it is still going.
var _outcome: String = ""
## Boats lost down the storm drain so far. They turn up again in a later chapter.
var _boats_down_drain: int = 0

@onready var _street: Street = $Street
@onready var _storm: Storm = $Storm
@onready var _water: FlowField = $Water
@onready var _arrows: FlowDebugArrows = $Water/DebugArrows
@onready var _leaf_dam: LeafDam = $LeafDam
@onready var _drain: StormDrain = $StormDrain
@onready var _debris: DebrisSpawner = $Debris
@onready var _kid: Kid = $Kid
@onready var _camera: FollowCamera = $Camera
@onready var _readout: Label = $Hud/Readout
@onready var _message: Label = $Hud/Message


func _ready() -> void:
	_drain.swallowed.connect(_on_drain_swallowed)
	launch()


func _physics_process(_delta: float) -> void:
	if _boat == null or not _outcome.is_empty():
		return
	# Safety net: a boat that somehow leaves the street is simply lost.
	if _boat.global_position.y < _street.position_at(_street.length).y - 2.0:
		_end_run("Your boat is lost.")


func _process(_delta: float) -> void:
	_readout.text = _readout_text()
	_message.text = _message_text()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_SPACE:
			if not key.echo:
				launch()
		KEY_UP:
			_storm.nudge(1.0)
		KEY_DOWN:
			_storm.nudge(-1.0)
		KEY_T:
			if not key.echo:
				_storm.toggle_auto()
		KEY_R:
			if not key.echo:
				_kid.gather_rocks()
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
	_leaf_dam.restore()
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
	_boat.add_to_group(&"player_boat")
	_debris.target = _boat
	_camera.follow(_boat, true)


func _end_run(outcome: String) -> void:
	if _outcome.is_empty():
		_outcome = outcome


func _on_boat_sank() -> void:
	_end_run("Your boat sank.")


func _on_boat_stranded() -> void:
	_end_run("Your boat is stranded.")


func _on_drain_swallowed(body: Node3D) -> void:
	if body != _boat or not _outcome.is_empty():
		return
	_boats_down_drain += 1
	_boat.go_down_drain(_drain.throat())
	_end_run("Your boat went down the storm drain.")


func _toggle_fullscreen() -> void:
	var window: Window = get_window()
	if window.mode == Window.MODE_FULLSCREEN:
		window.mode = Window.MODE_MAXIMIZED
	else:
		window.mode = Window.MODE_FULLSCREEN


func _message_text() -> String:
	if _outcome.is_empty():
		return ""
	if _storm.is_over():
		return "%s\nThe rain has stopped. Press Space for a new day." % _outcome
	return "%s\nPress Space to launch a new boat." % _outcome


func _readout_text() -> String:
	var clock: String = "%s of %s" % [_minutes(_storm.elapsed), _minutes(tuning.storm_length)]
	if _storm.is_over():
		clock = "the rain has stopped"
	elif not _storm.auto:
		clock = "held"
	var lines: String = "Storm %.2f, %s   %d fps%s" % [
		_storm.intensity,
		clock,
		int(Engine.get_frames_per_second()),
		"" if _water.simulated else "   WATER NOT SIMULATED: needs the Forward+ or Mobile renderer",
	]
	if _boat != null:
		var under: FlowSample = _water.sample(_boat.global_position)
		lines += "\n%s   %.1f of %.0f m   %.2f m/s on water %.1f cm deep running %.2f m/s   draws %.1f mm   soggy %d%%   junk afloat: %d   boats down the drain: %d" % [
			_boat.material.display_name,
			_boat.course.x,
			_street.length,
			_boat.linear_velocity.length(),
			under.depth * 100.0,
			under.velocity.length(),
			_boat.draft * 1000.0,
			int(round(_boat.sogginess * 100.0)),
			_debris.count(),
			_boats_down_drain,
		]
	lines += "\nBreath %s   rocks in hand: %d" % [
		"#".repeat(int(round(_kid.lungs * 10.0))).rpad(10, "."), _kid.rocks_in_hand
	]
	lines += "\nDrag to blow   click to set a rock down or pick it up   R gather rocks"
	lines += "\nSpace new boat   Up/Down hold storm   T storm clock   F1 arrows   F11 fullscreen"
	return lines


func _minutes(seconds: float) -> String:
	var whole: int = int(seconds)
	@warning_ignore("integer_division")
	return "%d:%02d" % [whole / 60, whole % 60]
