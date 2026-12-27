extends Control
## Project the contact patches into the current view. The tip of the
## tool, the preview and the committed stroke all use the same targets.
const GLUE := preload("res://bench/glue.svg")
const TAPE := preload("res://bench/tape.svg")
const STRING := preload("res://bench/string.svg")
const RADIUS := 6.0 * Style.U

var tool: Binder
var design: BoatDesign
var _spots: Dictionary[Vector2i, Vector2] = {}
var _patches: Dictionary[Vector2i, PackedVector2Array] = {}
var _stroke := PackedVector2Array()
var _targets: Array[Vector2i] = []
var _out_of_stock: bool = false
var _remaining: int = 0
var _hover := Vector2i(-1, -1)
var _projected := Projection.IDENTITY
var _view := Transform3D.IDENTITY
var _room: Rect2


static func icon(tie: Binder) -> Texture2D:
	return GLUE if tie.seals else (TAPE if tie.peels else STRING)


static func draw_icon(canvas: CanvasItem, box: Rect2, _ink: Color, tie: Binder) -> void:
	canvas.draw_texture_rect(icon(tie), box, false)


func select(tie: Binder, boat: BoatDesign) -> void:
	cancel()
	tool = tie
	design = boat
	visible = tool != null
	_spots.clear()
	if visible:
		var side := clampi(roundi(DisplayServer.screen_get_size().y * 0.06), 44, 128)
		var image := icon(tool).get_image()
		image.resize(side, side, Image.INTERPOLATE_LANCZOS)
		Input.set_custom_mouse_cursor(ImageTexture.create_from_image(image), Input.CURSOR_CROSS, Vector2(8, 120) * side / 128.0)
		Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	else:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _exit_tree() -> void:
	if tool != null:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func project(camera: Camera3D, parts: Node3D, room: Rect2, pointer: Vector2) -> void:
	if not visible:
		return
	var view := camera.get_camera_transform().affine_inverse() * parts.global_transform
	var projection := camera.get_camera_projection()
	if _spots.is_empty() or _view != view or _projected != projection or room != _room:
		_view = view
		_projected = projection
		_room = room
		_spots.clear()
		_patches.clear()
		for pair: Vector2i in design.contacts:
			var center := design.contact_spot(pair)
			_spots[pair] = camera.unproject_position(parts.to_global(center))
			var shape := PackedVector2Array()
			for corner: Vector2 in design.contacts[pair]:
				shape.append(camera.unproject_position(parts.to_global(Vector3(corner.x, center.y, -corner.y))))
			_patches[pair] = shape
		queue_redraw()
	var hit := _hit(pointer)
	if hit != _hover:
		_hover = hit
		queue_redraw()


func _hit(point: Vector2) -> Vector2i:
	var found := Vector2i(-1, -1)
	if not _room.has_point(point):
		return found
	var nearest := INF
	for pair: Vector2i in _spots:
		var distance := _spots[pair].distance_squared_to(point)
		if distance < nearest and (distance < RADIUS * RADIUS or Geometry2D.is_point_in_polygon(point, _patches[pair])):
			found = pair
			nearest = distance
	return found


func drawing() -> bool:
	return not _stroke.is_empty()


func paint(point: Vector2) -> void:
	if not drawing():
		_remaining = tool.supply - design.used_tie(tool)
	var start := _stroke[-1] if drawing() else point
	if drawing() and point == start:
		return
	_stroke.append(point)
	# Fill gaps between mouse events so a quick swipe catches narrow joints.
	var steps := maxi(1, ceili(start.distance_to(point) / (RADIUS * 0.45)))
	for i: int in steps:
		var pair := _hit(start.lerp(point, float(i + 1) / steps))
		if pair.x < 0 or _targets.has(pair):
			continue
		if not design.has_binding(pair, tool):
			if _remaining <= 0:
				_out_of_stock = true
				continue
			_remaining -= 1
		_targets.append(pair)
	queue_redraw()


func finish() -> String:
	var result := ""
	if _out_of_stock and _targets.is_empty():
		result = "None left. Pick another tool."
	elif _targets.is_empty():
		result = "Drag over the dots where two parts touch."
	else:
		var count := design.bind_contacts(_targets, tool)
		if _out_of_stock:
			result = "Used the last of your %s. Pick another tool." % tool.display_name.to_lower()
		elif count == 0:
			result = "Already attached with " + tool.display_name.to_lower() + "."
		else:
			result = "%s applied to %d %s." % [tool.display_name, count, "joint" if count == 1 else "joints"]
	cancel()
	return result


func cancel() -> void:
	_stroke.clear()
	_targets.clear()
	_out_of_stock = false
	queue_redraw()


func _draw() -> void:
	if tool == null:
		return
	var width := 9.0 * Style.U if tool.peels else (4.0 if not tool.seals else 6.0) * Style.U
	if _stroke.size() > 1:
		draw_polyline(_stroke, Color(Style.INK_ON_PASTEL, 0.7), width + 4.0, true)
		draw_polyline(_stroke, Color(tool.color, 0.85), width, true)
	for pair: Vector2i in _spots:
		var at := _spots[pair]
		if not _room.has_point(at):
			continue
		var active := _targets.has(pair) or (not drawing() and _hover == pair)
		var radius := RADIUS * (0.91 if active else 0.61)
		var applied: bool = design.painted.get(pair) == tool
		if active and Geometry2D.triangulate_polygon(_patches[pair]).size() > 0:
			draw_colored_polygon(_patches[pair], Color(Style.GOLD, 0.6))
		draw_circle(at, radius + 3.0, Style.INK_ON_PASTEL, true, -1, true)
		draw_circle(at, radius, Style.GOLD if active else (Style.lit(3) if applied else Style.PAPER_ON_PASTEL), true, -1, true)
		if active or applied:
			draw_circle(at, radius * 0.42, Style.INK_ON_PASTEL, true, -1, true)
