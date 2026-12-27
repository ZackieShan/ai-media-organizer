extends SceneTree
## Run with a rendering device and --fixed-fps 60 -s tools/play_check.gd.
## Uses the passing player's raft so this never writes to a player's book.
var game: Node
var errors: int = 0


func _initialize() -> void:
	OS.set_environment("TITLE", "0")
	root.content_scale_size = Vector2i(3840, 2160)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	_check.call_deferred()


func _expect(ok: bool, description: String) -> void:
	if not ok:
		errors += 1
		push_error(description)
	else:
		print("PASS ", description)


func _button(at: Vector2, pressed: bool, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.pressed = pressed
	root.push_input(event, true)


func _motion(at: Vector2, movement: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.relative = movement
	root.push_input(event, true)


func _click(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_motion(at, Vector2.ZERO)
	_button(at, true, button)
	_button(at, false, button)


func _snapshot(label: String) -> void:
	var path := OS.get_environment("REGATTA_SHOTS")
	if not path.is_empty():
		root.get_texture().get_image().save_jpg(path.path_join(label + ".jpg"), 0.94)


func _check() -> void:
	var bench: BuildBench = game.get_node("Bench")
	var car: Car = game.get_node("Car")
	var hud: Hud = game.get("_hud")
	var dam: LeafDam = game.get_node("LeafDam")
	var water: FlowField = game.get_node("Water")
	var street: Street = game.get_node("Street")
	var storm: Storm = game.get_node("Storm")
	var kid: Kid = game.get_node("Kid")
	var tuning: Tuning = game.get("tuning")
	storm.auto = false
	storm.intensity = 0.55
	water.settle()
	car.set_physics_process(false)
	for i: int in 12:
		await RenderingServer.frame_post_draw
	_expect(water.simulated, "Water solver running")
	car.coming.emit()
	_expect(hud.cheer.is_empty(), "No car alerts at the bench")
	var center := bench._canvas.room().get_center()
	var before := bench.design.to_data(tuning)
	_click(bench._tray[tuning.part(&"twig")].get_global_rect().get_center())
	_expect(bench._tool != null, "Tray selects a part")
	_click(bench._cursor.get_global_rect().get_center())
	_click(center + Vector2(300, 0))
	_expect(bench._tool == null and bench.design.to_data(tuning) == before, "Cursor cannot place a part")
	var twig := tuning.part(&"twig")
	bench._pick(twig)
	var loose_part := center + Vector2(380, 0)
	_click(loose_part)
	_click(bench._tray[twig].get_global_rect().get_center())
	_expect(bench._tool == null and bench.design.count() == 9, "Clicking a selected part returns to cursor")
	_button(loose_part, true)
	_motion(loose_part + Vector2(90, 0), Vector2(90, 0))
	_button(loose_part + Vector2(90, 0), false)
	_expect(bench._picked == 8 and bench.design.spots[8].x > 0.08, "Cursor drags existing pieces")
	bench._put_back()
	var orbit := Vector2(165, 195)
	_button(center, true, MOUSE_BUTTON_RIGHT)
	_motion(center + orbit, orbit)
	_button(center + orbit, false, MOUSE_BUTTON_RIGHT)
	_expect(bench._view_tilt > 0.2 and absf(bench._view_turn) > 0.2 and not bench._orbiting and bench.design.to_data(tuning) == before, "Right drag inspects without editing")
	for i: int in 8:
		await RenderingServer.frame_post_draw
	_snapshot("builder")
	var glue := tuning.binder(&"super_glue")
	var pair := Vector2i(0, 5)
	for id: StringName in [&"super_glue", &"sticky_tape", &"yoyo_string", &"fishing_line", &"butcher_twine"]:
		var binder := tuning.binder(id)
		_click(bench._tie_tray[binder].get_global_rect().get_center())
		await RenderingServer.frame_post_draw
		_expect(bench._brush.tool == binder and bench._tool == null, binder.display_name + " cursor")
		if not bench._brush._spots.has(pair):
			_expect(false, "Missing joint")
			continue
		var start: Vector2 = bench._brush._spots[pair]
		var end: Vector2 = bench._brush._spots[Vector2i(4, 5)]
		_button(start, true)
		_motion(end, end - start)
		await RenderingServer.frame_post_draw
		if binder == glue:
			_snapshot("brush")
		_button(end, false)
		_expect(bench.design.painted.get(pair) == binder and bench.design.painted.get(Vector2i(4, 5)) == binder and not bench.design.painted.has(Vector2i(0, 6)), binder.display_name + " follows the stroke")
	_click(bench._tie_tray[glue].get_global_rect().get_center())
	await RenderingServer.frame_post_draw
	if bench._brush._spots.has(pair):
		_click(bench._brush._spots[pair])
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	root.push_input(escape, true)
	_expect(bench._brush.tool == null and not paused, "Escape puts away the tool")
	paused = false
	var tiny: Binder = glue.duplicate()
	tiny.supply = 1
	var trial := bench.design.copy()
	var swipe: Array[Vector2i] = [pair, pair, Vector2i(4, 5)]
	_expect(trial.bind_contacts(swipe, tiny) == 1 and trial.used_tie(tiny) == 1, "Fast strokes respect inventory and repeated joints")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(bench.design.to_data(tuning)))
	var restored := BoatDesign.from_data(saved, tuning)
	_expect(restored.painted == bench.design.painted and restored.painted.get(pair) == glue, "Per-joint materials survive a save")
	var log := ShipLog.new(restored.copy())
	_expect(log.tie_of[pair] == glue, "Launch uses the painted joint")
	var old_save := restored.to_data(tuning)
	old_save.erase("joins")
	_expect(BoatDesign.from_data(old_save, tuning).lashings.size() == restored.lashings.size(), "Earlier boats load with their original ties")
	log.gone[1] = 1
	_expect(log.what_is_left([]).painted.get(Vector2i(0, 4)) == glue, "Lost parts remap surviving joints")
	game.launch_design(bench.design.copy())
	car.coming.emit()
	_expect(hud.cheer.contains("car"), "Car alerts resume afloat")
	for i: int in 6:
		await RenderingServer.frame_post_draw
	_snapshot("hud")
	_expect(Hud.covered[-1].end.y > hud.size.y * 0.94, "Notification anchored to bottom")
	var camera: Camera3D = game.get_node("Camera")
	camera.set_process(false)
	var course := Vector2(7.5, tuning.channel_offset)
	var point := street.to_world(course.x, course.y)
	point.y = water.sample_course(course.x, course.y).surface_y
	var aimed := camera.unproject_position(point)
	_click(aimed)
	await physics_frame
	await physics_frame
	var rocks := kid._rocks()
	_expect(rocks.size() == 1 and rocks[0].course.distance_to(course) < 0.15, "Rock lands at distant preview")
	if not rocks.is_empty():
		_click(camera.unproject_position(rocks[0].global_position), MOUSE_BUTTON_RIGHT)
		_expect(kid._rocks().is_empty() and kid.rocks_in_hand == tuning.rock_count, "Right click retrieves a distant rock")
	_click(aimed, MOUSE_BUTTON_RIGHT)
	_expect(kid.rocks_in_hand == tuning.rock_count, "Empty right click leaves inventory alone")
	car.drive_by(1.1, dam.distance() - Car.WHEELBASE * 0.5)
	await physics_frame
	await physics_frame
	_expect(dam.is_cleared(), "A passing tyre breaks the leaf dam")
	var size_before := dam._leaves[0].scale
	for i: int in 170:
		await physics_frame
	_expect(dam._leaves[0].visible and dam._leaves[0].scale.is_equal_approx(size_before) and dam._hold == 0.0, "Released leaves stay full size after the surge")
	var carried: int = 0
	for at: Vector2 in dam._course:
		if at.x > dam.distance() + tuning.leaf_dam_thickness:
			carried += 1
	_expect(carried > 0, "Current carries leaves downstream")
	game._open_bench()
	_expect(hud.cheer.is_empty(), "Returning to the bench clears notifications")
	dam.restore()
	storm.intensity = 0.1
	water.settle()
	for i: int in 135:
		await physics_frame
		dam.check_load(null, 1.0 / 120.0)
	_expect(not dam.is_cleared(), "Light flow leaves the dam intact")
	storm.intensity = 1.0
	water.settle()
	for i: int in 300:
		await physics_frame
		dam.check_load(null, 1.0 / 120.0)
		if dam.is_cleared():
			break
	_expect(dam.is_cleared(), "Sustained flood pressure breaks the dam without traffic")
	_expect(street.to_world(street.length + 50.0, 0.0).distance_to(street.position_at(street.length)) > 49.0, "Road runs beyond the drain")
	print("Play check failures: ", errors)
	quit(int(errors > 0))
