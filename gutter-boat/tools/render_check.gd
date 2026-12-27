extends SceneTree
## Benchmark the full game with a paper boat, steady rain and a passing
## gust. With --fixed-fps 60 each measured frame includes two physics
## steps. Use the monotonic wall clock, never the simulated frame delta.
##
## godot --disable-vsync --fixed-fps 60 -s tools/render_check.gd -- 480 0.61

const WARMUP := 60
var _frames := 480
var _strength := 0.61
var _main: Node
var _frame := 0
var _tick := 0
var _last := 0
var _wall := PackedFloat64Array()
var _gpu := PackedFloat64Array()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_frames = maxi(60, args[0].to_int())
	if args.size() > 1:
		_strength = clampf(args[1].to_float(), 0.0, 1.0)
	OS.set_environment("TITLE", "0")
	OS.set_environment("HAPPENINGS", "0")
	root.content_scale_size = Vector2i(3840, 2160)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	_main = load("res://game/main.tscn").instantiate()
	root.add_child(_main)


func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _tick == 1:
		var storm: Storm = _main.get_node("Storm")
		storm.auto = false
		storm.kind = Storm.Kind.STEADY
		storm.intensity = _strength
		var flow: FlowField = _main.get_node("Water")
		if not flow.simulated:
			push_error("Render check requires a GPU water simulation")
			quit(2)
			return true
		flow.settle()
		_main.call("launch")
	if _tick == 165:
		var wind := _main.get_node_or_null("Wind") as Wind
		if wind:
			wind.gust(1.25, 0.8)
	return false


func _process(_delta: float) -> bool:
	_frame += 1
	var now := Time.get_ticks_usec()
	if _frame == WARMUP:
		var output := Vector2i(root.get_texture().get_size())
		print("Mode %s, viewport %s, 3D scale %.2f, storm %.2f, %d frames" % [
				RenderProfile.mode, output, root.scaling_3d_scale, _strength, _frames])
		if output != Vector2i(3840, 2160):
			push_error("Expected a 3840 × 2160 viewport")
			quit(2)
			return true
	if _frame > WARMUP:
		_wall.append((now - _last) * 0.001)
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	_last = now
	if _frame < _frames + WARMUP:
		return false
	var mean := _report("Wall", _wall)
	_report("GPU", _gpu)
	print("Throughput %.1f FPS, %d simulation ticks including warmup" % [1000.0 / mean, _tick])
	return true


func _report(label: String, samples: PackedFloat64Array) -> float:
	samples.sort()
	var total := 0.0
	var within := 0
	for ms: float in samples:
		total += ms
		if ms <= 1000.0 / 60.0:
			within += 1
	var mean := total / _frames
	print("%s mean %.2f ms, median %.2f, p95 %.2f, p99 %.2f, %.1f%% within 16.67 ms" % [
		label, mean, samples[int(_frames * 0.5)], samples[ceili(_frames * 0.95) - 1],
		samples[ceili(_frames * 0.99) - 1], 100.0 * within / _frames])
	return mean
