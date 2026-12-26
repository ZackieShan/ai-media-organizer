class_name HallOfFame
extends Node3D
## The hall of fame: a puddle in old asphalt where every boat the player
## has kept floats in the rain. Click a boat to see its name and its
## record. From there it can be sailed again, taken to the bench to be
## changed, given a new name, or scrapped for its parts.
##
## A boat here holds on to the parts it is made of. Scrapping one puts the
## parts that are kept for good back in the pocket, and a boat that has
## reached storm drains is worth a few more besides.
##
## The puddle is built well away from the street, so nothing there shows.

## Sail the boat in this place in the hall down the gutter.
signal sail_requested(slot: int)
## Take the boat in this place to the bench.
signal bench_requested(slot: int)
## Go back to the club's front page.
signal club_requested
## Something about the hall or the pocket changed and should be written down.
signal changed

const FAR_AWAY: Vector3 = Vector3(420.0, 0.0, -380.0)
const CAMERA_FOV: float = 36.0
## Where each boat floats, from the middle of the puddle, in metres.
const HOMES: Array[Vector2] = [
	Vector2(-0.14, 0.02), Vector2(0.2, -0.08), Vector2(-0.44, -0.12), Vector2(0.5, 0.1), Vector2(0.06, 0.28), Vector2(-0.3, 0.26),
	Vector2(0.36, 0.3), Vector2(-0.02, -0.3), Vector2(0.4, -0.3), Vector2(-0.6, 0.12), Vector2(-0.34, -0.36), Vector2(0.66, -0.1),
]
const WATER_BELOW: float = 0.006

var tuning: Tuning
var pointer: PointerInput

var _is_open: bool = false
var _camera: Camera3D = null
var _water: ShaderMaterial = null
var _fleet: Node3D = null
var _boats: Array[Node3D] = []
var _designs: Array[BoatDesign] = []
var _reach: PackedFloat32Array = PackedFloat32Array()
var _picked: int = -1
var _time: float = 0.0
var _layer: CanvasLayer = null
var _canvas: HallCanvas = null
var _name_sheet: NameSheet = null
var _buttons: Array[UiButton] = []


func _ready() -> void:
	# Everything here moves frame by frame, not on the physics clock.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	position = FAR_AWAY
	_build_ground()
	_fleet = Node3D.new()
	add_child(_fleet)
	_scatter_leaves()
	_camera = Camera3D.new()
	_camera.fov = CAMERA_FOV
	_camera.near = 0.03
	add_child(_camera)
	var eye: Vector3 = Vector3(0.3, 1.22, 1.72)
	_camera.transform = Transform3D(Basis.looking_at(Vector3(0.3, 0.0, 0.05) - eye, Vector3.UP), eye)

	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_canvas = HallCanvas.new()
	_canvas.hall = self
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_canvas)
	var club: UiButton = UiButton.new("← Club")
	club.pressed.connect(func() -> void: club_requested.emit())
	_canvas.club = club
	_canvas.add_child(club)
	var sail: UiButton = UiButton.new("Sail again", true)
	sail.tall = Style.CONTROL_HEIGHT * 1.3
	sail.font_size = Style.T_LEDE
	sail.tint = 2
	sail.pressed.connect(func() -> void: sail_requested.emit(_picked))
	var mend: UiButton = UiButton.new("To the bench")
	mend.tall = Style.BUTTON_HEIGHT * 1.25
	mend.pressed.connect(func() -> void: bench_requested.emit(_picked))
	var rename: UiButton = UiButton.new("New name")
	rename.tall = Style.BUTTON_HEIGHT * 1.25
	rename.pressed.connect(_ask_name)
	var scrap: UiButton = UiButton.new("Hold to scrap")
	scrap.hold = true
	scrap.tall = Style.BUTTON_HEIGHT * 1.25
	scrap.held.connect(_scrap)
	_buttons = [sail, mend, rename, scrap]
	for button: UiButton in _buttons:
		_canvas.add_child(button)
	_canvas.buttons = _buttons
	_name_sheet = NameSheet.new()
	_layer.add_child(_name_sheet)
	_name_sheet.named.connect(_on_named)
	if pointer != null:
		pointer.pressed.connect(_on_pointer_pressed)
	visible = false
	_layer.visible = false
	set_process(false)


func is_open() -> bool:
	return _is_open


## Shows the puddle with the player's boats in it.
func open() -> void:
	_is_open = true
	visible = true
	_layer.visible = true
	_camera.current = true
	_picked = -1
	set_process(true)
	_float_boats()
	_canvas.say("")


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	_layer.visible = false
	_camera.current = false
	_name_sheet.visible = false
	set_process(false)


## The boat in a place in the hall.
func design(slot: int) -> BoatDesign:
	return _designs[slot] if slot >= 0 and slot < _designs.size() else null


## Takes a boat out of the hall for good and hands it over. The parts it
## holds that are kept for good go back in the pocket.
func take(slot: int) -> BoatDesign:
	var boat: BoatDesign = design(slot)
	if boat == null:
		return null
	for kind: BoatPart in boat.kinds:
		if not kind.is_daily():
			Pocket.give(kind)
	Profile.current.hall.remove_at(slot)
	changed.emit()
	return boat


## What scrapping a boat puts in the pocket: the parts in it that are kept for good.
static func scrap_parts(boat: BoatDesign) -> Dictionary[BoatPart, int]:
	var back: Dictionary[BoatPart, int] = {}
	for kind: BoatPart in boat.kinds:
		if not kind.is_daily():
			back[kind] = back.get(kind, 0) + 1
	return back


## How many more parts a boat is worth for the storm drains it has reached.
func scrap_bonus(boat: BoatDesign) -> int:
	@warning_ignore("integer_division")
	return mini(boat.drains / maxi(tuning.scrap_drains_per_part, 1), tuning.scrap_bonus_most)


func _process(delta: float) -> void:
	_time += delta
	var places: Array[Vector4] = []
	for index: int in _boats.size():
		var home: Vector2 = HOMES[index % HOMES.size()]
		var seed: float = float(index) * 1.93
		# Each boat wanders a little round its own place, and bobs.
		var drift: Vector2 = Vector2(sin(_time * 0.13 + seed), cos(_time * 0.11 + seed * 1.7)) * 0.035
		var bob: float = sin(_time * 1.7 + seed * 2.0) * 0.0012
		var lift: float = 0.004 if index == _picked else 0.0
		var boat: Node3D = _boats[index]
		boat.position = Vector3(home.x + drift.x, -WATER_BELOW - 0.0015 + bob + lift, home.y + drift.y)
		var yaw: float = seed * 2.4 + sin(_time * 0.09 + seed) * 0.5 + (_time * 0.5 if index == _picked else 0.0)
		boat.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, sin(_time * 1.3 + seed) * 0.03) * Basis(
			Vector3.BACK, cos(_time * 1.1 + seed) * 0.03
		)
		places.append(Vector4(boat.position.x, boat.position.z, _reach[index], seed))
	while places.size() < 12:
		places.append(Vector4(99.0, 99.0, 0.0, 0.0))
	_water.set_shader_parameter(&"boats", places)
	_water.set_shader_parameter(&"boat_count", _boats.size())
	if RenderingServer.render_loop_enabled:
		_canvas.queue_redraw()


## Where on the screen a boat's name goes.
func tag_spot(slot: int) -> Vector2:
	var boat: Node3D = _boats[slot]
	return _camera.unproject_position(boat.global_position + Vector3(0.0, 0.03 + _reach[slot] * 0.35, 0.0))


func boat_count() -> int:
	return _designs.size()


func picked() -> int:
	return _picked


## Builds a model for every boat the player has kept.
func _float_boats() -> void:
	for boat: Node3D in _boats:
		boat.queue_free()
	_boats.clear()
	_designs.clear()
	_reach.clear()
	for data: Dictionary in Profile.current.hall:
		var boat: BoatDesign = BoatDesign.from_data(data, tuning)
		var model: Node3D = PartLook.build_design(boat)
		_fleet.add_child(model)
		_boats.append(model)
		_designs.append(boat)
		var reach: float = 0.03
		for index: int in boat.count():
			reach = maxf(reach, boat.spots[index].length() + boat.kinds[index].length * 0.5)
		_reach.append(reach)
	_picked = clampi(_picked, -1, _designs.size() - 1)
	_show_picked()
	_process(0.0)


func _show_picked() -> void:
	var has_one: bool = _picked >= 0
	for button: UiButton in _buttons:
		button.visible = has_one
	_canvas.lay_out()


func _on_pointer_pressed(screen_position: Vector2) -> void:
	if not _is_open or _name_sheet.visible:
		return
	# Where the pointer's line of sight meets the water.
	var from: Vector3 = _camera.project_ray_origin(screen_position)
	var along: Vector3 = _camera.project_ray_normal(screen_position)
	if absf(along.y) < 0.001:
		return
	var at: Vector3 = from + along * ((global_position.y - WATER_BELOW - from.y) / along.y) - global_position
	var nearest: int = -1
	var nearest_far: float = INF
	for index: int in _boats.size():
		var far: float = Vector2(at.x - _boats[index].position.x, at.z - _boats[index].position.z).length()
		if far < maxf(_reach[index] * 1.25, 0.07) and far < nearest_far:
			nearest = index
			nearest_far = far
	_picked = nearest
	_show_picked()


func _ask_name() -> void:
	var boat: BoatDesign = design(_picked)
	if boat == null:
		return
	var taken: PackedStringArray = _names_but(_picked)
	_name_sheet.ask(
		"A new name", "What is this boat called now?", boat.name, "That is it", boat.name, BoatNames.make.bind(taken),
	)


func _on_named(text: String) -> void:
	var boat: BoatDesign = design(_picked)
	if boat == null:
		return
	boat.name = BoatNames.unlike(text, _names_but(_picked))
	Profile.current.hall[_picked] = boat.to_data(tuning)
	changed.emit()
	_canvas.queue_redraw()


func _names_but(slot: int) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for index: int in _designs.size():
		if index != slot:
			names.append(_designs[index].name)
	return names


## Takes the picked boat apart. Its kept parts go back in the pocket, and
## a boat that has been down storm drains is worth a few more.
func _scrap() -> void:
	var boat: BoatDesign = design(_picked)
	if boat == null:
		return
	var back: Dictionary[BoatPart, int] = scrap_parts(boat)
	for count: int in scrap_bonus(boat):
		var extra: BoatPart = Pocket.lucky(tuning)
		if extra != null:
			back[extra] = back.get(extra, 0) + 1
	for kind: BoatPart in back:
		Pocket.give(kind, back[kind])
	Profile.current.hall.remove_at(_picked)
	var name: String = boat.name
	_picked = -1
	_float_boats()
	changed.emit()
	_canvas.say(
		"%s is scrapped. Its twigs and caps went back in the heap." % name if back.is_empty()
		else "%s is scrapped. You got %s." % [name, Pocket.listed(back)]
	)


## The asphalt and the water in it.
func _build_ground() -> void:
	# One sheet of ground, fine in the middle where the hollow is and
	# coarse far out where it only has to reach the horizon.
	var across: int = 150
	var points: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for row: int in across + 1:
		for column: int in across + 1:
			var u: float = float(column) / float(across) * 2.0 - 1.0
			var v: float = float(row) / float(across) * 2.0 - 1.0
			points.append(Vector3(1.7 * u + 38.0 * pow(absf(u), 5.0) * signf(u), 0.0, 1.7 * v + 38.0 * pow(absf(v), 5.0) * signf(v)))
	for row: int in across:
		for column: int in across:
			var corner: int = row * (across + 1) + column
			indices.append_array([corner, corner + 1, corner + across + 1, corner + 1, corner + across + 2, corner + across + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	var sheet: ArrayMesh = ArrayMesh.new()
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var asphalt: ShaderMaterial = ShaderMaterial.new()
	asphalt.shader = preload("res://hall/puddle_ground.gdshader")
	sheet.surface_set_material(0, asphalt)
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.mesh = sheet
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)

	var pool: PlaneMesh = PlaneMesh.new()
	pool.size = Vector2(2.8, 2.1)
	_water = ShaderMaterial.new()
	_water.shader = preload("res://hall/puddle_water.gdshader")
	pool.material = _water
	var water: MeshInstance3D = MeshInstance3D.new()
	water.mesh = pool
	water.position.y = -WATER_BELOW
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


## A few leaves on the water and on the ground round it.
func _scatter_leaves() -> void:
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = 7
	var shape: ArrayMesh = PartLook.leaf_mesh(0.02, 0.06, 0.006)
	for index: int in 9:
		var leaf: MeshInstance3D = MeshInstance3D.new()
		leaf.mesh = shape
		leaf.material_override = PartLook.leaf_look(
			Color(0.5, 0.34, 0.1).lerp(Color(0.62, 0.2, 0.08), dice.randf()), 0.6
		)
		var angle: float = dice.randf() * TAU
		var far: float = 0.75 + dice.randf() * 0.45
		var on_water: bool = far < 0.95
		leaf.transform = Transform3D(
			Basis(Vector3.UP, dice.randf() * TAU) * Basis(Vector3.RIGHT, -PI * 0.5 + dice.randf_range(-0.08, 0.08)),
			Vector3(cos(angle) * far * 0.95, (-WATER_BELOW + 0.0008) if on_water else 0.003, sin(angle) * far * 0.68),
		)
		add_child(leaf)


## Everything on the screen that is not the puddle: the heading, the names
## over the boats, and the sheet about the boat that is picked.
class HallCanvas:
	extends Control

	const MARGIN: float = 22.0 * Style.U
	const TOP_HIGH: float = 56.0 * Style.U
	const SIDE_WIDE: float = 372.0 * Style.U

	var hall: HallOfFame = null
	var club: UiButton = null
	var buttons: Array[UiButton] = []
	var _said: String = ""
	var _sheet: Rect2 = Rect2()
	## What a boat of many kinds of part is made of, fitted to the sheet:
	## the list, what scrapping gives, and the size of type. Worked out
	## again only when the boat or the room for it changes.
	var _packed: Array = []
	var _packed_for: String = ""

	func _ready() -> void:
		add_to_group(Style.STYLED)
		resized.connect(lay_out)

	func restyle() -> void:
		queue_redraw()

	## Something to tell the player, in a bubble at the bottom.
	func say(words: String) -> void:
		_said = words
		queue_redraw()

	func lay_out() -> void:
		if club == null:
			return
		club.size = club.get_combined_minimum_size()
		club.position = Vector2(MARGIN, MARGIN + (TOP_HIGH - club.size.y) * 0.5)
		var pad: float = Style.SHEET_PAD
		_sheet = Rect2(size.x - MARGIN - SIDE_WIDE, MARGIN + TOP_HIGH + Style.GRID_GAP, SIDE_WIDE, size.y - MARGIN * 2.0 - TOP_HIGH - Style.GRID_GAP)
		var at: Vector2 = Vector2(_sheet.position.x + pad, _sheet.end.y - pad)
		for index: int in range(buttons.size() - 1, -1, -1):
			var button: UiButton = buttons[index]
			button.size = Vector2(SIDE_WIDE - pad * 2.0, button.get_combined_minimum_size().y)
			at.y -= button.size.y
			button.position = at
			at.y -= Style.CHIP_GAP
		queue_redraw()

	func _draw() -> void:
		if hall == null or club == null:
			return
		# The heading, on a pastel block, with how full the hall is.
		var title: Font = Style.display(27.0)
		var caption: Font = Style.sans(600.0)
		var heading: String = "Hall of fame"
		var count: String = "%d of %d boats" % [hall.boat_count(), hall.tuning.hall_room]
		var heading_wide: float = title.get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_PANEL).x
		var count_wide: float = caption.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x
		var block: Rect2 = Rect2(
			club.position.x + club.size.x + Style.GRID_GAP, MARGIN, heading_wide + count_wide + Style.SHEET_PAD * 3.6, TOP_HIGH
		)
		Style.draw_box(self, block, Style.pale(4), TOP_HIGH * 0.5)
		var pen: Vector2 = block.position + Vector2(Style.SHEET_PAD * 1.2, TOP_HIGH * 0.5 + Style.T_PANEL * 0.33)
		Style.draw_words(self, title, pen, heading, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_PANEL, Style.INK_ON_PASTEL)
		var tag: Rect2 = Rect2(
			pen.x + heading_wide + Style.SHEET_PAD * 0.7, block.position.y + (TOP_HIGH - Style.T_CAPTION * 1.9) * 0.5,
			count_wide + Style.T_CAPTION * 1.2, Style.T_CAPTION * 1.9,
		)
		Style.draw_box(self, tag, Style.PAPER_ON_PASTEL, tag.size.y * 0.5)
		Style.draw_words(
			self, caption, tag.position + Vector2(Style.T_CAPTION * 0.6, Style.T_CAPTION * 1.3), count, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			Style.T_CAPTION, Style.INK_ON_PASTEL,
		)
		# What there is to say, in a bubble at the bottom.
		var words: String = _said
		if words.is_empty() and hall.boat_count() == 0:
			words = "No boats here yet. On the bench, press Keep it and your boat floats here."
		elif words.is_empty() and hall.picked() < 0:
			words = "Click a boat to see how it has done."
		var bubble: Rect2 = Rect2()
		var body: Font = Style.sans(600.0)
		if not words.is_empty():
			var wide: float = body.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_BODY).x
			bubble = Rect2(
				(size.x - SIDE_WIDE - wide) * 0.5 - Style.SHEET_PAD, size.y - MARGIN - Style.CONTROL_HEIGHT * 1.2,
				wide + Style.SHEET_PAD * 2.0, Style.CONTROL_HEIGHT * 1.2,
			)
		# A name over every boat that can be seen. The picked boat's goes
		# down first, and a name that would lie over another, over the
		# heading or over the bubble goes a row higher or lower.
		var within: Rect2 = Rect2(MARGIN, MARGIN, size.x - MARGIN * 2.0, size.y - MARGIN * 2.0)
		if hall.picked() >= 0:
			within.size.x = _sheet.position.x - Style.CHIP_GAP - MARGIN
		var taken: Array[Rect2] = [block, Rect2(club.position, club.size), bubble]
		if hall.picked() >= 0:
			_draw_tag(hall.picked(), taken, within)
		for slot: int in hall.boat_count():
			if slot != hall.picked():
				_draw_tag(slot, taken, within)
		if hall.picked() >= 0:
			_draw_sheet(hall.design(hall.picked()))
		if not words.is_empty():
			Style.draw_box(self, bubble, Style.pale(1), bubble.size.y * 0.5)
			Style.draw_words(
				self, body, Vector2(bubble.position.x + Style.SHEET_PAD, bubble.get_center().y + Style.T_BODY * 0.34), words,
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_BODY, Style.INK_ON_PASTEL,
			)

	func _draw_tag(slot: int, taken: Array[Rect2], within: Rect2) -> void:
		var boat: BoatDesign = hall.design(slot)
		var face: Font = Style.sans(600.0)
		var is_picked: bool = slot == hall.picked()
		var wide: float = face.get_string_size(boat.name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x
		var high: float = Style.T_CAPTION * 1.8
		var middle: Vector2 = hall.tag_spot(slot)
		# A boat that has drifted under the sheet, or off the screen, has no name showing.
		if not within.has_point(middle):
			return
		var over: Rect2 = Rect2(middle - Vector2(wide * 0.5 + high * 0.5, high), Vector2(wide + high, high))
		over.position.x = clampf(over.position.x, within.position.x, maxf(within.end.x - over.size.x, within.position.x))
		var gap: float = Style.STROKE * 2.0
		for row: int in [0, -1, 1, -2, 2, -3, 3]:
			var pill: Rect2 = Rect2(over.position + Vector2(0.0, float(row) * (high + gap)), over.size)
			var is_clear: bool = within.encloses(pill)
			for other: Rect2 in taken:
				if other.grow(gap).intersects(pill):
					is_clear = false
			if not is_clear:
				continue
			taken.append(pill)
			if is_picked:
				Style.draw_box(self, Rect2(pill.position + Style.SHADOW_LIFT * 0.6, pill.size), Style.lit(2), high * 0.5)
			Style.draw_box(self, pill, Style.paper(), high * 0.5, Style.ink(), Style.STROKE_FINE if not is_picked else Style.STROKE)
			Style.draw_words(
				self, face, pill.position + Vector2(high * 0.5, high * 0.5 + Style.T_CAPTION * 0.35), boat.name, HORIZONTAL_ALIGNMENT_LEFT,
				-1.0, Style.T_CAPTION, Style.ink(),
			)
			return
		if Style.watching:
			Style.seen.append([self, Style.Seen.WORDS, over, boat.name, "left out: no clear place for it", Engine.get_process_frames()])

	## The sheet about one boat: its name, its record, what it is made of
	## and what scrapping it would give.
	func _draw_sheet(boat: BoatDesign) -> void:
		Style.draw_box(self, _sheet, Style.paper(), Style.RADIUS_SHEET, Style.ink(), Style.STROKE)
		var pad: float = Style.SHEET_PAD
		var room: float = _sheet.size.x - pad * 2.0
		var title: Font = Style.display(36.0)
		var named: float = title.get_string_size(boat.name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_PANEL).x
		var title_size: int = int(float(Style.T_PANEL) * minf(room / maxf(named, 1.0), 1.0))
		var at: Vector2 = _sheet.position + Vector2(pad, pad + Style.T_PANEL * 0.85)
		Style.draw_words(self, title, at, boat.name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, title_size, Style.ink())
		at.y += Style.T_PANEL * 0.45
		# Four figures, two across.
		var figures: Array[Array] = [
			["Voyages", str(boat.voyages)], ["Storm drains", str(boat.drains)], ["Street cred", str(boat.cred)],
			["Quickest", "%d s" % int(round(boat.best)) if boat.best > 0.0 else "None yet"],
		]
		var block_wide: float = (room - Style.CHIP_GAP) * 0.5
		var block_high: float = 62.0 * Style.U
		for index: int in figures.size():
			@warning_ignore("integer_division")
			var block: Rect2 = Rect2(
				at + Vector2(float(index % 2) * (block_wide + Style.CHIP_GAP), float(index / 2) * (block_high + Style.CHIP_GAP)),
				Vector2(block_wide, block_high),
			)
			Style.draw_box(self, block, Style.pale(Style.tint(index)), Style.RADIUS_ROW)
			Style.draw_label(self, block.position + Vector2(pad * 0.6, pad * 0.5 + Style.T_LABEL * 0.8), figures[index][0], Style.soft(Style.tint(index)), Style.T_LABEL - 4)
			Style.draw_words(
				self, Style.display(36.0), block.position + Vector2(pad * 0.6, block_high - pad * 0.55), figures[index][1],
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_LEDE, Style.INK_ON_PASTEL,
			)
		at.y += block_high * 2.0 + Style.CHIP_GAP + pad
		# What is left of the sheet, down to the buttons.
		var floor_at: float = _sheet.end.y - pad
		for button: UiButton in buttons:
			if button.visible:
				floor_at = minf(floor_at, button.position.y - Style.CHIP_GAP * 2.0)
		var high: float = floor_at - at.y
		var made: Dictionary[BoatPart, int] = {}
		for kind: BoatPart in boat.kinds:
			made[kind] = made.get(kind, 0) + 1
		var back: Dictionary[BoatPart, int] = HallOfFame.scrap_parts(boat)
		var bonus: int = hall.scrap_bonus(boat)
		var gives: String = "Nothing to keep. Twigs and caps come by the pocketful." if back.is_empty() else (
			"You get back %s." % Pocket.listed(back)
		)
		var more: String = " And %d more for the storm drains it reached." % bonus if bonus > 0 else ""
		var body: Font = Style.sans()
		var small: int = Style.T_CAPTION + 2
		var label_high: float = Style.T_LABEL * 1.6
		var row_high: float = Style.T_BODY * 1.5
		var gives_lines: int = Style.lines_of(body, gives + more, room, small)
		var a_line_each: float = (
			label_high * 2.0 + row_high * float(made.size()) + pad * 0.5 + body.get_height(small) * float(gives_lines)
		)
		if a_line_each > high:
			_draw_packed(boat, made, gives, more, at, high)
			return
		# What it is made of, a kind to a line.
		Style.draw_label(self, at + Vector2(0.0, Style.T_LABEL), "Made of", Style.muted())
		at.y += label_high
		for kind: BoatPart in made:
			var words: String = Pocket.some(kind, made[kind])
			words = words.left(1).to_upper() + words.substr(1)
			Style.draw_words(self, body, at + Vector2(0.0, Style.T_BODY), words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_BODY, Style.ink())
			if kind.rarity != BoatPart.Rarity.COMMON:
				var rare: String = kind.rarity_word()
				var rare_wide: float = Style.sans(600.0).get_string_size(rare, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x
				var chip: Rect2 = Rect2(
					Vector2(_sheet.end.x - pad - rare_wide - Style.T_CAPTION, at.y + Style.T_BODY * 0.18),
					Vector2(rare_wide + Style.T_CAPTION, Style.T_CAPTION * 1.6),
				)
				Style.draw_box(self, chip, Style.pale(kind.rarity + 1), Style.RADIUS_TAG)
				Style.draw_words(
					self, Style.sans(600.0), chip.position + Vector2(Style.T_CAPTION * 0.5, Style.T_CAPTION * 1.15), rare,
					HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION, Style.INK_ON_PASTEL,
				)
			at.y += row_high
		# What scrapping it gives.
		at.y += pad * 0.5
		Style.draw_label(self, at + Vector2(0.0, Style.T_LABEL), "If you scrap it", Style.muted())
		at.y += label_high
		Style.draw_lines(
			self, body, at + Vector2(0.0, Style.T_CAPTION), gives + more, HORIZONTAL_ALIGNMENT_LEFT, room, small, gives_lines, Style.muted(),
		)

	## What a boat of many kinds of part is made of: run together, with
	## the rare ones said in words, and set as big as there is room for
	## above the buttons. When even small type has no room for all of it,
	## what scrapping gives is said as a number, and then the list says how
	## many kinds it leaves out. Nothing runs under the buttons.
	func _draw_packed(boat: BoatDesign, made: Dictionary[BoatPart, int], gives: String, more: String, at: Vector2, high: float) -> void:
		var pad: float = Style.SHEET_PAD
		var room: float = _sheet.size.x - pad * 2.0
		var body: Font = Style.sans()
		var label_high: float = Style.T_LABEL * 1.6
		var key: String = "%s|%d|%d|%d|%d" % [boat.name, boat.count(), made.size(), int(room), int(high)]
		if key != _packed_for:
			_packed_for = key
			var pieces: PackedStringArray = PackedStringArray()
			var parts_back: int = 0
			for kind: BoatPart in made:
				var words: String = Pocket.some(kind, made[kind])
				if kind.rarity != BoatPart.Rarity.COMMON:
					words += " (%s)" % kind.rarity_word().to_lower()
				if not kind.is_daily():
					parts_back += made[kind]
				pieces.append(words)
			var type_size: int = Style.T_CAPTION + 2
			var shown: int = pieces.size()
			var said: String = gives + more
			var listed: String = ""
			while true:
				listed = ", ".join(pieces.slice(0, shown))
				if shown < pieces.size():
					listed += " and %d more %s" % [pieces.size() - shown, "kind" if pieces.size() - shown == 1 else "kinds"]
				listed = listed.left(1).to_upper() + listed.substr(1)
				var lines: int = Style.lines_of(body, listed, room, type_size) + Style.lines_of(body, said, room, type_size)
				if label_high * 2.0 + pad * 0.5 + body.get_height(type_size) * float(lines) <= high:
					break
				if type_size > Style.T_CAPTION - 8:
					type_size -= 2
				elif parts_back > 1 and said == gives + more:
					said = "You get back %d parts." % parts_back + more
				elif shown > 1:
					shown -= 1
				else:
					break
			_packed = [listed, said, type_size]
		var type: int = _packed[2]
		Style.draw_label(self, at + Vector2(0.0, Style.T_LABEL), "Made of", Style.muted())
		at.y += label_high
		Style.draw_lines(self, body, at + Vector2(0.0, float(type) * 0.9), _packed[0] as String, HORIZONTAL_ALIGNMENT_LEFT, room, type, -1, Style.ink())
		at.y += body.get_height(type) * float(Style.lines_of(body, _packed[0] as String, room, type)) + pad * 0.5
		Style.draw_label(self, at + Vector2(0.0, Style.T_LABEL), "If you scrap it", Style.muted())
		at.y += label_high
		Style.draw_lines(self, body, at + Vector2(0.0, float(type) * 0.9), _packed[1] as String, HORIZONTAL_ALIGNMENT_LEFT, room, type, -1, Style.muted())
