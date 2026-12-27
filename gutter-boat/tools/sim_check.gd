extends SceneTree
## Command line check: runs the game on a rendering device, holds the storm at a
## fixed strength, and reports how the boat's run went.
##
##   godot --disable-render-loop --fixed-fps 60 --path . -s tools/sim_check.gd -- 0.7 120
##
## The two numbers are the storm strength (0 to 1) and how many seconds of
## game time to allow. Add "detail" for a line every second, or "hold" to
## keep carrying the boat back upstream so it stays in the water until it
## sinks or strands. Add "poke" to clear the leaf dam as the boat reaches
## it, the way a player would. Pressure and passing cars can also clear it. Add "cycle" to
## let the storm rise and fall by its curve instead of holding it still.

var _main: Node = null
var _storm_strength: float = 0.7
var _time_limit: float = 120.0
var _elapsed: float = 0.0
var _next_report: float = 0.0
var _boat_id: int = 0
var _top_speed: float = 0.0
var _worst_tilt: float = 0.0
var _highest_above_water: float = -1000.0
var _verbose: bool = false
var _hold: bool = false
var _poke: bool = false
var _cycle: bool = false


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		_storm_strength = args[0].to_float()
	if args.size() > 1:
		_time_limit = args[1].to_float()
	_verbose = args.has("detail")
	_hold = args.has("hold")
	_poke = args.has("poke")
	_cycle = args.has("cycle")
	var scene: PackedScene = load("res://game/main.tscn")
	_main = scene.instantiate()
	root.add_child(_main)


func _physics_process(delta: float) -> bool:
	if _boat_id == 0:
		# First tick: the scene is ready, so set the storm and start a clean run.
		if not (_main.get_node("Water") as FlowField).simulated:
			push_error("Boat check requires a rendering device")
			quit(2)
			return true
		var storm: Storm = _main.get_node("Storm")
		if not _cycle:
			storm.auto = false
			storm.kind = Storm.Kind.STEADY
			storm.intensity = _storm_strength
			(_main.get_node("Water") as FlowField).settle()
		_main.call("launch")
		_boat_id = _boat().get_instance_id()
		return false
	_elapsed += delta
	var boat: FloatingBody = _boat()
	var outcome: String = _main.get("_outcome")
	if not outcome.is_empty():
		return _finish("\"%s\" at %.1f m, soggy %d%%" % [outcome, boat.course.x, int(boat.sogginess * 100.0)])
	var dam: LeafDam = _main.get_node_or_null("LeafDam")
	if _poke and dam != null and not dam.is_cleared() and boat.course.x > dam.distance() - 1.5:
		dam.poke(dam.global_position)
		print("  poked the leaf dam clear at %.1f s" % _elapsed)
	if _hold and boat.course.x > 30.0:
		var street: Street = _main.get_node("Street")
		var height: float = boat.global_position.y - street.position_at(boat.course.x).y
		boat.global_position = street.to_world(boat.course.x - 25.0, boat.course.y, height)
		boat.reset_physics_interpolation()
	var flow: FlowField = _main.get_node("Water")
	var water: FlowSample = flow.sample(boat.global_position)
	var speed: float = boat.linear_velocity.length()
	var tilt: float = rad_to_deg(boat.global_basis.y.angle_to(Vector3.UP))
	if _elapsed > 1.0:
		_top_speed = maxf(_top_speed, speed)
		_worst_tilt = maxf(_worst_tilt, tilt)
		_highest_above_water = maxf(
			_highest_above_water, boat.global_position.y - maxf(water.surface_y, water.ground_y)
		)
	if not boat.global_transform.is_finite() or not is_finite(speed) or not water.velocity.is_finite():
		quit(1)
		return _finish("FAILED: invalid boat or water state")
	if _verbose and _elapsed >= _next_report:
		_next_report += 1.0
		print("  t=%5.1f  dist=%5.2f  offset=%5.2f  speed=%4.2f  tilt=%5.1f  wet=%3d%%  swamped=%3d%%  soggy=%3d%%  depth=%4.1fcm" % [
			_elapsed, boat.course.x, boat.course.y, speed, tilt,
			int(boat.wet_fraction * 100.0), int(boat.swamped * 100.0),
			int(boat.sogginess * 100.0), water.depth * 100.0,
		])
	if _elapsed >= _time_limit:
		return _finish("still going at %.1f m when time ran out" % boat.course.x)
	return false


func _boat() -> FloatingBody:
	return _main.get("_boat") as FloatingBody


func _finish(outcome: String) -> bool:
	var label: String = "cycle" if _cycle else "%.2f" % _storm_strength
	print("storm %s: %s after %.1f s. top speed %.2f m/s, worst tilt %.0f deg, highest %.1f cm above the water" % [
		label, outcome, _elapsed, _top_speed, _worst_tilt, _highest_above_water * 100.0,
	])
	return true
