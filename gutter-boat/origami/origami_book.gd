class_name OrigamiBook
extends CanvasLayer
## The origami book. Its contents page shows every fold: the ones the
## player has, and a gap for each page that is still caught somewhere
## down a gutter. Opening a fold shows it one step at a time, as it is
## done with a real sheet of paper: the crease, an arrow, and a corner to
## pick up and carry over. With "Fold along" on, each step waits until
## the player has done it with their own paper. A fold that has been
## done once can be launched straight from the contents, and any page
## can be saved as a picture to print.

## The player wants to sail a fold.
signal launch_requested(fold: StringName)
signal closed

const PAGE_MAX: float = 1400.0 * Style.U
## Every page is in the book, whoever is playing: for the command line checks.
static var all_pages: bool = false

var tuning: Tuning

var _canvas: BookCanvas = null


func _ready() -> void:
	layer = 31
	_canvas = BookCanvas.new()
	_canvas.book = self
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_canvas)
	visible = false


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	get_viewport().disable_3d = true
	_canvas.show_contents()


func close() -> void:
	if not visible:
		return
	visible = false
	get_viewport().disable_3d = false


## Opens a fold at a step, done or not: for the command line checks.
func show_fold(id: StringName, step: int = 0, done: bool = false) -> void:
	_canvas.show_fold(id, step, done)


## True if the player has this page.
func has_page(id: StringName) -> bool:
	var fold: OrigamiFold = tuning.folds.get(id) as OrigamiFold
	if fold == null or not OrigamiSteps.has(id):
		return false
	if fold.page_gutter <= 0 or all_pages:
		return true
	return Profile.current != null and Profile.current.pages.has(id)


## True if the player has folded this at least once.
func has_folded(id: StringName) -> bool:
	return Profile.current != null and Profile.current.folded.has(id)


## How many pages the player has that they have not folded yet.
func new_pages() -> int:
	var fresh: int = 0
	for id: StringName in tuning.folds:
		if has_page(id) and not has_folded(id):
			fresh += 1
	return fresh


## The fold whose torn page is caught in a gutter (1 for the first), if
## the player does not have it yet. Empty if there is none.
func page_in(gutter_number: int) -> StringName:
	for id: StringName in tuning.folds:
		if (tuning.folds[id] as OrigamiFold).page_gutter == gutter_number and not has_page(id):
			return id
	return &""


## Saves a fold's page as a picture to print. Returns where it went, or "" if it could not be saved.
func save_page(id: StringName) -> String:
	var fold: OrigamiFold = tuning.folds[id]
	var view: SubViewport = SubViewport.new()
	view.size = PrintSheet.SIZE
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var sheet: PrintSheet = PrintSheet.new()
	sheet.id = id
	sheet.fold = fold
	sheet.size = Vector2(PrintSheet.SIZE)
	view.add_child(sheet)
	add_child(view)
	await RenderingServer.frame_post_draw
	var image: Image = view.get_texture().get_image()
	view.queue_free()
	if image == null or image.is_empty():
		return ""
	var named: String = "Rainy Day Regatta Club %s.png" % fold.display_name.to_lower()
	var folder: String = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if not folder.is_empty() and DirAccess.dir_exists_absolute(folder) and image.save_png(folder.path_join(named)) == OK:
		return folder.path_join(named)
	var kept: String = ProjectSettings.globalize_path("user://").path_join(named)
	return kept if image.save_png(kept) == OK else ""


## A fold's page as it is printed: every step with its sentence.
class PrintSheet:
	extends Control

	## A sheet of printer paper at 300 dots to the inch.
	const SIZE: Vector2i = Vector2i(2480, 3508)
	const INK: Color = Color("1f1b16")
	const SOFT: Color = Color("6b6359")
	const EDGE: float = 150.0
	const ACROSS: int = 3

	var id: StringName = &""
	var fold: OrigamiFold = null

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
		var steps: Array = OrigamiSteps.steps(id)
		var states: Array = OrigamiSteps.states(id)
		draw_string(Style.display(), Vector2(EDGE, 300.0), fold.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 150, INK)
		draw_string(
			Style.sans(), Vector2(EDGE, 380.0),
			"Start with a square of paper." if fold.from_a_square else "Start with a whole sheet of printer paper.",
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 44, INK,
		)
		draw_string(
			Style.sans(), Vector2(EDGE, size.y - 90.0), "From the origami book in Rainy Day Regatta Club.", HORIZONTAL_ALIGNMENT_LEFT,
			-1.0, 34, SOFT,
		)
		var top: float = 470.0
		var rows: int = ceili(float(steps.size() + 1) / float(ACROSS))
		var cell: Vector2 = Vector2((size.x - EDGE * 2.0) / float(ACROSS), minf((size.y - top - 170.0) / float(rows), 860.0))
		var words_high: float = 210.0
		for index: int in steps.size() + 1:
			var from: Vector2 = Vector2(EDGE + float(index % ACROSS) * cell.x, top + float(index / ACROSS) * cell.y)
			var picture: Rect2 = Rect2(from + Vector2(70.0, 20.0), Vector2(cell.x - 140.0, cell.y - words_high - 40.0))
			var place: Transform2D = OrigamiSteps.onto(id, picture)
			if index < steps.size():
				OrigamiSteps.draw_step(self, states[index], steps[index], states[index + 1], 0.0, place, 3.0, true)
			else:
				OrigamiSteps.draw_paper(self, states[index], place, 3.0)
			draw_circle(from + Vector2(30.0, 44.0), 30.0, INK)
			draw_string(Style.sans(700.0), from + Vector2(0.0, 58.0), str(index + 1), HORIZONTAL_ALIGNMENT_CENTER, 60.0, 36, Color.WHITE)
			var says: String = (steps[index] as Dictionary)["say"] if index < steps.size() else "Done."
			draw_multiline_string(
				Style.sans(), from + Vector2(0.0, cell.y - words_high + 36.0), says, HORIZONTAL_ALIGNMENT_LEFT, cell.x - 40.0, 30, 6, INK,
			)


class BookCanvas:
	extends Control

	const CARD_HIGH: float = 372.0 * Style.U
	## How near the yellow corner a press has to be to pick it up.
	const GRAB: float = 60.0 * Style.U
	## How far a press may wander and still be a click.
	const CLICK: float = 8.0 * Style.U
	## The table the paper lies on. Paper is paper in the dark too.
	const TABLE: Color = Color("f3e7cf")

	var book: OrigamiBook = null
	## How far through the step on show the paper is, from 0 to 1.
	var done: float = 0.0:
		set(value):
			done = value
			queue_redraw()

	## The fold that is open. Empty on the contents page.
	var _fold: StringName = &""
	var _step: int = 0
	## True once the step on show has been done.
	var _did: bool = false
	var _dragging: bool = false
	var _pressed_at: Vector2 = Vector2.INF
	var _moving: Tween = null
	var _saved: String = ""

	var _back: UiButton = null
	var _prev: UiButton = null
	var _next: UiButton = null
	var _along: UiButton = null
	var _launch: UiButton = null
	var _save: UiButton = null
	## For each fold on the contents page: its "Fold it", "Launch" and "Steps" buttons.
	var _cards: Dictionary[StringName, Array] = {}

	func _ready() -> void:
		add_to_group(Style.STYLED)
		_back = UiButton.new("← Bench")
		_back.pressed.connect(_go_back)
		add_child(_back)
		_prev = UiButton.new("Back")
		_prev.pressed.connect(func() -> void: _show_step(_step - 1))
		add_child(_prev)
		_next = UiButton.new("Show me", true)
		_next.tall = Style.CONTROL_HEIGHT * 1.2
		_next.font_size = Style.T_LEDE
		_next.tint = 3
		_next.pressed.connect(_on_next)
		add_child(_next)
		_along = UiButton.new("Fold along")
		_along.toggle_mode = true
		_along.tint = 1
		_along.toggled.connect(func(on: bool) -> void:
			if Profile.current != null:
				Profile.current.fold_along = on
			queue_redraw()
		)
		add_child(_along)
		_launch = UiButton.new("Launch it", true)
		_launch.tall = Style.CONTROL_HEIGHT * 1.2
		_launch.font_size = Style.T_LEDE
		_launch.tint = 3
		_launch.pressed.connect(func() -> void: book.launch_requested.emit(_fold))
		add_child(_launch)
		_save = UiButton.new("Save page")
		_save.pressed.connect(_on_save)
		add_child(_save)
		for id: StringName in book.tuning.folds:
			var fold_it: UiButton = UiButton.new("Fold it", true)
			fold_it.tint = 3
			fold_it.pressed.connect(show_fold.bind(id))
			add_child(fold_it)
			var launch: UiButton = UiButton.new("Launch", true)
			launch.tint = 3
			launch.pressed.connect(func() -> void: book.launch_requested.emit(id))
			add_child(launch)
			var steps: UiButton = UiButton.new("Steps")
			steps.pressed.connect(show_fold.bind(id))
			add_child(steps)
			_cards[id] = [fold_it, launch, steps]
		resized.connect(refresh)

	func restyle() -> void:
		queue_redraw()

	func show_contents() -> void:
		_stop()
		_fold = &""
		refresh()

	func show_fold(id: StringName, step: int = 0, is_done: bool = false) -> void:
		_fold = id
		_saved = ""
		_along.set_pressed_no_signal(Profile.current == null or Profile.current.fold_along)
		_show_step(step, is_done)

	func _go_back() -> void:
		if _fold.is_empty():
			book.closed.emit()
		else:
			show_contents()

	func _steps() -> Array:
		return OrigamiSteps.steps(_fold)

	func _show_step(step: int, is_done: bool = false) -> void:
		_stop()
		_step = clampi(step, 0, _steps().size() - 1)
		_did = is_done
		done = 1.0 if is_done else 0.0
		if is_done:
			_step_done()
		refresh()

	func _stop() -> void:
		if _moving != null:
			_moving.kill()
			_moving = null
		_dragging = false
		_pressed_at = Vector2.INF

	func _on_next() -> void:
		if _moving != null and _moving.is_running():
			return
		if not _did:
			_carry(1.0)
		elif _step < _steps().size() - 1:
			_show_step(_step + 1)

	## Moves the paper the rest of the way through the step, or back to where it started.
	func _carry(to: float) -> void:
		_stop()
		var step: Dictionary = _steps()[_step]
		var whole: float = 0.7 if step.has("fold") or step.has("crease") else 1.1
		_moving = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_moving.tween_property(self, ^"done", to, maxf(whole * absf(to - done), 0.05))
		if to < 1.0:
			return
		if step.has("crease"):
			# A crease is folded, pressed, and opened again.
			_moving.tween_interval(0.25)
			_moving.tween_property(self, ^"done", 0.0, whole * 0.8)
		_moving.tween_callback(func() -> void:
			_did = true
			done = 1.0
			_step_done()
			refresh()
		)

	func _step_done() -> void:
		var last: bool = _step == _steps().size() - 1
		if last:
			if Profile.current != null and not Profile.current.folded.has(_fold):
				Profile.current.folded[_fold] = true
				Profile.current.save()
			return
		if not _along.button_pressed:
			# Nobody is folding along: straight on to the next step.
			_moving = create_tween()
			_moving.tween_interval(0.45)
			_moving.tween_callback(func() -> void: _show_step(_step + 1))

	func _on_save() -> void:
		_saved = "Saving."
		queue_redraw()
		var where: String = await book.save_page(_fold)
		if where.is_empty():
			_saved = "It could not be saved."
		else:
			_saved = "Saved as %s in %s." % [where.get_file(), where.get_base_dir()]
		queue_redraw()

	# Layout.

	func _page() -> Rect2:
		var wide: float = minf(OrigamiBook.PAGE_MAX, size.x - Style.GUTTER * 2.0)
		return Rect2((size.x - wide) * 0.5, 0.0, wide, size.y)

	func _head() -> Rect2:
		var page: Rect2 = _page()
		return Rect2(page.position.x, 84.0 * Style.U, page.size.x, 92.0 * Style.U)

	func _card(index: int) -> Rect2:
		var page: Rect2 = _page()
		var count: int = maxi(book.tuning.folds.size(), 1)
		var gap: float = Style.GRID_GAP * 0.7
		var wide: float = (page.size.x - gap * float(count - 1)) / float(count)
		var top: float = _head().end.y + 74.0 * Style.U
		return Rect2(page.position.x + float(index) * (wide + gap), top, wide, minf(CARD_HIGH, size.y - top - Style.GUTTER))

	func _table() -> Rect2:
		var page: Rect2 = _page()
		var top: float = _head().end.y + Style.GRID_GAP
		return Rect2(page.position.x, top, page.size.x * 0.56, size.y - top - Style.GUTTER)

	func _side() -> Rect2:
		var page: Rect2 = _page()
		var table: Rect2 = _table()
		var left: float = table.end.x + Style.GRID_GAP
		return Rect2(left, table.position.y, page.end.x - left, table.size.y)

	func _place() -> Transform2D:
		return OrigamiSteps.onto_step(_fold, _step, _table().grow(-58.0 * Style.U))

	## Shows the buttons this page needs, puts them in their places and draws the page again.
	func refresh() -> void:
		if _back == null or book == null or book.tuning == null:
			return
		var page: Rect2 = _page()
		var open: bool = not _fold.is_empty()
		_back.text = "← Book" if open else "← Bench"
		_back.size = _back.get_combined_minimum_size()
		_back.position = Vector2(page.position.x, 22.0 * Style.U)
		var index: int = 0
		for id: StringName in _cards:
			var buttons: Array = _cards[id]
			var has: bool = not open and book.has_page(id)
			var folded: bool = has and book.has_folded(id)
			(buttons[0] as UiButton).visible = has and not folded
			(buttons[1] as UiButton).visible = folded
			(buttons[2] as UiButton).visible = folded
			var card: Rect2 = _card(index)
			var inner: Rect2 = card.grow(-Style.SHEET_PAD * 0.8)
			var gap: float = Style.CHIP_GAP * 0.7
			var low: float = inner.end.y - Style.BUTTON_HEIGHT
			_put(buttons[0], Rect2(inner.position.x, low, inner.size.x, Style.BUTTON_HEIGHT))
			_put(buttons[1], Rect2(inner.position.x, low, (inner.size.x - gap) * 0.56, Style.BUTTON_HEIGHT))
			_put(buttons[2], Rect2(inner.position.x + (inner.size.x - gap) * 0.56 + gap, low, (inner.size.x - gap) * 0.44, Style.BUTTON_HEIGHT))
			index += 1
		var last: bool = open and _step == _steps().size() - 1
		var finished: bool = last and _did
		_prev.visible = open
		_next.visible = open and not finished
		_along.visible = open and not finished
		_launch.visible = finished
		_save.visible = open
		if open:
			var side: Rect2 = _side().grow(-Style.SHEET_PAD)
			_prev.disabled = _step == 0
			_prev.modulate.a = 0.4 if _step == 0 else 1.0
			_next.text = "Next" if _did else "Show me"
			var low: float = side.end.y - _next.tall
			_prev.size = Vector2(_prev.get_combined_minimum_size().x, Style.BUTTON_HEIGHT)
			_prev.position = Vector2(side.position.x, low + (_next.tall - Style.BUTTON_HEIGHT) * 0.5)
			for big: UiButton in [_next, _launch]:
				big.size = Vector2(maxf(big.get_combined_minimum_size().x, side.size.x * 0.42), big.tall)
				big.position = Vector2(side.end.x - big.size.x, low)
			_along.size = _along.get_combined_minimum_size()
			_along.position = Vector2(side.position.x, low - Style.GRID_GAP - _along.size.y)
			_save.size = _save.get_combined_minimum_size()
			_save.position = Vector2(side.end.x - _save.size.x, _along.position.y)
		queue_redraw()

	func _put(button: UiButton, where: Rect2) -> void:
		button.custom_minimum_size = Vector2(where.size.x, 0.0)
		button.size = where.size
		button.position = where.position

	# Drawing.

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Style.cream())
		if _fold.is_empty():
			_draw_contents()
		else:
			_draw_fold()

	func _draw_contents() -> void:
		var head: Rect2 = _head()
		Style.draw_words(self, Style.display(), Vector2(head.position.x, head.end.y - 14.0 * Style.U), "Origami book", HORIZONTAL_ALIGNMENT_LEFT, head.size.x, Style.T_PAGE, Style.ink())
		Style.draw_words(
			self, Style.sans(), Vector2(head.position.x, head.end.y + 34.0 * Style.U),
			"Fold it here, then fold it for real. Every page works with a real sheet of paper.", HORIZONTAL_ALIGNMENT_LEFT,
			head.size.x, Style.T_LEDE, Style.muted(),
		)
		var index: int = 0
		for id: StringName in book.tuning.folds:
			_draw_card(id, book.tuning.folds[id], _card(index), Style.tint(index))
			index += 1

	func _draw_card(id: StringName, fold: OrigamiFold, card: Rect2, tint_index: int) -> void:
		var has: bool = book.has_page(id)
		Style.draw_box(self, card, Style.pale(tint_index) if has else Style.paper(), Style.RADIUS_SHEET, Color.TRANSPARENT if has else Style.line(), Style.STROKE_FINE)
		var inner: Rect2 = card.grow(-Style.SHEET_PAD * 0.8)
		var picture: Rect2 = Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.34))
		var ink: Color = Style.INK_ON_PASTEL if has else Style.ink()
		var soft: Color = Style.soft(tint_index) if has else Style.muted()
		var pen: float = picture.end.y + Style.T_CARD * 1.05
		if has:
			var states: Array = OrigamiSteps.states(id)
			var paper: PaperSheet = states[states.size() - 1]
			var box: Rect2 = paper.bounds()
			var scale_by: float = minf(picture.size.x / box.size.x, picture.size.y / box.size.y) * 0.9
			var middle: Vector2 = box.get_center()
			var place: Transform2D = Transform2D(
				Vector2(scale_by, 0.0), Vector2(0.0, -scale_by), picture.get_center() - Vector2(middle.x, -middle.y) * scale_by
			)
			OrigamiSteps.draw_paper(self, paper, place, Style.STROKE_FINE)
			Style.note(self, picture, "picture of the %s" % fold.display_name.to_lower())
			Style.draw_words(self, Style.display(), Vector2(inner.position.x, pen), fold.display_name, HORIZONTAL_ALIGNMENT_LEFT, inner.size.x, Style.T_CARD, ink)
			Style.draw_label(self, Vector2(inner.position.x, pen + Style.T_LABEL * 1.5), "From a square" if fold.from_a_square else "From a whole sheet", soft)
			Style.draw_lines(
				self, Style.sans(), Vector2(inner.position.x, pen + Style.T_LABEL * 1.5 + Style.T_CAPTION * 1.7), fold.blurb,
				HORIZONTAL_ALIGNMENT_LEFT, inner.size.x, Style.T_CAPTION, 5, ink,
			)
		else:
			# A torn stub where the page was.
			var stub: Rect2 = Rect2(picture.get_center() - Vector2(picture.size.y * 0.36, picture.size.y * 0.45), Vector2(picture.size.y * 0.72, picture.size.y * 0.9))
			var torn: PackedVector2Array = PackedVector2Array([stub.position, Vector2(stub.end.x, stub.position.y)])
			for tooth: int in 9:
				torn.append(Vector2(stub.end.x - stub.size.x * float(tooth) / 8.0, stub.end.y - (stub.size.y * 0.5 if tooth % 2 == 0 else stub.size.y * 0.38) + stub.size.y * 0.06 * sin(float(tooth) * 2.4)))
			draw_colored_polygon(torn, Style.cream())
			torn.append(torn[0])
			draw_polyline(torn, Style.line(), Style.STROKE, true)
			Style.note(self, picture, "torn page")
			Style.draw_words(self, Style.display(), Vector2(inner.position.x, pen), "Torn out", HORIZONTAL_ALIGNMENT_LEFT, inner.size.x, Style.T_CARD, ink)
			var street: String = "a gutter"
			if fold.page_gutter >= 1 and fold.page_gutter <= book.tuning.gutters.size():
				street = book.tuning.gutters[fold.page_gutter - 1].display_name
				street = street.left(1).to_lower() + street.substr(1)
			Style.draw_lines(
				self, Style.sans(), Vector2(inner.position.x, pen + Style.T_CAPTION * 1.7), "This page is caught somewhere down %s." % street,
				HORIZONTAL_ALIGNMENT_LEFT, inner.size.x, Style.T_CAPTION, 5, soft,
			)

	func _draw_fold() -> void:
		var fold: OrigamiFold = book.tuning.folds[_fold]
		var steps: Array = _steps()
		var states: Array = OrigamiSteps.states(_fold)
		var step: Dictionary = steps[_step]
		var head: Rect2 = _head()
		Style.draw_words(self, Style.display(), Vector2(head.position.x, head.end.y - 14.0 * Style.U), fold.display_name, HORIZONTAL_ALIGNMENT_LEFT, head.size.x, Style.T_PAGE, Style.ink())
		var table: Rect2 = _table()
		Style.draw_box(self, table, TABLE, Style.RADIUS_BLOCK)
		Style.note(self, table.grow(-58.0 * Style.U), "the paper")
		OrigamiSteps.draw_step(self, states[_step], step, states[_step + 1], 1.0 if _did else done, _place(), Style.STROKE, not _did and not _dragging and (_moving == null or not _moving.is_running()))
		var sheet: Rect2 = _side()
		Style.draw_box(self, sheet, Style.paper(), Style.RADIUS_SHEET, Style.line(), Style.STROKE_FINE)
		var side: Rect2 = sheet.grow(-Style.SHEET_PAD)
		var last: bool = _step == steps.size() - 1
		Style.draw_label(self, Vector2(side.position.x, side.position.y + Style.T_LABEL), "Step %d of %d" % [_step + 1, steps.size()], Style.muted())
		var pen: float = side.position.y + Style.T_LABEL * 1.6 + Style.T_LEDE * 1.25
		var says: String = step["say"]
		Style.draw_lines(self, Style.sans(), Vector2(side.position.x, pen), says, HORIZONTAL_ALIGNMENT_LEFT, side.size.x, Style.T_LEDE, 8, Style.ink())
		pen += Style.sans().get_multiline_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, side.size.x, Style.T_LEDE).y + Style.T_BODY * 1.1
		var hint: String = ""
		if last and _did:
			hint = "That is a %s. Now fold a real one, and launch this one." % fold.display_name.to_lower()
		elif _did:
			hint = "Now do it with your paper. Then press Next."
		elif step.has("fold") or step.has("crease"):
			hint = "Drag the yellow corner to the ring. Or press Show me."
		else:
			hint = "Press Show me to see it."
		Style.draw_lines(self, Style.sans(), Vector2(side.position.x, pen), hint, HORIZONTAL_ALIGNMENT_LEFT, side.size.x, Style.T_BODY, 3, Style.muted())
		# What the switch does, beside it, and where a saved page went, over it.
		if _along.visible:
			var beside: float = _along.position.x + _along.size.x + Style.CHIP_GAP
			var room: float = _save.position.x - Style.CHIP_GAP - beside
			var about: String = "Waits for you at each step." if _along.button_pressed else "Goes straight on."
			if Style.sans().get_string_size(about, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x <= room:
				Style.draw_words(
					self, Style.sans(), Vector2(beside, _along.position.y + _along.size.y * 0.5 + Style.T_CAPTION * 0.35), about,
					HORIZONTAL_ALIGNMENT_LEFT, room, Style.T_CAPTION, Style.muted(),
				)
		if not _saved.is_empty():
			Style.draw_lines(
				self, Style.sans(), Vector2(side.position.x, _along.position.y - Style.T_CAPTION * 2.9), _saved, HORIZONTAL_ALIGNMENT_LEFT,
				side.size.x, Style.T_CAPTION, 2, Style.muted(),
			)

	# The corner.

	func _gui_input(event: InputEvent) -> void:
		if _fold.is_empty() or _did or (_moving != null and _moving.is_running()):
			return
		var step: Dictionary = _steps()[_step]
		var ends: Array = OrigamiSteps.handle(step)
		var place: Transform2D = _place()
		var button: InputEventMouseButton = event as InputEventMouseButton
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if button != null and button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				if not _table().has_point(button.position):
					return
				_pressed_at = button.position
				_dragging = ends[0] != Vector2.INF and button.position.distance_to(place * (ends[0] as Vector2)) <= GRAB
				queue_redraw()
			elif _pressed_at != Vector2.INF:
				var clicked: bool = button.position.distance_to(_pressed_at) <= CLICK
				_pressed_at = Vector2.INF
				_dragging = false
				# A click on the paper does the step. A corner let go past half way goes the rest.
				_carry(1.0 if clicked or done > 0.5 else 0.0)
			accept_event()
		elif motion != null and _dragging:
			var from: Vector2 = place * (ends[0] as Vector2)
			var to: Vector2 = place * (ends[1] as Vector2)
			done = clampf((motion.position - from).dot(to - from) / maxf((to - from).length_squared(), 1.0), 0.0, 1.0)
			accept_event()
