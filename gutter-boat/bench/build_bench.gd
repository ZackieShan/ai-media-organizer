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
## The cardboard sits on a turntable: the Look buttons and the arrow keys
## turn it, and it can be seen from above or from the side. An arrow on
## the cardboard marks the front of the boat.
##
## After a run it shows what came back: parts that were lost are faint red
## outlines to click and replace, and parts whose lashings were knocked
## loose are marked until they are picked up and set down again.

## The kid wants to launch what is on the bench.
signal launch_requested(design: BoatDesign)
## The kid would rather fold a paper boat.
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

@export var tuning: Tuning
@export var street: Street
@export var pointer: PointerInput

## What is on the bench.
## How tall a button in the tray is, against a plain control.
const TRAY_TALL: float = 1.25

var design: BoatDesign = BoatDesign.new()
## Parts lost for good today, by kind. They are gone from the pocket.
var spent: Dictionary[BoatPart, int] = {}

## Parts lost on the last run and not yet replaced: [kind, spot, turn] each.
var _lost: Array[Array] = []
var _is_open: bool = false
var _tool: BoatPart = null
var _tool_turn: float = 0.0
## What parts set down or picked up are tied on with.
var _tie: Binder = null
var _tie_tray: Dictionary[Binder, UiButton] = {}
var _held: int = -1
## The part in hand: the one the Turn buttons turn.
var _picked: int = -1
var _grab: Vector2 = Vector2.ZERO
var _moved: bool = false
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
	var at: Vector3 = street.to_world(tuning.launch_distance, -0.5, street.profile_height(-0.5) + 0.014)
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
	add_child(_parts)

	_camera = Camera3D.new()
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
	_is_open = false
	_name_sheet.visible = false
	visible = false
	_layer.visible = false
	_camera.current = false


## Says which gutter the boat is being built for.
func show_gutter(gutter: Gutter, index: int, open_count: int) -> void:
	if gutter == null:
		_canvas.where = ""
	else:
		_canvas.where = "Gutter %d of %d: %s" % [index + 1, open_count, gutter.display_name]
		if index >= open_count:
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


func _unhandled_input(event: InputEvent) -> void:
	if _name_sheet.visible:
		return
	if not _is_open:
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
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
		KEY_LEFT:
			_turn_view(-1.0)
		KEY_RIGHT:
			_turn_view(1.0)
		KEY_DELETE, KEY_BACKSPACE:
			if not key.echo:
				_put_back()


## Where on the cardboard a point on the screen is, in the design's own measure.
func _spot_under(screen_position: Vector2) -> Vector2:
	var from: Vector3 = _camera.project_ray_origin(screen_position)
	var toward: Vector3 = _camera.project_ray_normal(screen_position)
	var hit: Variant = Plane(global_basis.y, global_position).intersects_ray(from, toward)
	if hit == null:
		return Vector2(INF, INF)
	var local: Vector3 = to_local(hit as Vector3)
	return Vector2(local.x, -local.z)


func _on_cardboard(spot: Vector2) -> bool:
	return absf(spot.x) <= tuning.bench_width * 0.5 and absf(spot.y) <= tuning.bench_length * 0.5


func _snapped(spot: Vector2) -> Vector2:
	return spot.snappedf(tuning.bench_snap)


func _on_pointer_pressed(screen_position: Vector2) -> void:
	if not _is_open or _name_sheet.visible:
		return
	var spot: Vector2 = _spot_under(screen_position)
	_held = -1
	# A lost part's outline: put a new one there.
	for index: int in _lost.size():
		var kind: BoatPart = _lost[index][0]
		var outline: PackedVector2Array = kind.outline(0.003)
		var place: Transform2D = Transform2D(-(_lost[index][2] as float), _lost[index][1] as Vector2)
		if Geometry2D.is_point_in_polygon(place.affine_inverse() * spot, outline):
			if left(kind) > 0:
				_picked = design.add(kind, _lost[index][1], _lost[index][2], _tie)
				_lost.remove_at(index)
				_refresh()
			return
	var under: int = design.part_at(spot)
	if under >= 0:
		_grab = design.spots[under] - spot
		_held = design.bring_to_top(under, _tie)
		_picked = _held
		_moved = false
	elif _tool != null and _on_cardboard(spot) and left(_tool) > 0:
		_grab = Vector2.ZERO
		_held = design.add(_tool, _snapped(spot), _tool_turn, _tie)
		_picked = _held
		_moved = true
	else:
		_picked = -1
	_refresh()


func _on_pointer_dragged(screen_position: Vector2, _movement: Vector2) -> void:
	if not _is_open or _held < 0:
		return
	var spot: Vector2 = _snapped(_spot_under(screen_position) + _grab)
	if spot.is_finite() and spot != design.spots[_held]:
		design.spots[_held] = spot
		design.settle()
		_moved = true
		_refresh()


func _on_pointer_released(_screen_position: Vector2) -> void:
	if not _is_open or _held < 0:
		return
	if not _on_cardboard(design.spots[_held]):
		# Dragged off the cardboard: back in the pocket.
		design.remove(_held)
		_picked = -1
	_held = -1
	_refresh()


## Turns the part in hand one step, or the next part to be put down if none is.
func _turn_part(steps: float) -> void:
	var by: float = deg_to_rad(tuning.bench_turn) * steps
	if _picked >= 0 and _picked < design.count():
		design.turns[_picked] = fposmod(design.turns[_picked] + by, PI)
		design.settle()
		if design.kinds[_picked] == _tool:
			_tool_turn = design.turns[_picked]
		_refresh()
	else:
		_tool_turn = fposmod(_tool_turn + by, PI)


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
	var lean: Vector3 = round_about * Vector3(0.0, cos(_view_tilt), sin(_view_tilt))
	var up: Vector3 = round_about * Vector3.FORWARD
	_camera.transform = Transform3D(Basis.looking_at(-lean, up), lean * _distance)
	# The room is not in the middle of the screen: shift the picture to it.
	var per_pixel: float = span / screen.y
	_camera.h_offset = (screen.x * 0.5 - room.get_center().x) * per_pixel
	_camera.v_offset = (room.get_center().y - screen.y * 0.5) * per_pixel


## A ghost of the part about to be put down, under the pointer.
func _move_ghost() -> void:
	var spot: Vector2 = _spot_under(pointer.screen_position)
	var wanted: bool = (
		_tool != null and _held < 0 and not pointer.is_down and spot.is_finite() and _on_cardboard(spot)
		and left(_tool) > 0 and design.part_at(spot) < 0 and _canvas.room().has_point(pointer.screen_position)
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
	_ghost.visible = true
	_ghost.transform = Transform3D(Basis(Vector3.UP, -_tool_turn), Vector3(at.x, _tool.height * 0.5 + 0.002, -at.y))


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
		ghost.transform = Transform3D(Basis(Vector3.UP, -(gone[2] as float)), Vector3(spot.x, 0.001, -spot.y))
		ghost.scale = Vector3(1.0, 0.08, 1.0)
		PartLook.tint(ghost, LOST_TINT, 0.9)
		_parts.add_child(ghost)

	for kind: BoatPart in _tray:
		_tray[kind].caption = "%d left" % left(kind)
		if kind.rarity != BoatPart.Rarity.COMMON:
			_tray[kind].caption += ", %s" % kind.rarity_word().to_lower()
		_tray[kind].disabled = left(kind) <= 0 and kind != _tool
	_canvas.settle_tray()
	for tie: Binder in _tie_tray:
		_tie_tray[tie].caption = "%d left" % (tie.supply - design.used_tie(tie))
	var in_hand: bool = _picked >= 0 and _picked < design.count()
	for button: UiButton in _part_buttons:
		button.disabled = not in_hand and button.text == "Put it back"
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
	if not _lost.is_empty():
		_canvas.hint = "%d lost on the last run. Click a red outline to put a new one there." % _lost.size()
	elif design.loose.count(1) > 0:
		_canvas.hint = "Yellow parts are loose. Pick one up and put it down to tie it again."
	elif _held >= 0:
		_canvas.hint = "Let go to put it down. Off the mat, it goes back in your pocket."
	elif in_hand:
		_canvas.hint = "Drag it to move it. Turn it with the Turn buttons or the mouse wheel."
	elif design.count() == 0:
		_canvas.hint = "Pick a part at the bottom. Then click on the green mat."
	elif _tool != null and left(_tool) > 0:
		_canvas.hint = "Click on the mat to put a %s down." % _tool.display_name.to_lower()
		# Something that will not stay as it is once it is wet. Finding out how is the fun.
		if _tool.wicks or _tool.clumps or _tool.melt_rate > 0.0 or _tool.push > 0.0:
			_canvas.hint += " What will the water do to it?"
	else:
		_canvas.hint = "Pick a part at the bottom."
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

	var club: UiButton = UiButton.new("← Club")
	club.pressed.connect(func() -> void: club_requested.emit())
	_canvas.add_part(&"club", club)

	# Left: the turntable, and the part in hand.
	var turn_left: UiButton = _big("Turn left")
	turn_left.pressed.connect(_turn_view.bind(-1.0))
	_canvas.add_part(&"look_left", turn_left)
	var turn_right: UiButton = _big("Turn right")
	turn_right.pressed.connect(_turn_view.bind(1.0))
	_canvas.add_part(&"look_right", turn_right)
	_side = _big("From the side")
	_side.toggle_mode = true
	_side.tint = 3
	_side.pressed.connect(_toggle_side)
	_canvas.add_part(&"look_side", _side)
	var turn_it: UiButton = _big("Turn it")
	turn_it.pressed.connect(_turn_part.bind(1.0))
	_canvas.add_part(&"part_turn", turn_it)
	var turn_back: UiButton = _big("Turn it back")
	turn_back.pressed.connect(_turn_part.bind(-1.0))
	_canvas.add_part(&"part_back", turn_back)
	var put_back: UiButton = _big("Put it back")
	put_back.pressed.connect(_put_back)
	_canvas.add_part(&"part_away", put_back)
	_part_buttons = [turn_it, turn_back, put_back]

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
	var tie_group: ButtonGroup = ButtonGroup.new()
	var tie_index: int = 0
	for id: StringName in tuning.binders:
		var tie: Binder = tuning.binders[id]
		var pick: UiButton = UiButton.new(tie.display_name)
		pick.toggle_mode = true
		pick.button_group = tie_group
		pick.tint = 4
		pick.tall = Style.BUTTON_HEIGHT * 1.15
		pick.pressed.connect(func() -> void: _tie = tie)
		_canvas.add_part(StringName("tie_%d" % tie_index), pick)
		_tie_tray[tie] = pick
		if _tie == null:
			_tie = tie
			pick.button_pressed = true
		tie_index += 1
	_canvas.ties = tie_index
	var paper: UiButton = _big("Paper boat")
	paper.pressed.connect(func() -> void: paper_boat_requested.emit())
	_canvas.add_part(&"paper", paper)
	var sweep: UiButton = _big("Start again")
	sweep.pressed.connect(_clear)
	_canvas.add_part(&"clear", sweep)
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
	var group: ButtonGroup = ButtonGroup.new()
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
			pick.button_group = group
			pick.picture = _draw_part.bind(kind)
			pick.pressed.connect(_pick.bind(kind))
			_tray[kind] = pick
			if _tool == null:
				_tool = kind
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


## A flat picture of a kind of part, for its button: its shape seen from
## above, or from the side for a sail.
func _draw_part(canvas: CanvasItem, box: Rect2, ink: Color, kind: BoatPart) -> void:
	var middle: Vector2 = box.get_center()
	var reach: float = box.size.x * 0.5
	match kind.shape:
		BoatPart.Shape.CAP:
			canvas.draw_circle(middle, reach * 0.8, ink)
			canvas.draw_circle(middle, reach * 0.5, Style.paper() if ink != Style.muted() else Style.line())
		BoatPart.Shape.SAIL:
			canvas.draw_line(middle + Vector2(-reach * 0.3, reach * 0.9), middle + Vector2(-reach * 0.3, -reach * 0.9), ink, reach * 0.16)
			canvas.draw_colored_polygon(PackedVector2Array([
				middle + Vector2(-reach * 0.15, -reach * 0.85), middle + Vector2(reach * 0.85, reach * 0.45),
				middle + Vector2(-reach * 0.15, reach * 0.45),
			]), ink)
		_:
			# Something long, lying down: as thick for its length as it is, but never a hair.
			var thick: float = clampf(kind.width / kind.length, 0.09, 0.62) * reach * 2.0
			var long: float = reach * (1.9 if kind.length > 0.06 else 1.3)
			Style.draw_box(canvas, Rect2(middle - Vector2(long, thick) * 0.5, Vector2(long, thick)), ink, thick * 0.5)


func _pick(kind: BoatPart) -> void:
	_tool = kind
	_tool_turn = 0.0
	_picked = -1
	_refresh()


## Asks what the boat on the mat is called, to float it in the hall of fame.
func _ask_keep() -> void:
	if design.count() == 0:
		return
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
	_picked = -1
	_refresh()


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
	func cheer(words: String) -> void:
		_cheer = words
		_cheer_left = 6.0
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
		_laid_for = _tray_words()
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
		_labels["Look"] = at
		at.y += label_high
		at = _stack(at, inner, [&"look_left", &"look_right", &"look_side"])
		at.y += ROW_GAP
		_labels["This part"] = at
		at.y += label_high
		at = _stack(at, inner, [&"part_turn", &"part_back", &"part_away"])
		_left = Rect2(MARGIN, top, SIDE_WIDE, at.y - top + pad - ROW_GAP)
		# The right sheet: launch, what to tie with, and the rest.
		var right: float = size.x - MARGIN - SIDE_WIDE
		at = Vector2(right + pad, top + pad)
		at = _stack(at, inner, [&"launch", &"keep"])
		at.y += ROW_GAP
		_labels["Tie with"] = at
		at.y += label_high
		var tie_ids: Array[StringName] = []
		for index: int in ties:
			tie_ids.append(StringName("tie_%d" % index))
		at = _stack(at, inner, tie_ids)
		at.y += ROW_GAP
		at = _stack(at, inner, [&"paper", &"clear"])
		_right = Rect2(right, top, SIDE_WIDE, at.y - top + pad - ROW_GAP)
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

	## Puts buttons one under the next, each the full width, and says where the next thing goes.
	func _stack(from: Vector2, wide: float, ids: Array) -> Vector2:
		var at: Vector2 = from
		for id: StringName in ids:
			var button: UiButton = _parts[id]
			button.size = Vector2(wide, button.get_combined_minimum_size().y)
			button.position = at
			at.y += button.size.y + ROW_GAP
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
		_right_text(where, MARGIN + TOP_HIGH * 0.5 - Style.T_CAPTION * 0.25, true)
		_right_text(stats, MARGIN + TOP_HIGH * 0.5 + Style.T_CAPTION * 1.05, false)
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
