class_name BuildBench
extends Node3D
## Where the kid builds a boat: a sheet of cardboard on the sidewalk, seen
## from straight above, and a pocketful of small things to build with.
##
## Pick a kind of part, press on the cardboard to set one down, drag parts
## about, click one to turn it, and drag it off the cardboard to put it
## back in the pocket. Parts that touch are lashed together. Parts set down
## later lie on top of the ones they cross. The bow points up the screen,
## which is down the street.
##
## After a run it shows what came back: parts that were lost are faint red
## outlines to click and replace, and parts whose lashings were knocked
## loose are marked until they are picked up and set down again.

## The kid wants to launch what is on the bench.
signal launch_requested(design: BoatDesign)
## The kid would rather fold a paper boat.
signal paper_boat_requested
## The kid wants to sail the next gutter along (1) or the one before (-1).
signal gutter_requested(step: int)

const CARDBOARD: Color = Color(0.72, 0.58, 0.4)
const LOST_TINT: Color = Color(1.0, 0.15, 0.1)
const LOOSE_TINT: Color = Color(1.0, 0.75, 0.1)
const CAMERA_FOV: float = 32.0

@export var tuning: Tuning
@export var street: Street
@export var pointer: PointerInput

## What is on the bench.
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
var _tie_tray: Dictionary[Binder, Button] = {}
var _held: int = -1
var _grab: Vector2 = Vector2.ZERO
var _moved: bool = false
var _camera: Camera3D = null
var _parts: Node3D = null
var _layer: CanvasLayer = null
var _stats: Label = null
var _where: Label = null
var _earlier: Button = null
var _later: Button = null
var _tray: Dictionary[BoatPart, Button] = {}


func _ready() -> void:
	var along: Vector3 = street.tangent_at(tuning.launch_distance)
	along = Vector3(along.x, 0.0, along.z).normalized()
	var right: Vector3 = along.cross(Vector3.UP)
	# A flattened cardboard box, thick enough to lie level on the tilted sidewalk.
	var at: Vector3 = street.to_world(tuning.launch_distance, -0.5, street.profile_height(-0.5) + 0.014)
	# The bench's own -Z is the bow, the same as a boat's.
	global_transform = Transform3D(Basis(right, Vector3.UP, -along), at)

	var sheet: BoxMesh = BoxMesh.new()
	sheet.size = Vector3(tuning.bench_width, 0.02, tuning.bench_length)
	var card: StandardMaterial3D = StandardMaterial3D.new()
	card.albedo_color = CARDBOARD
	card.roughness = 0.95
	sheet.material = card
	var mat: MeshInstance3D = MeshInstance3D.new()
	mat.mesh = sheet
	mat.position = Vector3(0.0, -0.01, 0.0)
	add_child(mat)
	_parts = Node3D.new()
	add_child(_parts)

	_camera = Camera3D.new()
	_camera.fov = CAMERA_FOV
	_camera.near = 0.02
	var height: float = tuning.bench_length * 0.78 / tan(deg_to_rad(CAMERA_FOV) * 0.5)
	add_child(_camera)
	_camera.transform = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(0.0, height, 0.0))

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
		spent[kind] = spent.get(kind, 0) + 1
	_is_open = true
	_held = -1
	visible = true
	_layer.visible = true
	_camera.current = true
	_refresh()


func close() -> void:
	_is_open = false
	visible = false
	_layer.visible = false
	_camera.current = false


## Says which gutter the boat is being built for, and which others are open.
func show_gutter(gutter: Gutter, index: int, open_count: int) -> void:
	if gutter == null:
		_where.text = ""
	else:
		_where.text = "Gutter %d of %d open: %s\n%s" % [index + 1, open_count, gutter.display_name, gutter.blurb]
	_earlier.disabled = index <= 0
	_later.disabled = index >= open_count - 1
	_later.text = "Next gutter" if not _later.disabled or tuning.gutters.size() <= open_count else "Next gutter (reach the drain first)"


## A new day: the pocket is full again.
func refill() -> void:
	spent.clear()


## How many of a kind are left in the pocket.
func left(kind: BoatPart) -> int:
	return kind.pocket - design.used(kind) - spent.get(kind, 0)


func request_launch() -> void:
	if design.count() > 0:
		launch_requested.emit(design.copy())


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
	if not _is_open:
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
				design.add(kind, _lost[index][1], _lost[index][2], _tie)
				_lost.remove_at(index)
				_refresh()
			return
	var under: int = design.part_at(spot)
	if under >= 0:
		_grab = design.spots[under] - spot
		_held = design.bring_to_top(under, _tie)
		_moved = false
	elif _tool != null and _on_cardboard(spot) and left(_tool) > 0:
		_grab = Vector2.ZERO
		_held = design.add(_tool, _snapped(spot), _tool_turn, _tie)
		_moved = true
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
	elif not _moved:
		# A click turns it.
		var kind: BoatPart = design.kinds[_held]
		design.turns[_held] = fposmod(design.turns[_held] + deg_to_rad(tuning.bench_turn), PI)
		design.settle()
		if kind == _tool:
			_tool_turn = design.turns[_held]
	_held = -1
	_refresh()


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
		_tray[kind].text = "%s  x%d" % [kind.display_name, left(kind)]
		_tray[kind].disabled = left(kind) <= 0 and kind != _tool
	for tie: Binder in _tie_tray:
		_tie_tray[tie].text = "%s  x%d" % [tie.display_name, tie.supply - design.used_tie(tie)]
	var whole: PackedInt32Array = PackedInt32Array(range(design.count()))
	var pieces: int = design.groups(whole, design.lashings).size()
	var text: String = "%d parts, %d lashings, %.1f g. Afloat it can carry %.1f g." % [
		design.count(), design.lashings.size(), design.weight() * 1000.0, design.carries() * 1000.0,
	]
	if design.carries() < design.weight():
		text += "  Too heavy: it will sink."
	if pieces == 2:
		text += "  One bit is not tied to the rest and will float off alone."
	elif pieces > 2:
		text += "  %d bits are not tied to the rest and will float off alone." % (pieces - 1)
	if design.untied > 0:
		text += "  You have run out of what you were tying with: %d place%s not tied." % [
			design.untied, "" if design.untied == 1 else "s",
		]
	if not _lost.is_empty():
		text += "\n%d lost on the last run. Click a red outline to put a new one there." % _lost.size()
	if design.loose.count(1) > 0:
		text += "\n%d knocked loose (yellow). Pick one up and set it down to lash it afresh." % design.loose.count(1)
	_stats.text = text


func _build_tray() -> void:
	_layer = CanvasLayer.new()
	add_child(_layer)
	var title: Label = _label(84, "Build your boat")
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 40.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats = _label(44, "")
	_stats.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_stats.offset_top = 170.0
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var help: Label = _label(
		40,
		"Pick a part below, then press on the cardboard to set one down.\n"
		+ "Drag a part to move it. Click it to turn it.\n"
		+ "Drag it off the cardboard to put it back in your pocket.\n"
		+ "Parts that touch are tied together with whatever is picked in the Tie with row. "
		+ "Pick a part up and set it down to tie it afresh.\nThe bow is at the top.",
	)
	help.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	help.offset_left = 60.0
	help.offset_top = 100.0
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.offset_right = 900.0

	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -210.0
	row.offset_bottom = -60.0
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 24)
	_layer.add_child(row)
	var group: ButtonGroup = ButtonGroup.new()
	for id: StringName in tuning.parts:
		var kind: BoatPart = tuning.parts[id]
		var pick: Button = _button(kind.display_name)
		pick.toggle_mode = true
		pick.button_group = group
		pick.pressed.connect(_pick.bind(kind))
		row.add_child(pick)
		_tray[kind] = pick
		if _tool == null:
			_tool = kind
			pick.button_pressed = true

	# What to tie with, in a row above the parts.
	var ties: HBoxContainer = HBoxContainer.new()
	ties.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	ties.offset_top = -370.0
	ties.offset_bottom = -240.0
	ties.alignment = BoxContainer.ALIGNMENT_CENTER
	ties.add_theme_constant_override(&"separation", 24)
	_layer.add_child(ties)
	var tie_label: Label = _label(44, "Tie with")
	tie_label.reparent(ties)
	var tie_group: ButtonGroup = ButtonGroup.new()
	for id: StringName in tuning.binders:
		var tie: Binder = tuning.binders[id]
		var pick: Button = _button(tie.display_name)
		pick.toggle_mode = true
		pick.button_group = tie_group
		pick.pressed.connect(func() -> void: _tie = tie)
		ties.add_child(pick)
		_tie_tray[tie] = pick
		if _tie == null:
			_tie = tie
			pick.button_pressed = true

	var side: VBoxContainer = VBoxContainer.new()
	side.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side.offset_left = -820.0
	side.offset_right = -60.0
	side.offset_top = -400.0
	side.add_theme_constant_override(&"separation", 24)
	_layer.add_child(side)
	var go: Button = _button("Launch  (Space)")
	go.pressed.connect(request_launch)
	side.add_child(go)
	var sweep: Button = _button("Clear the bench")
	sweep.pressed.connect(_clear)
	side.add_child(sweep)
	var paper: Button = _button("Paper boat  (P)")
	paper.pressed.connect(func() -> void: paper_boat_requested.emit())
	side.add_child(paper)
	_later = _button("Next gutter")
	_later.pressed.connect(func() -> void: gutter_requested.emit(1))
	side.add_child(_later)
	_earlier = _button("Gutter before")
	_earlier.pressed.connect(func() -> void: gutter_requested.emit(-1))
	side.add_child(_earlier)

	_where = _label(40, "")
	_where.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_where.position = Vector2(60.0, 330.0)
	_where.size = Vector2(840.0, 500.0)
	_where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _pick(kind: BoatPart) -> void:
	_tool = kind
	_tool_turn = 0.0


func _clear() -> void:
	design.clear()
	_lost.clear()
	_refresh()


func _label(size: int, text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", Color(1.0, 0.98, 0.92))
	label.add_theme_color_override(&"font_outline_color", Color(0.08, 0.1, 0.14))
	label.add_theme_constant_override(&"outline_size", 14)
	_layer.add_child(label)
	return label


func _button(text: String) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, 130.0)
	button.add_theme_font_size_override(&"font_size", 48)
	return button
