class_name BuildBench
extends Node3D
## Where the kid builds a boat: a green cutting mat on the sidewalk and a
## pocketful of small things to build with. It is made for someone who
## cannot read much yet.
##
## Pick a part from the pictures along the bottom. A ghost of it follows
## the pointer over the cardboard: click to put it down. Drag a part to
## move it. The part last touched is the one in hand: the Turn buttons,
## the mouse wheel and Q and E turn it, and Put it back (or dragging it
## off the cardboard) returns it to the pocket. Parts that touch are tied
## together. Parts set down later lie on top of the ones they cross.
##
## Right-drag to orbit the raft. Choose a binding tool and drag over
## individual joints to change their material. Cursor or Escape deselects.
##
## After a run it shows what came back: parts that were lost are faint red
## outlines to click and replace, and parts whose lashings were knocked
## loose are marked until they are picked up and set down again.

## The kid wants to launch what is on the bench.
signal launch_requested(design: BoatDesign)
## The kid would rather fold a paper boat.
## The origami book's button was pressed.
signal paper_boat_requested
## The kid wants the club's front page.
signal club_requested
## A boat went into the hall of fame, and the pocket changed.
signal boat_kept

## A green cutting mat: nothing the kid builds with is that colour, so
## every part stands out on it.
const MAT: Color = Color(0.13, 0.36, 0.33)
const MAT_LINE: Color = Color(0.56, 0.78, 0.72)
const LOST_TINT: Color = Color(1.0, 0.15, 0.1)
const LOOSE_TINT: Color = Color(1.0, 0.75, 0.1)
const CAMERA_FOV: float = 32.0
## How far over the camera leans for the view from the side.
const SIDE_TILT: float = 62.0
## How far one press of a Look button turns the cardboard.
const VIEW_STEP: float = 45.0
const JoinBrush = preload("res://bench/join_brush.gd")
## Past this angle the raft lifts off the mat for underside inspection.
const EDIT_LIMIT: float = 1.26

@export var tuning: Tuning
@export var street: Street
@export var pointer: PointerInput

## What is on the bench.
## How tall a button in the tray is, against a plain control.
const TRAY_TALL: float = 1.25
const PLAN_TINT: Color = Color(1.0, 1.0, 1.0, 0.3)
const PLAN_NEXT: Color = Color(1.0, 0.9, 0.35, 0.95)
## Boats to copy, for a first build or a new idea: what each is called, and
## the parts to put down in order. Each part is its name in the tuning
## resource, where it goes on the mat (across, then toward the front) and
## how it is turned. All are made of what is in the pocket on the first day.
const PLANS: Array[Dictionary] = [
	{
		"name": "a raft",
		"parts": [
			[&"twig", Vector2(-0.016, 0.0), 0.0], [&"twig", Vector2(-0.008, 0.0), 0.0], [&"twig", Vector2(0.0, 0.0), 0.0],
			[&"twig", Vector2(0.008, 0.0), 0.0], [&"twig", Vector2(0.016, 0.0), 0.0],
			[&"lolly_stick", Vector2(0.0, 0.028), PI * 0.5], [&"lolly_stick", Vector2(0.0, -0.028), PI * 0.5],
			[&"leaf_sail", Vector2(0.0, 0.028), 0.0], [&"army_man", Vector2(0.0, -0.028), 0.0],
		],
	},
	{
		"name": "a cap boat",
		"parts": [
			[&"bottle_cap", Vector2(-0.02, 0.0), 0.0], [&"bottle_cap", Vector2(0.02, 0.0), 0.0],
			[&"lolly_stick", Vector2(0.0, 0.0), PI * 0.5], [&"paper_sail", Vector2(0.0, 0.0), 0.0],
		],
	},
	{
		"name": "a float boat",
		"parts": [
			[&"bottle_cap", Vector2(-0.036, -0.022), 0.0], [&"bottle_cap", Vector2(-0.036, -0.022), 0.0, 1, &"super_glue"],
			[&"bottle_cap", Vector2(0.036, -0.022), 0.0], [&"bottle_cap", Vector2(0.036, -0.022), 0.0, 1, &"super_glue"],
			[&"bottle_cap", Vector2(0.0, 0.036), 0.0], [&"bottle_cap", Vector2(0.0, 0.036), 0.0, 1, &"super_glue"],
			[&"lolly_stick", Vector2(0.0, -0.022), PI * 0.5, 0, &"super_glue"], [&"lolly_stick", Vector2(0.0, 0.008), 0.0, 0, &"super_glue"],
			[&"paper_sail", Vector2(0.0, 0.036), 0.0], [&"army_man", Vector2(0.0, -0.022), 0.0],
		],
	},
	{
		"name": "a twin raft",
		"parts": [
			[&"twig", Vector2(-0.036, 0.0), 0.0], [&"twig", Vector2(-0.028, 0.0), 0.0],
			[&"twig", Vector2(0.028, 0.0), 0.0], [&"twig", Vector2(0.036, 0.0), 0.0],
			[&"lolly_stick", Vector2(0.0, 0.025), PI * 0.5], [&"lolly_stick", Vector2(0.0, -0.025), PI * 0.5],
			[&"leaf_sail", Vector2(0.0, 0.025), 0.0], [&"army_man", Vector2(0.0, -0.025), 0.0],
		],
	},
]

var design: BoatDesign = BoatDesign.new()
## Parts lost for good today, by kind. They are gone from the pocket.
var spent: Dictionary[BoatPart, int] = {}

## Parts lost on the last run and not yet replaced: [kind, spot, turn] each.
var _lost: Array[Array] = []
## The parts of the plan being copied that are not down yet: each a kind, a spot and a turn.
var _plan: Array[Array] = []
## Which plan that is, how many parts it has, and what it makes. -1 for none.
var _plan_index: int = -1
var _plan_size: int = 0
var _plan_button: UiButton = null
var _book_button: UiButton = null
## True while another page (the origami book) lies over the bench: keys and clicks are not for the bench then.
var covered: bool = false
var _is_open: bool = false
var _grab_height: float = 0.0
var _tool: BoatPart = null
var _tool_turn: float = 0.0
## Which of the six ways up the next part goes down.
var _tool_way: int = 0
var _twine: Binder
var _cursor: UiButton
var _brush: JoinBrush
var _orbiting: bool = false
var _tie_tray: Dictionary[Binder, UiButton] = {}
var _held: int = -1
## The part in hand: the one the Turn buttons turn.
var _picked: int = -1
var _grab: Vector2 = Vector2.ZERO
var _moved: bool = false
var _press_at: Vector2
var _camera: Camera3D = null
var _parts: Node3D = null
var _ghost: Node3D = null
var _ghost_of: BoatPart = null
## Where the turntable is turned to, and where it is heading.
var _view_turn: float = 0.0
var _view_turn_to: float = 0.0
var _view_tilt: float = 0.0
var _view_tilt_to: float = 0.0
var _distance: float = 1.0
var _layer: CanvasLayer = null
var _canvas: BenchCanvas = null
var _tray: Dictionary[BoatPart, UiButton] = {}
var _tray_row: Array[UiButton] = []
var _part_buttons: Array[UiButton] = []
var _side: UiButton = null
var _launch: UiButton = null
var _keep: UiButton = null
var _name_sheet: NameSheet = null


func _ready() -> void:
	var along: Vector3 = street.tangent_at(tuning.launch_distance)
	along = Vector3(along.x, 0.0, along.z).normalized()
	var right: Vector3 = along.cross(Vector3.UP)
	# A cutting mat, thick enough to lie level on the tilted sidewalk.
	var at: Vector3 = street.to_world(
		tuning.launch_distance, StreamBed.MAT_OFFSET, street.profile_height(StreamBed.MAT_OFFSET) + 0.014)
	# Clear of the highest ground anywhere under it: a stream's bank is not flat.
	for ahead: int in range(-3, 4):
		for aside: int in range(-3, 4):
			at.y = maxf(at.y, 0.014 + street.ground_height(
				tuning.launch_distance + tuning.bench_length * float(ahead) / 6.0,
				StreamBed.MAT_OFFSET + tuning.bench_width * float(aside) / 6.0))
	# The bench's own -Z is the bow, the same as a boat's.
	global_transform = Transform3D(Basis(right, Vector3.UP, -along), at)

	var sheet: BoxMesh = BoxMesh.new()
	sheet.size = Vector3(tuning.bench_width, 0.02, tuning.bench_length)
	var card: ShaderMaterial = ShaderMaterial.new()
	card.shader = preload("res://bench/cutting_mat.gdshader")
	card.set_shader_parameter(&"mat_color", MAT)
	card.set_shader_parameter(&"line_color", MAT_LINE)
	card.set_shader_parameter(&"mat_size", Vector2(tuning.bench_width, tuning.bench_length))
	sheet.material = card
	var mat: MeshInstance3D = MeshInstance3D.new()
	mat.mesh = sheet
	mat.position = Vector3(0.0, -0.01, 0.0)
	add_child(mat)
	_build_front_mark()
	_parts = Node3D.new()
	_parts.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_parts)

	_camera = Camera3D.new()
	# The bench is indoors: no rain falls across it.
	_camera.add_to_group(Rain.UNDER_COVER)
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.fov = CAMERA_FOV
	_camera.near = 0.02
	add_child(_camera)

	_build_tray()
	pointer.pressed.connect(_on_pointer_pressed)
	pointer.dragged.connect(_on_pointer_dragged)
	pointer.released.connect(_on_pointer_released)
	visible = false
	_layer.visible = false


func is_open() -> bool:
	return _is_open


## Lays a design out on the bench, with outlines where parts were lost.
func open(with: BoatDesign, lost: Array[Array] = []) -> void:
	design = with
	_lost = lost
	for gone: Array in lost:
		var kind: BoatPart = gone[0]
		if kind.is_daily():
			# Out of today's pocketful.
			spent[kind] = spent.get(kind, 0) + 1
		else:
			# It floated away, and it was the kid's only one of those.
			Pocket.lose(kind)
	_is_open = true
	_tool = null
	_view_tilt = 0.0
	_view_tilt_to = 0.0
	_update_side()
	_held = -1
	_picked = -1
	visible = true
	_layer.visible = true
	_camera.current = true
	_fill_tray()
	var told: PackedStringArray = Pocket.take_news()
	if not told.is_empty():
		_canvas.cheer(" ".join(told))
	_refresh()


func close() -> void:
	_orbiting = false
	_brush.select(null, design)
	_is_open = false
	_name_sheet.visible = false
	visible = false
	_layer.visible = false
	_camera.current = false


## Says which gutter the boat is being built for.
## Says on the origami book's button whether there is a page in it that has not been folded yet.
func show_pages(fresh: int) -> void:
	if _book_button != null:
		_book_button.caption = "New page" if fresh > 0 else "Paper folds"


func show_gutter(gutter: Gutter, index: int, count: int) -> void:
	if gutter == null:
		_canvas.where = ""
	else:
		_canvas.where = "Gutter %d of %d: %s" % [index + 1, count, gutter.display_name]
		if index >= count:
			_canvas.where = gutter.display_name
	_canvas.queue_redraw()


## A new day: the pocket is full again.
func refill() -> void:
	spent.clear()


## How many of a kind are left in the pocket.
func left(kind: BoatPart) -> int:
	return Pocket.holds(kind) - design.used(kind) - spent.get(kind, 0)


func request_launch() -> void:
	if design.count() > 0:
		launch_requested.emit(design.copy())


func _process(delta: float) -> void:
	if not _is_open:
		return
	# The turntable eases round to where it was sent.
	var ease: float = 1.0 - exp(-delta * 9.0)
	_view_turn = lerp_angle(_view_turn, _view_turn_to, ease)
	_view_tilt = lerpf(_view_tilt, _view_tilt_to, ease)
	_place_camera()
	_move_ghost()
	_brush.project(_camera, _parts, _canvas.room(), pointer.screen_position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and _is_open:
		_orbiting = false
		_brush.cancel()
		pointer.feed_release(pointer.screen_position)


func _input(event: InputEvent) -> void:
	if not _is_open or covered or _name_sheet.visible:
		return
	# Escape puts away a tool before the pause menu handles the key.
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and not event.echo:
		if _orbiting or _tool != null or _brush.tool != null or _picked >= 0:
			_select()
			get_viewport().set_input_as_handled()
		return
	# Keep dragging across tray boundaries. A button below the release
	# point must never steal the release and leave the pointer stuck.
	if _orbiting:
		if event is InputEventMouseMotion:
			_view_turn_to = wrapf(_view_turn_to - event.relative.x * TAU / _canvas.room().size.x, -PI, PI)
			_view_tilt_to = clampf(_view_tilt_to + event.relative.y * PI / _canvas.room().size.y, 0.0, PI)
			_view_turn = _view_turn_to
			_view_tilt = _view_tilt_to
			_update_side()
			_place_camera()
			pointer.feed_move(event.position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_orbiting = false
		if event is InputEventMouse:
			get_viewport().set_input_as_handled()
	elif pointer.is_down:
		if event is InputEventMouseMotion:
			pointer.feed_move(event.position)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			pointer.feed_release(event.position)
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open or _name_sheet.visible or covered or _brush.drawing():
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed:
		if button.button_index == MOUSE_BUTTON_RIGHT and not pointer.is_down and _canvas.room().has_point(button.position):
			_orbiting = true
			_view_turn_to = _view_turn
			_view_tilt_to = _view_tilt
			get_viewport().set_input_as_handled()
		elif button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_turn_part(1.0)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_turn_part(-1.0)
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_E:
			_turn_part(1.0)
		KEY_Q:
			_turn_part(-1.0)
		KEY_R:
			if not key.echo:
				_tip_part(Vector3.BACK)
		KEY_F:
			if not key.echo:
				_tip_part(Vector3.RIGHT)
		KEY_LEFT:
			_turn_view(-1.0)
		KEY_RIGHT:
			_turn_view(1.0)
		KEY_DELETE, KEY_BACKSPACE:
			if not key.echo:
				_put_back()


## Where on the cardboard a point on the screen is, in the design's own measure.
func _spot_under(screen_position: Vector2, height: float = 0.0) -> Vector2:
	var from: Vector3 = _camera.project_ray_origin(screen_position)
	var toward: Vector3 = _camera.project_ray_normal(screen_position)
	var hit: Variant = Plane(global_basis.y, global_position + global_basis.y * height).intersects_ray(from, toward)
	if hit == null:
		return Vector2(INF, INF)
	var local: Vector3 = to_local(hit as Vector3)
	return Vector2(local.x, -local.z)


## Aim at the visible hull from the side instead of picking the mat far
## behind the part. The same raised plane preserves the grab offset.
func _pick_at(screen_position: Vector2) -> int:
	var from := to_local(_camera.project_ray_origin(screen_position))
	var ray := global_basis.inverse() * _camera.project_ray_normal(screen_position)
	var closest := INF
	var picked := -1
	for i: int in design.count():
		var box := AABB(-design.kinds[i].extent(0) * 0.5, design.kinds[i].extent(0)).grow(0.001)
		var inverse := design.basis(i).inverse()
		var start := inverse * (from - design.middle(i))
		var hit: Variant = box.intersects_ray(start, inverse * ray)
		if hit != null and start.distance_squared_to(hit) < closest:
			closest = start.distance_squared_to(hit)
			picked = i
	return picked


func _on_cardboard(spot: Vector2) -> bool:
	return absf(spot.x) <= tuning.bench_width * 0.5 and absf(spot.y) <= tuning.bench_length * 0.5


func _snapped(spot: Vector2) -> Vector2:
	return spot.snappedf(tuning.bench_snap)


func _on_pointer_pressed(screen_position: Vector2) -> void:
	if not _is_open or _name_sheet.visible or covered or _orbiting:
		return
	if not _canvas.room().has_point(screen_position):
		return
	if _brush.tool != null:
		_brush.project(_camera, _parts, _canvas.room(), screen_position)
		_brush.paint(screen_position)
		return
	if _view_tilt > EDIT_LIMIT:
		_canvas.cheer("Choose From above to move parts on the mat.", 2.0)
		return
	var spot: Vector2 = _spot_under(screen_position)
	_held = -1
	# The bright shape of a plan: put its part there.
	if not _plan.is_empty():
		var next_kind: BoatPart = _plan[0][0]
		var shape: PackedVector2Array = next_kind.outline(0.007, _plan[0][3])
		var set_at: Transform2D = Transform2D(-(_plan[0][2] as float), _plan[0][1] as Vector2)
		if Geometry2D.is_point_in_polygon(set_at.affine_inverse() * spot, shape):
			design.add(next_kind, _plan[0][1], _plan[0][2], _plan_tie(_plan[0]), _plan[0][3])
			_picked = -1
			_plan.remove_at(0)
			_refresh()
			return
	# A lost part's outline: put a new one there.
	for index: int in _lost.size():
		var kind: BoatPart = _lost[index][0]
		var outline: PackedVector2Array = kind.outline(0.003, _lost[index][3])
		var place: Transform2D = Transform2D(-(_lost[index][2] as float), _lost[index][1] as Vector2)
		if Geometry2D.is_point_in_polygon(place.affine_inverse() * spot, outline):
			if left(kind) > 0:
				_picked = design.add(kind, _lost[index][1], _lost[index][2], _twine, _lost[index][3])
				_lost.remove_at(index)
				_refresh()
			return
	var under: int = _pick_at(screen_position)
	_grab_height = 0.0
	if under >= 0 and _tool == null:
		_grab_height = design.middle(under).y
		_grab = design.spots[under] - _spot_under(screen_position, _grab_height)
		_held = under
		_press_at = screen_position
		_picked = _held
		_moved = false
	elif _tool != null and _on_cardboard(spot) and left(_tool) > 0:
		_grab = Vector2.ZERO
		_held = design.add(_tool, _snapped(spot), _tool_turn, _twine, _tool_way)
		_picked = _held
		_moved = true
	else:
		_picked = -1
	_refresh()


func _on_pointer_dragged(screen_position: Vector2, _movement: Vector2) -> void:
	if _brush.drawing():
		_brush.paint(screen_position)
		return
	if not _is_open or _held < 0:
		return
	if not _moved and _press_at.distance_to(screen_position) < 3.0 * Style.U:
		return
	var spot: Vector2 = _snapped(_spot_under(screen_position, _grab_height) + _grab)
	if spot.is_finite() and spot != design.spots[_held]:
		if not _moved:
			_held = design.bring_to_top(_held, design.ties[_held])
			_picked = _held
		design.spots[_held] = spot
		design.settle()
		_moved = true
		_refresh()


func _on_pointer_released(screen_position: Vector2) -> void:
	if _brush.drawing():
		_brush.paint(screen_position)
		_canvas.cheer(_brush.finish(), 1.6)
		_refresh()
		return
	if not _is_open or _held < 0:
		return
	if not _moved:
		design.loose[_held] = 0
	if not _on_cardboard(design.spots[_held]):
		# Dragged off the cardboard: back in the pocket.
		design.remove(_held)
		_picked = -1
	_held = -1
	if _tool != null and left(_tool) <= 0:
		_tool = null
	_refresh()


## Turns the part in hand one step, or the next part to be put down if none is.
func _turn_part(steps: float) -> void:
	var by: float = deg_to_rad(tuning.bench_turn) * steps
	if _picked >= 0 and _picked < design.count():
		design.turns[_picked] = fposmod(design.turns[_picked] + by, TAU)
		design.settle()
		if design.kinds[_picked] == _tool:
			_tool_turn = design.turns[_picked]
		_refresh()
	else:
		_tool_turn = fposmod(_tool_turn + by, TAU)


## Rolls the part in hand a quarter turn about its own length, or tips it
## a quarter turn end over end. With nothing in hand, the next part put
## down goes down that way. A sail has to stand up, so it does neither.
func _tip_part(about: Vector3) -> void:
	if _picked >= 0 and _picked < design.count():
		if design.kinds[_picked].shape == BoatPart.Shape.SAIL:
			return
		design.tip(_picked, about)
		if design.kinds[_picked] == _tool:
			_tool_turn = design.turns[_picked]
			_tool_way = design.ways[_picked]
		_refresh()
	elif _tool != null and _tool.shape != BoatPart.Shape.SAIL:
		var sits: Array = BoatPart.way_up_of(Basis(Vector3.UP, -_tool_turn) * BoatPart.WAYS_UP[_tool_way] * Basis(about, PI * 0.5))
		_tool_way = sits[0]
		_tool_turn = sits[1]
		_refresh()


## Puts the part in hand back in the pocket.
func _put_back() -> void:
	if _picked < 0 or _picked >= design.count():
		return
	design.remove(_picked)
	_picked = -1
	_held = -1
	_refresh()


## Turns the cardboard on its turntable.
func _turn_view(steps: float) -> void:
	_view_turn_to += deg_to_rad(VIEW_STEP) * steps


func _toggle_side() -> void:
	_view_tilt_to = deg_to_rad(SIDE_TILT) if _side.button_pressed else 0.0
	_side.text = "From above" if _side.button_pressed else "From the side"
	_canvas.lay_out()


func _update_side() -> void:
	var tilted: bool = _view_tilt_to > 0.02
	if _side.button_pressed != tilted:
		_side.button_pressed = tilted
		_side.text = "From above" if tilted else "From the side"
		_canvas.lay_out()


## Sets the camera over the cardboard, as far round and as far over as the
## turntable is, and far enough back that the cardboard fills the room the
## trays leave it.
func _place_camera() -> void:
	var room: Rect2 = _canvas.room()
	var screen: Vector2 = _canvas.size
	if screen.y <= 0.0 or room.size.y <= 0.0:
		return
	# The cardboard seen from above, with a little air round it.
	var need: Vector2 = Vector2(tuning.bench_width, tuning.bench_length) * 1.12
	var span: float = maxf(need.y / (room.size.y / screen.y), need.x / (room.size.x / screen.y))
	_distance = span * 0.5 / tan(deg_to_rad(CAMERA_FOV) * 0.5)
	var round_about: Basis = Basis(Vector3.UP, _view_turn)
	# Stop the camera above the pavement and finish the orbit by lifting
	# and turning just the preview. Never rotate the saved design.
	var tilt := minf(_view_tilt, EDIT_LIMIT)
	var extra := _view_tilt - tilt
	var lift := sin(extra) * need.length() * 0.5 + maxf(-cos(extra), 0.0) * 0.15
	_parts.transform = Transform3D(Basis(round_about.x, -extra), Vector3.UP * lift)
	var lean: Vector3 = round_about * Vector3(0.0, cos(tilt), sin(tilt))
	var up: Vector3 = round_about * Vector3.FORWARD
	_camera.transform = Transform3D(Basis.looking_at(-lean, up), lean * _distance + _parts.position)
	# The room is not in the middle of the screen: shift the picture to it.
	var per_pixel: float = span / screen.y
	_camera.h_offset = (screen.x * 0.5 - room.get_center().x) * per_pixel
	_camera.v_offset = (room.get_center().y - screen.y * 0.5) * per_pixel


## A ghost of the part about to be put down, under the pointer.
func _move_ghost() -> void:
	var spot: Vector2 = _spot_under(pointer.screen_position)
	var wanted: bool = (
		_tool != null and not _orbiting and not covered and not _name_sheet.visible
		and _view_tilt <= EDIT_LIMIT and _held < 0 and not pointer.is_down and spot.is_finite() and _on_cardboard(spot)
		and left(_tool) > 0 and _canvas.room().has_point(pointer.screen_position)
	)
	if not wanted:
		if _ghost != null:
			_ghost.visible = false
		return
	if _ghost == null or _ghost_of != _tool:
		if _ghost != null:
			_ghost.queue_free()
		_ghost = PartLook.build(_tool)
		_ghost_of = _tool
		PartLook.tint(_ghost, Color.WHITE, 0.55)
		add_child(_ghost)
	var at: Vector2 = _snapped(spot)
	var under: int = design.part_at(at)
	var base: float = design.bottoms[under] + design.tall(under) if under >= 0 else 0.0
	_ghost.visible = true
	_ghost.transform = Transform3D(
		Basis(Vector3.UP, -_tool_turn) * BoatPart.WAYS_UP[_tool_way], Vector3(at.x, base + _tool.extent(_tool_way).y * 0.5 + 0.002, -at.y)
	)


## Shows the design as it now stands.
func _refresh() -> void:
	for child: Node in _parts.get_children():
		_parts.remove_child(child)
		child.queue_free()
	for index: int in design.count():
		var look: Node3D = PartLook.build(design.kinds[index], index)
		look.transform = Transform3D(design.basis(index), design.middle(index))
		if index == _held:
			look.position.y += 0.004
			PartLook.tint(look, Color.WHITE, 0.35)
		elif index == _picked:
			PartLook.tint(look, Style.pale2(3), 0.4)
		elif design.loose[index] != 0:
			PartLook.tint(look, LOOSE_TINT, 0.65)
		_parts.add_child(look)
	for index: int in design.lashings.size():
		var wrap: Node3D = PartLook.lashing(design.lashing_ties[index])
		wrap.position = design.lashing_spot(index)
		_parts.add_child(wrap)
	for gone: Array in _lost:
		var kind: BoatPart = gone[0]
		var ghost: Node3D = PartLook.build(kind)
		var spot: Vector2 = gone[1]
		ghost.transform = Transform3D(
			Basis(Vector3.UP, -(gone[2] as float)) * BoatPart.WAYS_UP[gone[3] as int], Vector3(spot.x, 0.001, -spot.y)
		)
		ghost.scale = Vector3(1.0, 0.08, 1.0)
		PartLook.tint(ghost, LOST_TINT, 0.9)
		_parts.add_child(ghost)
	# The plan being copied: a flat shape for every part still to go, the
	# next one bright, each with its number.
	for index: int in _plan.size():
		_parts.add_child(_plan_shape(_plan[index], _plan_size - _plan.size() + index + 1, index == 0))

	_cursor.button_pressed = _tool == null and _brush.tool == null
	for kind: BoatPart in _tray:
		_tray[kind].button_pressed = _tool == kind
		_tray[kind].caption = "%d left" % left(kind)
		if kind.rarity != BoatPart.Rarity.COMMON:
			_tray[kind].caption += ", %s" % kind.rarity_word().to_lower()
		_tray[kind].disabled = left(kind) <= 0 and kind != _tool
	_canvas.settle_tray()
	for tie: Binder in _tie_tray:
		_tie_tray[tie].button_pressed = _brush.tool == tie
		_tie_tray[tie].caption = "%d left" % (tie.supply - design.used_tie(tie))
	var in_hand: bool = _picked >= 0 and _picked < design.count()
	var stands: bool = (design.kinds[_picked] if in_hand else _tool) != null and (design.kinds[_picked] if in_hand else _tool).shape == BoatPart.Shape.SAIL
	for button: UiButton in _part_buttons:
		button.disabled = (not in_hand and (_tool == null or button.text == "Put it back")) or (stands and (button.text == "Roll" or button.text == "Tip"))
		button.queue_redraw()
	_launch.disabled = design.count() == 0
	_keep.disabled = design.count() == 0 or Profile.current.hall.size() >= tuning.hall_room

	# What state it is in, in a word or two, and one line on what to do next.
	var whole: PackedInt32Array = PackedInt32Array(range(design.count()))
	var pieces: int = design.groups(whole, design.lashings).size()
	_canvas.status_ok = false
	if design.count() == 0:
		_canvas.status = "Nothing built"
	elif design.carries() < design.weight():
		_canvas.status = "Too heavy. It will sink."
	elif pieces > 1:
		_canvas.status = "Not all tied together"
	elif design.untied > 0:
		_canvas.status = "Out of string"
	else:
		_canvas.status = "It floats"
		_canvas.status_ok = true
	_canvas.stats = "%d parts, %d ties, %.1f g. Afloat it can carry %.1f g." % [
		design.count(), design.lashings.size(), design.weight() * 1000.0, design.carries() * 1000.0,
	]
	if _plan_button != null:
		var next_plan: int = (_plan_index + 1) % (PLANS.size() + 1)
		_plan_button.caption = "No plan" if next_plan == PLANS.size() else (PLANS[next_plan]["name"] as String).left(1).to_upper() + (PLANS[next_plan]["name"] as String).substr(1)
		_plan_button.disabled = design.count() > 0 and _plan_index < 0
	if _brush.tool != null:
		_canvas.hint = "Drag %s across the dots. Release to attach. Esc for cursor." % _brush.tool.display_name.to_lower()
		if design.contacts.is_empty():
			_canvas.hint = "Place two parts so they touch, then drag across their joint."
	elif not _plan.is_empty() and _held < 0:
		var wanted: String = (_plan[0][0] as BoatPart).display_name.to_lower()
		var how: String = "put %s %s there" % [Pocket.a(wanted), wanted]
		if (_plan[0][3] as int) == BoatPart.UPSIDE_DOWN and _plan[0][4] != &"":
			how = "glue %s %s on upside down. Glue shuts the air in" % [Pocket.a(wanted), wanted]
		_canvas.hint = "Step %d of %d. Click the yellow shape to %s." % [_plan_size - _plan.size() + 1, _plan_size, how]
	elif _plan_index >= 0 and _plan.is_empty() and _held < 0 and not in_hand:
		_canvas.hint = "That is %s. Press Launch to sail it, or add something of your own." % PLANS[_plan_index]["name"]
	elif not _lost.is_empty():
		_canvas.hint = "%d lost on the last run. Click a red outline to put a new one there." % _lost.size()
	elif design.loose.count(1) > 0:
		_canvas.hint = "Yellow parts are loose. Pick one up and put it down to tie it again."
	elif _held >= 0:
		_canvas.hint = "Let go to put it down. Off the mat, it goes back in your pocket."
	elif in_hand and design.is_sealed(_picked):
		_canvas.hint = "Glued shut. No water can get in, so this one cannot fill."
	elif in_hand and design.kinds[_picked].swamps and design.ways[_picked] == BoatPart.UPSIDE_DOWN:
		_canvas.hint = "Mouth down, it holds its air. Glue it onto another cap to seal it."
	elif _tool != null and in_hand:
		_canvas.hint = "Click to add another. Choose Cursor or press Esc to move parts."
	elif in_hand:
		_canvas.hint = "Drag it to move it. Turn, Roll and Tip set it down a different way."
	elif design.count() == 0 and _tool == null:
		_canvas.hint = "Pick a part at the bottom. Then click on the green mat."
	elif _tool != null and left(_tool) > 0:
		var called: String = _tool.display_name.to_lower()
		_canvas.hint = "Click on the mat to put %s %s down." % [Pocket.a(called), called]
		# Something that will not stay as it is once it is wet. Finding out how is the fun.
		if _tool.wicks or _tool.clumps or _tool.melt_rate > 0.0 or _tool.push > 0.0:
			_canvas.hint += " What will the water do to it?"
	else:
		_canvas.hint = "Drag a part to move it. Hold the right button and drag to look around."
	_canvas.queue_redraw()


## An arrow painted on the cardboard, and the word, to say which end is the front.
func _build_front_mark() -> void:
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.albedo_color = MAT_LINE
	paint.roughness = 1.0
	var stem: BoxMesh = BoxMesh.new()
	stem.size = Vector3(0.008, 0.0004, 0.03)
	stem.material = paint
	var head: PrismMesh = PrismMesh.new()
	head.size = Vector3(0.026, 0.02, 0.0004)
	head.material = paint
	var edge: float = -tuning.bench_length * 0.5
	var stem_at: MeshInstance3D = MeshInstance3D.new()
	stem_at.mesh = stem
	stem_at.position = Vector3(tuning.bench_width * 0.5 - 0.03, 0.0003, edge + 0.045)
	add_child(stem_at)
	var head_at: MeshInstance3D = MeshInstance3D.new()
	head_at.mesh = head
	head_at.transform = Transform3D(
		Basis(Vector3.RIGHT, -PI * 0.5), Vector3(tuning.bench_width * 0.5 - 0.03, 0.0003, edge + 0.022)
	)
	add_child(head_at)
	var word: Label3D = Label3D.new()
	word.text = "FRONT"
	word.font = Style.sans(700.0)
	word.font_size = 96
	word.pixel_size = 0.00011
	word.modulate = MAT_LINE
	word.outline_size = 0
	word.shaded = true
	word.transform = Transform3D(
		Basis(Vector3.RIGHT, -PI * 0.5), Vector3(tuning.bench_width * 0.5 - 0.03, 0.0004, edge + 0.07)
	)
	add_child(word)


func _build_tray() -> void:
	_layer = CanvasLayer.new()
	add_child(_layer)
	_canvas = BenchCanvas.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_canvas)
	_brush = JoinBrush.new()
	_brush.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brush.visible = false
	_canvas.add_child(_brush)
	_twine = tuning.binder(&"butcher_twine")
	_cursor = _big("Cursor")
	_cursor.toggle_mode = true
	_cursor.tint = 3
	_cursor.caption = "Esc"
	_cursor.picture = func(canvas: CanvasItem, box: Rect2, _ink: Color) -> void:
		canvas.draw_texture_rect(PointerInput.CURSOR, box, false)
	_cursor.pressed.connect(_select)
	_canvas.add_part(&"cursor", _cursor)

	var club: UiButton = UiButton.new("← Club")
	club.pressed.connect(func() -> void:
		_select()
		club_requested.emit()
	)
	_canvas.add_part(&"club", club)

	# Left: the turntable, and the part in hand.
	var turn_left: UiButton = _big("Left")
	turn_left.pressed.connect(_turn_view.bind(-1.0))
	_canvas.add_part(&"look_left", turn_left)
	var turn_right: UiButton = _big("Right")
	turn_right.pressed.connect(_turn_view.bind(1.0))
	_canvas.add_part(&"look_right", turn_right)
	_side = _big("From the side")
	_side.toggle_mode = true
	_side.tint = 3
	_side.pressed.connect(_toggle_side)
	_canvas.add_part(&"look_side", _side)
	var turn_it: UiButton = _big("Turn")
	turn_it.pressed.connect(_turn_part.bind(1.0))
	_canvas.add_part(&"part_turn", turn_it)
	var roll_it: UiButton = _big("Roll")
	roll_it.pressed.connect(_tip_part.bind(Vector3.BACK))
	_canvas.add_part(&"part_roll", roll_it)
	var tip_it: UiButton = _big("Tip")
	tip_it.pressed.connect(_tip_part.bind(Vector3.RIGHT))
	_canvas.add_part(&"part_tip", tip_it)
	var put_back: UiButton = _big("Put it back")
	put_back.pressed.connect(_put_back)
	_canvas.add_part(&"part_away", put_back)
	_part_buttons = [turn_it, roll_it, tip_it, put_back]

	# Right: launch, what to tie with, and the rest.
	_launch = UiButton.new("Launch", true)
	_launch.tall = Style.CONTROL_HEIGHT * 1.5
	_launch.font_size = Style.T_PANEL
	_launch.tint = 2
	_launch.pressed.connect(request_launch)
	_canvas.add_part(&"launch", _launch)
	_keep = _big("Keep it")
	_keep.tint = 4
	_keep.pressed.connect(_ask_keep)
	_canvas.add_part(&"keep", _keep)
	_name_sheet = NameSheet.new()
	_layer.add_child(_name_sheet)
	_name_sheet.named.connect(_keep_boat)
	var tie_index: int = 0
	for id: StringName in tuning.binders:
		var tie: Binder = tuning.binders[id]
		var pick: UiButton = UiButton.new(tie.display_name)
		pick.toggle_mode = true
		pick.picture = JoinBrush.draw_icon.bind(tie)
		pick.font_size = Style.T_CAPTION
		pick.tint = 4
		pick.tall = Style.BUTTON_HEIGHT * 1.15
		pick.pressed.connect(_pick_tie.bind(tie))
		_canvas.add_part(StringName("tie_%d" % tie_index), pick)
		_tie_tray[tie] = pick
		tie_index += 1
	_canvas.ties = tie_index
	_book_button = _big("Origami book")
	_book_button.pressed.connect(func() -> void:
		_select()
		paper_boat_requested.emit()
	)
	_canvas.add_part(&"paper", _book_button)
	var sweep: UiButton = _big("Start again")
	sweep.pressed.connect(_clear)
	_canvas.add_part(&"clear", sweep)
	_plan_button = _big("Show me")
	_plan_button.tint = 3
	_plan_button.caption = "A raft"
	_plan_button.pressed.connect(func() -> void: show_plan(_plan_index + 1))
	_canvas.add_part(&"plan", _plan_button)
	# For when there are more kinds of part than the tray shows at once.
	var more_parts: UiButton = UiButton.new("More parts")
	more_parts.tall = Style.CONTROL_HEIGHT * TRAY_TALL
	more_parts.font_size = Style.T_BODY
	more_parts.tint = 3
	more_parts.caption = "1 of 2"
	more_parts.pressed.connect(func() -> void:
		_canvas.tray_page += 1
		_canvas.lay_out()
	)
	_canvas.add_child(more_parts)
	_canvas.pager = more_parts


## The pictures along the bottom: one for each kind of part the kid has,
## and a blank for each kind not found yet.
func _fill_tray() -> void:
	for pick: UiButton in _tray_row:
		pick.queue_free()
	_tray_row.clear()
	_tray.clear()
	var hidden: int = 0
	if _tool != null and not Pocket.has(_tool):
		_tool = null
	for id: StringName in tuning.parts:
		var kind: BoatPart = tuning.parts[id]
		var pick: UiButton = UiButton.new(kind.display_name)
		pick.tall = Style.CONTROL_HEIGHT * TRAY_TALL
		pick.font_size = Style.T_BODY
		pick.tint = 1
		if Pocket.has(kind):
			pick.toggle_mode = true
			pick.picture = _draw_part.bind(kind)
			pick.pressed.connect(_pick.bind(kind))
			_tray[kind] = pick
			pick.button_pressed = kind == _tool
		else:
			# Kinds not won or found yet share one button at the end.
			pick.free()
			hidden += 1
			continue
		_canvas.add_child(pick)
		_tray_row.append(pick)
	if hidden > 0:
		var more: UiButton = UiButton.new("%d more to find" % hidden)
		more.tall = Style.CONTROL_HEIGHT * TRAY_TALL
		more.font_size = Style.T_BODY
		more.caption = "Win them or spot them in the gutters"
		more.disabled = true
		_canvas.add_child(more)
		_tray_row.append(more)
	_canvas.tray = _tray_row
	_canvas.lay_out()


## The picture of a kind of part on its button: the part itself, as it
## looks on the mat. Greyed when there are none left.
func _draw_part(canvas: CanvasItem, box: Rect2, ink: Color, kind: BoatPart) -> void:
	var bigger: Rect2 = box.grow(box.size.x * 0.22)
	canvas.draw_texture_rect(PartIcons.of(kind), bigger, false, Color(1.0, 1.0, 1.0, 0.35 if ink == Style.muted() else 1.0))


func _pick(kind: BoatPart) -> void:
	_select(null if kind == _tool else kind)


func _pick_tie(tie: Binder) -> void:
	_select(null, null if tie == _brush.tool else tie)


func _select(kind: BoatPart = null, tie: Binder = null) -> void:
	_orbiting = false
	_held = -1
	_brush.select(tie, design)
	if pointer.is_down:
		pointer.feed_release(pointer.screen_position)
	_canvas.cheer("", 0.0)
	_tool = kind
	if kind != null and _view_tilt > EDIT_LIMIT:
		_view_tilt_to = 0.0
		_update_side()
	_tool_turn = 0.0
	_tool_way = 0
	_picked = -1
	_refresh()


## Asks what the boat on the mat is called, to float it in the hall of fame.
func _ask_keep() -> void:
	if design.count() == 0:
		return
	_select()
	var taken: PackedStringArray = _kept_names()
	var offered: String = design.name if not design.name.is_empty() else BoatNames.make(taken)
	_name_sheet.ask(
		"Name your boat", "It will float in the hall of fame. You can sail it again from there.", offered, "Keep it", offered,
		BoatNames.make.bind(taken),
	)


## Floats the boat on the mat in the hall of fame under this name. The
## parts in it that are kept for good go with it, out of the pocket.
func _keep_boat(called: String) -> void:
	var kept: BoatDesign = design.copy()
	kept.name = BoatNames.unlike(called, _kept_names())
	for kind: BoatPart in kept.kinds:
		if not kind.is_daily():
			Pocket.lose(kind)
	Profile.current.hall.append(kept.to_data(tuning))
	design.clear()
	_lost.clear()
	_picked = -1
	_refresh()
	_canvas.cheer("%s is in the hall of fame. Visit it from the club." % kept.name)
	boat_kept.emit()


func _kept_names() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for boat: Dictionary in Profile.current.hall:
		names.append(str(boat.get("name", "")))
	return names


func _clear() -> void:
	design.clear()
	_lost.clear()
	_plan.clear()
	_plan_index = -1
	_select()


## Lays a plan out on the mat for the kid to copy: a shape for every part,
## to be clicked in order. Clears the mat first. Past the last plan, it
## puts the plans away.
func show_plan(index: int) -> void:
	_clear()
	if index < 0 or index >= PLANS.size():
		return
	_plan_index = index
	# Glue is precious: only the steps that ask for it use it.
	for step: Array in PLANS[index]["parts"]:
		var kind: BoatPart = tuning.part(step[0])
		if kind != null and left(kind) - _planned(kind) > 0:
			_plan.append([kind, step[1], step[2], step[3] if step.size() > 3 else 0, step[4] if step.size() > 4 else &""])
	_plan_size = _plan.size()
	_refresh()


## A plan can ask for glue without putting a glue bottle in the player's hand.
func _plan_tie(step: Array) -> Binder:
	var asked: Binder = tuning.binder(step[4])
	return asked if asked != null and design.used_tie(asked) < asked.supply else _twine


## How many of a kind the plan on the mat still asks for.
func _planned(kind: BoatPart) -> int:
	var count: int = 0
	for step: Array in _plan:
		if step[0] == kind:
			count += 1
	return count


## The flat shape of one part of a plan, lying on the mat with its number on it.
func _plan_shape(step: Array, number: int, is_next: bool) -> Node3D:
	var kind: BoatPart = step[0]
	var spot: Vector2 = step[1]
	var outline: PackedVector2Array = kind.outline(0.0012 if is_next else 0.0, step[3])
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = PLAN_NEXT if is_next else PLAN_TINT
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The next shape shows through whatever is already down, so it is never lost under the pile.
	paint.no_depth_test = is_next
	paint.render_priority = 2 if is_next else 0
	var flat: SurfaceTool = SurfaceTool.new()
	flat.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: int in range(1, outline.size() - 1):
		for point: Vector2 in [outline[0], outline[corner], outline[corner + 1]]:
			flat.add_vertex(Vector3(point.x, 0.0, -point.y))
	flat.set_material(paint)
	var shape: MeshInstance3D = MeshInstance3D.new()
	shape.mesh = flat.commit()
	shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Later steps lie a hair lower, so the next one is always on top.
	var root: Node3D = Node3D.new()
	root.transform = Transform3D(Basis(Vector3.UP, -(step[2] as float)), Vector3(spot.x, 0.0006 + (0.0006 if is_next else 0.0), -spot.y))
	root.add_child(shape)
	if is_next:
		var word: Label3D = Label3D.new()
		word.text = str(number)
		word.font = Style.sans(700.0)
		word.font_size = 96
		word.pixel_size = 0.00013
		word.modulate = Color(0.1, 0.1, 0.1)
		word.outline_size = 0
		word.no_depth_test = true
		word.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		word.position = Vector3(0.0, 0.012, 0.0)
		root.add_child(word)
	return root


func _big(words: String) -> UiButton:
	var button: UiButton = UiButton.new(words)
	button.tall = Style.BUTTON_HEIGHT * 1.25
	return button


## Everything flat on the bench's screen that is not a button: the sheets
## the buttons sit on, the labels, the heading, how the boat stands and
## what to do next. It also places the buttons.
class BenchCanvas:
	extends Control

	const MARGIN: float = 22.0 * Style.U
	const SIDE_WIDE: float = 215.0 * Style.U
	const TOP_HIGH: float = 62.0 * Style.U
	const ROW_GAP: float = 10.0 * Style.U

	## A word or two on how the boat stands, and whether that is good.
	var status: String = ""
	var status_ok: bool = false
	var stats: String = ""
	var hint: String = ""
	var where: String = ""
	var ties: int = 0
	var tray: Array[UiButton] = []
	## How many rows of the tray show at once, which page of them, and the button that turns the page.
	const TRAY_ROWS: int = 2
	var tray_page: int = 0
	var pager: UiButton = null
	var _laid_for: String = ""
	var _laid_size: Vector2 = Vector2.ZERO
	## How much shorter than full size the buttons on the side sheets are, to fit above the tray.
	var _squash: float = 1.0
	var _full_tall: Dictionary[StringName, float] = {}

	var _parts: Dictionary[StringName, UiButton] = {}
	var _blocks: Array[Control] = []
	var _left: Rect2 = Rect2()
	var _right: Rect2 = Rect2()
	var _bottom: Rect2 = Rect2()
	var _labels: Dictionary[String, Vector2] = {}
	var _cheer: String = ""
	var _cheer_left: float = 0.0

	func _ready() -> void:
		add_to_group(Style.STYLED)
		resized.connect(lay_out)
		for index: int in 3:
			var block: Control = Control.new()
			block.mouse_filter = Control.MOUSE_FILTER_STOP
			add_child(block)
			move_child(block, 0)
			_blocks.append(block)

	func restyle() -> void:
		queue_redraw()

	func add_part(id: StringName, button: UiButton) -> void:
		_parts[id] = button
		add_child(button)

	## Says something good for a few seconds.
	func cheer(words: String, seconds: float = 6.0) -> void:
		_cheer = words
		_cheer_left = seconds
		queue_redraw()

	func _process(delta: float) -> void:
		if _cheer_left > 0.0:
			_cheer_left -= delta
			if _cheer_left <= 0.0:
				_cheer = ""
				queue_redraw()

	## The part of the screen the trays leave for the cardboard.
	func room() -> Rect2:
		var top: float = MARGIN + TOP_HIGH + Style.GRID_GAP
		var bottom: float = _bottom.position.y - 70.0 * Style.U
		return Rect2(
			_left.end.x + Style.GRID_GAP, top, _right.position.x - _left.end.x - Style.GRID_GAP * 2.0, bottom - top
		)

	## Places every button, and works out where the sheets and labels go.
	## The words on the tray, to tell when they have changed and it needs laying out again.
	func _tray_words() -> String:
		var words: String = ""
		for pick: UiButton in tray:
			words += pick.text + pick.caption + "|"
		return words

	## Lays the tray out again if what is written on it has changed size.
	func settle_tray() -> void:
		if _tray_words() != _laid_for:
			lay_out()

	func lay_out() -> void:
		if _parts.is_empty() or size.x <= 0.0:
			return
		if _tray_words() != _laid_for or size != _laid_size:
			# Start from full sized buttons whenever what has to fit has changed.
			_squash = 1.0
		_laid_size = size
		_laid_for = _tray_words()
		for id: StringName in _parts:
			if not _full_tall.has(id):
				_full_tall[id] = _parts[id].tall
			_parts[id].tall = (_full_tall[id] as float) * (1.0 if id == &"club" else _squash)
			_parts[id].update_minimum_size()
		var pad: float = Style.SHEET_PAD
		var label_high: float = Style.T_LABEL * 1.6
		_labels.clear()
		# The tray along the bottom.
		# The parts wrap onto a second row once there are too many kinds for one.
		# More kinds than two rows hold go onto further pages, turned with the button at the end.
		var tray_wide: float = size.x - MARGIN * 2.0
		var rows: Array[Array] = _wrap(tray_wide - pad * 2.0, 0.0)
		var paged: bool = rows.size() > TRAY_ROWS and pager != null
		if paged:
			pager.size = pager.get_combined_minimum_size()
			rows = _wrap(tray_wide - pad * 2.0, pager.size.x + Style.CHIP_GAP)
		@warning_ignore("integer_division")
		var pages: int = maxi((rows.size() + TRAY_ROWS - 1) / TRAY_ROWS, 1)
		tray_page = tray_page % pages if paged else 0
		var shown: int = mini(rows.size(), TRAY_ROWS)
		var row_high: float = Style.CONTROL_HEIGHT * TRAY_TALL
		var tray_high: float = row_high * float(shown) + Style.CHIP_GAP * float(shown - 1) + pad * 2.0
		_bottom = Rect2(MARGIN, size.y - MARGIN - tray_high, tray_wide, tray_high)
		for pick: UiButton in tray:
			pick.visible = false
		for line: int in shown:
			var row: int = tray_page * TRAY_ROWS + line
			if row >= rows.size():
				break
			var last: bool = paged and line == TRAY_ROWS - 1
			var room: float = tray_wide - (pager.size.x + Style.CHIP_GAP if last else 0.0)
			var row_wide: float = -Style.CHIP_GAP
			for pick: UiButton in rows[row]:
				row_wide += pick.size.x + Style.CHIP_GAP
			var pen: float = _bottom.position.x + maxf((room - row_wide) * 0.5, pad)
			for pick: UiButton in rows[row]:
				pick.visible = true
				pick.position = Vector2(pen, _bottom.position.y + pad + float(line) * (row_high + Style.CHIP_GAP))
				pen += pick.size.x + Style.CHIP_GAP
		if pager != null:
			pager.visible = paged
			pager.caption = "%d of %d" % [tray_page + 1, pages]
			pager.position = Vector2(
				_bottom.end.x - pad - pager.size.x, _bottom.position.y + pad + float(TRAY_ROWS - 1) * (row_high + Style.CHIP_GAP)
			)
		# The top bar.
		var club: UiButton = _parts[&"club"]
		club.size = club.get_combined_minimum_size()
		club.position = Vector2(MARGIN, MARGIN + (TOP_HIGH - club.size.y) * 0.5)
		# The left sheet: the turntable and the part in hand.
		var top: float = MARGIN + TOP_HIGH + Style.GRID_GAP
		var inner: float = SIDE_WIDE - pad * 2.0
		var at: Vector2 = Vector2(MARGIN + pad, top + pad)
		_labels["View · Right-drag"] = at
		at.y += label_high
		at = _row(at, inner, [&"look_left", &"look_right"])
		at = _stack(at, inner, [&"look_side"])
		at.y += ROW_GAP
		_labels["This part"] = at
		at.y += label_high
		at = _row(at, inner, [&"part_turn", &"part_roll", &"part_tip"])
		at = _stack(at, inner, [&"part_away", &"cursor"])
		at.y += ROW_GAP
		_labels["Whole boat"] = at
		at.y += label_high
		at = _stack(at, inner, [&"plan", &"clear"])
		_left = Rect2(MARGIN, top, SIDE_WIDE, at.y - top + pad - ROW_GAP * _squash)
		# The right sheet: launch, what to tie with, and the rest.
		var right: float = size.x - MARGIN - SIDE_WIDE
		at = Vector2(right + pad, top + pad)
		at = _stack(at, inner, [&"launch", &"keep"])
		at.y += ROW_GAP
		_labels["Drag to attach"] = at
		at.y += label_high
		var tie_ids: Array[StringName] = []
		for index: int in ties:
			tie_ids.append(StringName("tie_%d" % index))
		at = _stack(at, inner, tie_ids)
		at.y += ROW_GAP
		at = _stack(at, inner, [&"paper"])
		_right = Rect2(right, top, SIDE_WIDE, at.y - top + pad - ROW_GAP * _squash)
		# Neither sheet may reach down onto the tray. If one would, every
		# button on the sheets is made a little shorter and they are laid out again.
		var floor: float = _bottom.position.y - Style.GRID_GAP
		var deepest: float = maxf(_left.end.y, _right.end.y)
		if deepest > floor and _squash > 0.62:
			_squash = maxf(_squash * (floor - top) / (deepest - top) - 0.01, 0.62)
			lay_out()
			return
		var sheets: Array[Rect2] = [_left, _right, _bottom]
		for index: int in _blocks.size():
			_blocks[index].position = sheets[index].position
			_blocks[index].size = sheets[index].size
		queue_redraw()

	## The tray's buttons in rows no wider than [param wide]. The last row of
	## each page is shorter by [param reserve], for the button that turns the page.
	func _wrap(wide: float, reserve: float) -> Array[Array]:
		var rows: Array[Array] = [[]]
		var used: float = 0.0
		for pick: UiButton in tray:
			pick.size = pick.get_combined_minimum_size()
			var room: float = wide - (reserve if rows.size() % TRAY_ROWS == 0 else 0.0)
			if used + pick.size.x > room and not rows[-1].is_empty():
				rows.append([])
				used = 0.0
			rows[-1].append(pick)
			used += pick.size.x + Style.CHIP_GAP
		return rows

	## Puts buttons side by side in one row, sharing the width, and says where the next thing goes.
	func _row(from: Vector2, wide: float, ids: Array) -> Vector2:
		var gap: float = Style.CHIP_GAP * 0.6
		var each: float = (wide - gap * float(ids.size() - 1)) / float(ids.size())
		var high: float = 0.0
		for place: int in ids.size():
			var button: UiButton = _parts[ids[place]]
			button.custom_minimum_size.x = 0.0
			button.narrow = true
			button.update_minimum_size()
			button.size = Vector2(each, button.get_combined_minimum_size().y)
			button.position = from + Vector2(float(place) * (each + gap), 0.0)
			high = button.size.y
		return from + Vector2(0.0, high + ROW_GAP * _squash)

	## Puts buttons one under the next, each the full width, and says where the next thing goes.
	func _stack(from: Vector2, wide: float, ids: Array) -> Vector2:
		var at: Vector2 = from
		for id: StringName in ids:
			var button: UiButton = _parts[id]
			button.size = Vector2(wide, button.get_combined_minimum_size().y)
			button.position = at
			at.y += button.size.y + ROW_GAP * _squash
		return at

	func _draw() -> void:
		for sheet: Rect2 in [_left, _right, _bottom]:
			Style.draw_box(self, sheet, Style.paper(), Style.RADIUS_SHEET, Style.ink(), Style.STROKE)
		for words: String in _labels:
			Style.draw_label(self, _labels[words] + Vector2(0.0, Style.T_LABEL), words, Style.muted())
		# The heading, on a pastel block of its own so it reads over the street.
		var club: UiButton = _parts[&"club"]
		var title: Font = Style.display(27.0)
		var heading: String = "Build your boat"
		var heading_wide: float = title.get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_PANEL).x
		var caption: Font = Style.sans(600.0)
		var status_wide: float = caption.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x
		var block: Rect2 = Rect2(
			club.position.x + club.size.x + Style.GRID_GAP, MARGIN,
			heading_wide + status_wide + Style.T_CAPTION * 3.2 + Style.SHEET_PAD * 2.6, TOP_HIGH,
		)
		Style.draw_box(self, block, Style.pale(1), TOP_HIGH * 0.5)
		var pen: Vector2 = block.position + Vector2(Style.SHEET_PAD * 1.2, TOP_HIGH * 0.5 + Style.T_PANEL * 0.33)
		draw_string(title, pen, heading, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_PANEL, Style.INK_ON_PASTEL)
		# How it stands: a tag with a mark and a word.
		var tag: Rect2 = Rect2(
			pen.x + heading_wide + Style.SHEET_PAD * 0.7, block.position.y + (TOP_HIGH - Style.T_CAPTION * 1.9) * 0.5,
			status_wide + Style.T_CAPTION * 2.4, Style.T_CAPTION * 1.9,
		)
		Style.draw_box(self, tag, Style.OK_SOFT if status_ok else Style.WAIT_SOFT, Style.RADIUS_TAG)
		var mark: Vector2 = tag.position + Vector2(Style.T_CAPTION * 0.8, tag.size.y * 0.5)
		var reach: float = Style.T_CAPTION * 0.3
		if status_ok:
			draw_circle(mark, reach, Style.OK_TEXT)
		else:
			draw_colored_polygon(PackedVector2Array([
				mark + Vector2(0.0, -reach * 1.2), mark + Vector2(reach * 1.2, 0.0), mark + Vector2(0.0, reach * 1.2),
				mark + Vector2(-reach * 1.2, 0.0),
			]), Style.WAIT_TEXT)
		draw_string(
			caption, tag.position + Vector2(Style.T_CAPTION * 1.5, tag.size.y * 0.5 + Style.T_CAPTION * 0.36), status,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION, Style.OK_TEXT if status_ok else Style.WAIT_TEXT,
		)
		# Which gutter, and the numbers, at the right of the top bar.
		_right_text(where, MARGIN + TOP_HIGH * 0.5 - Style.T_CAPTION * 0.5, true)
		_right_text(stats, MARGIN + TOP_HIGH * 0.5 + Style.T_CAPTION * 1.15, false)
		# What to do next, over the tray.
		var say: String = _cheer if not _cheer.is_empty() else hint
		if not say.is_empty():
			_bubble(say, _bottom.position.y - 58.0 * Style.U - Style.GRID_GAP * 0.6, 1 if not _cheer.is_empty() else 3)

	## A line of text on a paper tag, ending at the right margin.
	func _right_text(words: String, middle: float, strong: bool) -> void:
		if words.is_empty():
			return
		var font: Font = Style.sans(600.0 if strong else 400.0)
		var wide: float = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x
		var box: Rect2 = Rect2(
			size.x - MARGIN - wide - Style.T_CAPTION * 1.2, middle - Style.T_CAPTION * 0.75, wide + Style.T_CAPTION * 1.2,
			Style.T_CAPTION * 1.5,
		)
		Style.draw_box(self, box, Style.paper(), Style.RADIUS_TAG)
		draw_string(
			font, box.position + Vector2(Style.T_CAPTION * 0.6, Style.T_CAPTION * 1.1), words, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			Style.T_CAPTION, Style.ink() if strong else Style.muted(),
		)

	## A pastel pill with a sentence in it, floating over the cardboard.
	func _bubble(words: String, top: float, tint: int) -> void:
		var font: Font = Style.sans(600.0)
		var wide: float = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_LEDE).x
		var high: float = 58.0 * Style.U
		var box: Rect2 = Rect2((size.x - wide) * 0.5 - high * 0.5, top, wide + high, high)
		Style.draw_box(self, Rect2(box.position + Style.SHADOW_LIFT, box.size), Style.ink(), high * 0.5)
		Style.draw_box(self, box, Style.pale(tint), high * 0.5)
		draw_string(
			font, box.position + Vector2(high * 0.5, high * 0.5 + Style.T_LEDE * 0.35), words, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			Style.T_LEDE, Style.INK_ON_PASTEL,
		)
