extends SceneTree
## Command line check of the physics a boat feels, with numbers to hold it
## to. It needs a display, because the water runs on the graphics card (on a
## machine without one, run it under xvfb-run):
##
##   godot --path . --resolution 320x180 --fixed-fps 120 -s tools/physics_check.gd
##
## It prints, in turn:
##   1. how hard the bed churns the water, against what the law of the bed says;
##   2. how the wind falls away toward the ground and behind the curb;
##   3. what a raft jammed across the channel does to the water;
##   4. how fast a raft drifts beside the water carrying it;
##   5. how hard the wind pushes a leaf sail turned at different angles to it;
##   6. what a tick of physics costs.

const STORM: float = 0.5
const JAM_AT: float = 3.0

var _main: Node = null
var _flow: FlowField = null
var _street: Street = null
var _tuning: Tuning = null
var _wind: Wind = null
var _boat: BuiltBoat = null
var _clock: float = 0.0
var _stage: int = 0
var _until: float = 10.0
var _before: Vector3 = Vector3.ZERO
var _spent: int = 0
var _last: int = 0
var _ticks: int = 0
var _drift: PackedFloat32Array = PackedFloat32Array()
var _turns: Array[float] = [0.0, 30.0, 60.0, 90.0]
var _loads: PackedFloat32Array = PackedFloat32Array()
var _slope_push: float = 1.0


func _initialize() -> void:
	_main = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _physics_process(delta: float) -> bool:
	if _flow == null:
		_flow = _main.get_node("Water")
		_street = _main.get_node("Street")
		_tuning = _main.get("tuning")
		_wind = _main.get_node("Wind")
		var storm: Storm = _main.get_node("Storm")
		storm.set("auto", false)
		storm.intensity = STORM
		_flow.settle()
		# Nothing may happen that the check did not ask for.
		for quiet: String in ["Car", "Debris", "Hydrant", "FrogUpper", "FrogMiddle", "FrogLower"]:
			if _main.has_node(quiet):
				_main.get_node(quiet).process_mode = Node.PROCESS_MODE_DISABLED
		_wind.set_physics_process(false)
		_wind.field.steady = Vector3.ZERO
		(_main.get_node("Water/Surface") as Node).set_process(false)
		if not _flow.simulated:
			push_error("Physics check requires a rendering device")
			quit(2)
			return true
		return false
	_clock += delta
	# The time from one tick to the next is what the whole of a tick costs.
	var now: int = Time.get_ticks_usec()
	if _last > 0:
		_spent += now - _last
		_ticks += 1
	_last = now
	_step()
	return _stage > 9


func _step() -> void:
	if _clock < _until:
		if _stage == 6:
			_drift.append(_boat.linear_velocity.dot(_street.tangent_at(_boat.course.x)))
			_drift.append(_flow.sample(_boat.global_position).velocity.dot(_street.tangent_at(_boat.course.x)))
		return
	match _stage:
		0:
			_check_churn()
			_check_wind()
			_before = _measure()
			_boat = _launch(_boom(), JAM_AT, 0.24, PI * 0.5)
			_hold_still()
			_until = _clock + 4.0
		1:
			var after: Vector3 = _measure()
			if not after.is_finite() or after.y >= _before.y or after.x <= _before.x:
				push_error("Boom did not slow and deepen the current")
				quit(1)
			print("\n3. A boom of 15 twigs held across the channel at %.1f m (%d bits of hull holding the water back)" % [
				JAM_AT, _flow.paddle_count()])
			print("   depth under it        %.1f mm -> %.1f mm" % [_before.x * 1000.0, after.x * 1000.0])
			print("   speed under it        %.2f -> %.2f m/s" % [_before.y, after.y])
			print("   speed in its wake     %.2f -> %.2f m/s" % [_before.z, after.z])
			_tuning.hold_back = 0.0
			_until = _clock + 3.0
		2:
			var without: Vector3 = _measure()
			print("   with hold_back at 0   depth %.1f mm, under it %.2f, wake %.2f m/s (the water ignores the boom)" % [
				without.x * 1000.0, without.y, without.z])
			_tuning.hold_back = 1.0
			_main.call("_clear_boats")
			_until = _clock + 2.0
		3:
			_boat = _launch(BoatDesign.starter(_tuning), 1.2, 0.22, 0.0)
			_until = _clock + 1.0
		4:
			# Let it find its pace for a second, then time it for two.
			_stage = 5
			_drift.clear()
			_until = _clock + 2.0
		6:
			var boat_speed: float = 0.0
			var water_speed: float = 0.0
			for index: int in range(0, _drift.size(), 2):
				boat_speed += _drift[index]
				water_speed += _drift[index + 1]
			@warning_ignore("integer_division")
			var count: float = float(_drift.size() / 2)
			if _tuning.surface_slope_push > 0.0:
				print("\n4. The starter raft drifting free for 2 s down to %.1f m, where the street falls %.1f cm a metre" % [
					_boat.course.x, _street.slope_at(_boat.course.x) * 100.0])
			print("   surface_slope_push %.0f: raft %.3f m/s, water under its middle %.3f m/s" % [
				_tuning.surface_slope_push, boat_speed / count, water_speed / count])
			if _tuning.surface_slope_push > 0.0:
				# Again, without the push of the water's slope, to see what it adds.
				_slope_push = _tuning.surface_slope_push
				_tuning.surface_slope_push = 0.0
				_stage = 3
				return
			_tuning.surface_slope_push = _slope_push
			# Hold it still for the wind.
			_hold_still()
			_flow.wind = null
			_until = _clock
		7:
			_turn_to_wind()
			return
		8:
			print("\n6. A tick of the whole game took %.1f ms on average over %d ticks, with nothing drawn" % [
				float(_spent) / float(_ticks) / 1000.0, _ticks])
			_until = _clock
	_stage += 1


## 1. The spread of the current about its mean, against the shear speed.
func _check_churn() -> void:
	var tangle: float = _tuning.turbulence
	print("1. Churning of the water at storm %.1f (spread of the current about its mean, down the channel)" % STORM)
	print("   where     depth    speed   shear speed   spread along   spread across   spread / shear")
	for place: Vector2 in [Vector2(2.0, 0.2), Vector2(4.5, 0.2), Vector2(8.0, 0.2), Vector2(9.8, 0.25)]:
		var along: Vector3 = _street.tangent_at(place.x)
		var outward: Vector3 = _street.road_dir_at(place.x)
		var sum_along: float = 0.0
		var sum_across: float = 0.0
		var churn: float = 0.0
		var count: int = 300
		_tuning.turbulence = 0.0
		var calm: FlowSample = _flow.sample_course(place.x, place.y)
		_tuning.turbulence = tangle
		for index: int in count:
			# Many spots close by stand in for one spot over a long time.
			var here: FlowSample = _flow.sample_course(place.x + float(index % 20) * 0.37, place.y + float(index / 20) * 0.004)
			var smooth: Vector3 = calm.velocity
			_tuning.turbulence = 0.0
			smooth = _flow.sample_course(here.distance, here.offset).velocity
			_tuning.turbulence = tangle
			var off: Vector3 = here.velocity - smooth
			sum_along += pow(off.dot(along), 2.0)
			sum_across += pow(off.dot(outward), 2.0)
			churn += here.churn * here.churn
		# Compare RMS with RMS even when part of a reach is almost dry.
		churn = sqrt(churn / count)
		print("   %4.1f m   %4.1f mm   %.2f     %.3f m/s     %.3f m/s      %.3f m/s       %.2f" % [
			place.x, calm.depth * 1000.0, calm.velocity.length(), churn, sqrt(sum_along / float(count)),
			sqrt(sum_across / float(count)), sqrt(sum_along / float(count)) / maxf(churn, 0.0001)])
	print("   (in a real stream the spread along the current is about 1 to 1.3 times the shear speed near the surface)")


## 2. The wind with height and behind the curb.
func _check_wind() -> void:
	print("\n2. A steady 5 m/s wind at head height, blowing straight across the street at %.1f m" % JAM_AT)
	var gustiness: float = _tuning.wind_gustiness
	_wind.field.gustiness = 0.0
	var outward: Vector3 = _street.road_dir_at(JAM_AT)
	print("   height above the water    1 cm   4 cm   10 cm   50 cm   2 m")
	var line: String = "   share of it left         "
	for height: float in [0.01, 0.04, 0.1, 0.5, 2.0]:
		line += "%5.2f  " % _wind.low_down(height)
	print(line)
	print("   4 cm above the water, at   5 cm    20 cm   50 cm   90 cm   1.5 m from the curb")
	for toward: float in [1.0, -1.0]:
		_wind.field.steady = outward * 5.0 * toward
		line = "   blowing %s  " % ("off the sidewalk " if toward > 0.0 else "onto the curb    ")
		for offset: float in [0.05, 0.2, 0.5, 0.9, 1.5]:
			var spot: Vector3 = _street.to_world(JAM_AT, offset)
			line += "%5.2f   " % absf(_wind.at(spot, JAM_AT, offset, 0.04).dot(outward))
		print(line + "m/s")
	_wind.field.steady = Vector3.ZERO
	_wind.field.gustiness = gustiness


func _turn_to_wind() -> void:
	# One tick to set the boat round, the next to read what the wind did.
	var along: Vector3 = _street.tangent_at(_boat.course.x)
	if _loads.size() < _turns.size() and _ticks % 2 == 0:
		_flow.gust = along * 3.0
		var turn: float = deg_to_rad(_turns[_loads.size()])
		var facing: Basis = Basis.looking_at(along, Vector3.UP).rotated(Vector3.UP, turn)
		_boat.global_transform = Transform3D(facing, _boat.global_position)
		return
	if _loads.size() < _turns.size():
		_loads.append(_boat.get("_wind_load"))
		return
	if not (_loads[0] > _loads[1] and _loads[1] > _loads[2] and _loads[2] > _loads[3]):
		push_error("Sail load did not fall as the raft turned")
		quit(1)
	var sail: BoatPart = _tuning.part(&"leaf_sail")
	var flat_out: float = 0.5 * _tuning.air_density * 9.0 * sail.sail_area * _tuning.sail_force
	print("\n5. A 3 m/s wind on the raft's leaf sail (%.0f cm2), the raft held still" % (sail.sail_area * 10000.0))
	print("   a flat plate this size held square to it would feel %.1f mN" % (flat_out * 1000.0))
	for index: int in _turns.size():
		print("   sail turned %2.0f degrees off square: %.1f mN" % [_turns[index], _loads[index] * 1000.0])
	_flow.gust = Vector3.ZERO
	_stage += 1


func _hold_still() -> void:
	_boat.freeze = true
	_boat.linear_velocity = Vector3.ZERO
	_boat.angular_velocity = Vector3.ZERO


## Depth and speed of the water under the jam, and its speed in the wake.
func _measure() -> Vector3:
	var depth: float = 0.0
	var under: float = 0.0
	var wake: float = 0.0
	var turbulence: float = _tuning.turbulence
	_tuning.turbulence = 0.0
	var offsets: Array[float] = [0.1, 0.18, 0.26, 0.34]
	for offset: float in offsets:
		depth += _flow.sample_course(JAM_AT, offset).depth
		under += _flow.sample_course(JAM_AT, offset).velocity.length()
		wake += _flow.sample_course(JAM_AT + 0.15, offset).velocity.length()
	_tuning.turbulence = turbulence
	return Vector3(depth, under, wake) / float(offsets.size())


## Fifteen twigs end to end and three abreast: a boom about 40 cm long.
func _boom() -> BoatDesign:
	var design: BoatDesign = BoatDesign.new()
	for row: int in 5:
		for abreast: int in 3:
			design.add(_tuning.part(&"twig"), Vector2((float(abreast) - 1.0) * 0.006, (float(row) - 2.0) * 0.08), 0.0)
	return design


func _launch(design: BoatDesign, distance: float, offset: float, turn: float) -> BuiltBoat:
	_main.call("launch_design", design)
	var boat: BuiltBoat = _main.get("_boat")
	var water: FlowSample = _flow.sample_course(distance, offset)
	var at: Vector3 = _street.to_world(distance, offset)
	at.y = water.surface_y + 0.004
	var facing: Basis = Basis.looking_at(_street.tangent_at(distance), Vector3.UP).rotated(Vector3.UP, turn)
	boat.global_transform = Transform3D(facing, at)
	boat.linear_velocity = water.velocity
	boat.reset_physics_interpolation()
	return boat
