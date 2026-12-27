extends SceneTree
## Command line check of the water alone: holds the storm at a fixed
## strength, lets the water run, and prints what it is doing down the block.
## The simulation runs on the graphics card, so this needs a display (on a
## machine without one, run it under xvfb-run):
##
##   godot --path . --resolution 320x180 --fixed-fps 120 -s tools/water_check.gd -- 0.5 20
##
## The two numbers are the storm strength (0 to 1) and how many seconds of
## water time to run. Add "poke" to pull the leaf dam apart halfway through,
## or "every" and a number of seconds to print the table that often.

var _main: Node = null
var _flow: FlowField = null
var _storm_strength: float = 0.5
var _time_limit: float = 20.0
var _elapsed: float = 0.0
var _poke: bool = false
var _every: float = 0.0
var _next_table: float = 0.0
var _started: bool = false
var _spent: int = 0
var _ticks: int = 0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		_storm_strength = args[0].to_float()
	if args.size() > 1:
		_time_limit = args[1].to_float()
	_poke = args.has("poke")
	var every: int = args.find("every")
	if every >= 0 and every + 1 < args.size():
		_every = args[every + 1].to_float()
		_next_table = _every
	var scene: PackedScene = load("res://game/main.tscn")
	_main = scene.instantiate()
	root.add_child(_main)


func _physics_process(delta: float) -> bool:
	if not _started:
		_started = true
		var storm: Storm = _main.get_node("Storm")
		storm.auto = false
		storm.kind = Storm.Kind.STEADY
		storm.intensity = _storm_strength
		_flow = _main.get_node("Water")
		if not _flow.simulated:
			push_error("Water check requires a rendering device")
			quit(2)
			return true
		_flow.settle()
		print("water check: storm %.2f for %.0f s, simulated: %s, grid %d x %d" % [
			_storm_strength, _time_limit, _flow.simulated, _flow.columns, _flow.rows,
		])
		_spent = Time.get_ticks_usec()
		return false
	_elapsed += delta
	_ticks += 1
	var dam: LeafDam = _main.get_node_or_null("LeafDam")
	if _poke and dam != null and not dam.is_cleared() and _elapsed >= _time_limit * 0.5:
		dam.poke(dam.global_position)
		print("pulled the leaf dam apart at %.1f s" % _elapsed)
	if _every > 0.0 and _elapsed >= _next_table:
		_next_table += _every
		_table()
	if _elapsed < _time_limit:
		return false
	var each: float = float(Time.get_ticks_usec() - _spent) / 1000.0 / float(_ticks)
	_table()
	print("%.2f ms of real time for each tick, everything included" % each)
	return true


## One line for each metre of gutter.
func _table() -> void:
	var tuning: Tuning = _flow.tuning
	var water: PackedFloat32Array = _flow.get("_water")
	var volume: float = 0.0
	var fastest: float = 0.0
	var broken: bool = false
	for index: int in range(0, water.size(), 4):
		var depth: float = water[index]
		var cell := Vector4(depth, water[index + 1], water[index + 2], water[index + 3])
		if not cell.is_finite() or depth < 0.0 or cell.w < 0.0 or cell.w > 1.0:
			broken = true
			continue
		volume += depth
		if depth > 0.002:
			fastest = maxf(fastest, Vector2(water[index + 1], water[index + 2]).length() / depth)
	if broken:
		push_error("Invalid water cell")
		quit(1)
	volume *= FlowField.CELL_ALONG * FlowField.CELL_ACROSS * 1000.0
	print("at %.1f s: %.1f litres in the gutter, fastest water %.2f m/s%s" % [
		_elapsed, volume, fastest, "  FAILED: invalid water state" if broken else "",
	])
	print("    m   depth mm   speed m/s   across m/s   width m   Froude   on curb mm")
	var distance: float = 0.5
	while distance < _flow.street.length:
		var middle: FlowSample = _flow.sample_course(distance, tuning.channel_offset)
		var width: float = 0.0
		var offset: float = 0.0
		while offset < tuning.water_reach:
			if _flow.sample_course(distance, offset).depth > 0.002:
				width += FlowField.CELL_ACROSS
			offset += FlowField.CELL_ACROSS
		var along: float = middle.velocity.dot(_flow.street.tangent_at(distance))
		var across: float = middle.velocity.dot(_flow.street.road_dir_at(distance))
		var froude: float = middle.velocity.length() / sqrt(9.81 * maxf(middle.depth, 0.001))
		var on_curb: float = _flow.sample_course(distance, -0.1).depth
		print("%5.1f %10.1f %11.2f %12.2f %9.2f %8.2f %12.1f" % [
			distance, middle.depth * 1000.0, along, across, width, froude, on_curb * 1000.0,
		])
		distance += 1.0
