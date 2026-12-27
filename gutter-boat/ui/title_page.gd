class_name TitlePage
extends CanvasLayer
## The club's front page, and the page of gutters behind it, in the style
## guide's look: a cream page, the mark and the name in the top bar, one
## big title with one italic coral word and a squiggle under it, and four
## pastel tiles to press. The gutters page has a page head and a card for
## each street.
##
## While it is up the gutter behind it is not drawn.

## Launch the boat on the bench down the gutter being sailed.
signal sail_requested
## Go to the build bench.
signal build_requested
## Sail this gutter, counting from 0. One past the last is the kid's own.
signal gutter_picked(index: int)
## Go and make a gutter.
signal design_requested
## Go and look at the boats that have been kept.
signal hall_requested
## Somebody sat down to play: this is their name.
signal player_picked(who: String)

enum Page { HOME, GUTTERS, PLAYERS }

const NAME: String = "Rainy Day Regatta Club"
## The widest the page content gets, and where the top bar sits.
const PAGE_MAX: float = 1200.0 * Style.U
## The page of gutters is wider, to get five cards across.
const PAGE_WIDE: float = 1400.0 * Style.U
const BAR_TOP: float = 22.0 * Style.U

var tuning: Tuning
## The kid's own gutter, if one has been made.
var own_gutter: Gutter = null
## The path a gutter follows when it does not bring its own: the one drawn in the street scene.
var home_path: Curve3D = null

var _page: Page = Page.HOME
var _gutter_index: int = 0
var _opened: Dictionary[StringName, bool] = {}
var _canvas: TitleCanvas = null
var _tiles: Array[UiTile] = []
var _cards: Array[UiTile] = []
var _back: UiButton = null
var _theme: UiButton = null
var _quit: UiButton = null
var _who: UiButton = null
var _name_sheet: NameSheet = null


func _ready() -> void:
	layer = 30
	_canvas = TitleCanvas.new()
	_canvas.page = self
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_canvas)
	_canvas.add_to_group(Style.STYLED)

	_theme = UiButton.new("Dark")
	_theme.pressed.connect(func() -> void: Style.switch(get_tree(), not Style.dark))
	_canvas.add_child(_theme)
	_quit = UiButton.new("Hold to stop")
	_quit.hold = true
	_quit.tall = Style.CONTROL_HEIGHT
	_quit.held.connect(func() -> void: get_tree().quit())
	_canvas.add_child(_quit)
	_back = UiButton.new("← Back")
	_back.pressed.connect(show_page.bind(Page.HOME))
	_canvas.add_child(_back)
	_who = UiButton.new("")
	_who.tint = 3
	_who.pressed.connect(show_page.bind(Page.PLAYERS))
	_canvas.add_child(_who)

	var made: Array[Array] = [
		["Sail", Shapes.Kind.BOAT, "Sail", func() -> void: sail_requested.emit()],
		["Build", Shapes.Kind.BOXES, "Build", func() -> void: build_requested.emit()],
		["Gutters", Shapes.Kind.BARS, "Open", show_page.bind(Page.GUTTERS)],
		["Hall of fame", Shapes.Kind.DROP, "Visit", func() -> void: hall_requested.emit()],
		["Make a gutter", Shapes.Kind.BEND, "Make", func() -> void: design_requested.emit()],
		["Players", Shapes.Kind.DOOR, "Swap", show_page.bind(Page.PLAYERS)],
	]
	for index: int in made.size():
		var tile: UiTile = UiTile.new()
		tile.heading = made[index][0]
		tile.shape = made[index][1]
		tile.action = made[index][2]
		tile.tint = Style.tint(index)
		tile.index = index
		tile.arrives_after = 0.25 + 0.07 * float(index)
		tile.pressed.connect(made[index][3] as Callable)
		_canvas.add_child(tile)
		_tiles.append(tile)
	_name_sheet = NameSheet.new()
	_canvas.add_child(_name_sheet)
	_name_sheet.named.connect(_on_named)
	_canvas.resized.connect(_lay_out)
	visible = false


func is_open() -> bool:
	return visible


## Puts the page up.
func open(gutter_index: int, opened: Dictionary[StringName, bool]) -> void:
	_gutter_index = gutter_index
	_opened = opened
	visible = true
	get_viewport().disable_3d = true
	show_page(Page.HOME)
	_canvas.arrive()
	if Profile.current.name.is_empty():
		ask_name(false)


## Asks who is playing. The very first player cannot put the sheet away.
func ask_name(can_drop: bool = true) -> void:
	_name_sheet.ask(
		"Who is playing?", "Type your name. The club keeps a book for each player.", "", "That is me", "Skipper", Callable(),
		can_drop,
	)


func _on_named(who: String) -> void:
	player_picked.emit(who)


## How wide the page's content is.
func page_wide(across: float) -> float:
	return minf(PAGE_WIDE if _page == Page.GUTTERS else PAGE_MAX, across - Style.GUTTER * 2.0)


func close() -> void:
	if not visible:
		return
	visible = false
	get_viewport().disable_3d = false


func show_page(page: Page) -> void:
	_page = page
	_canvas.shown = page
	var here: Gutter = _gutter(_gutter_index)
	var where: String = "the gutter" if here == null else _lower_first(here.display_name)
	_tiles[0].line = "Take the boat on your bench down %s." % where
	_tiles[1].line = "Twigs, bottle caps and string. Make it float."
	_tiles[2].line = "%d of %d open. Reach the drain to open the next." % [
		_opened.size(), tuning.gutters.size(),
	]
	var player: Profile = Profile.current
	var kept: int = player.hall.size()
	_tiles[3].line = "No boats kept yet. Keep one from the bench." if kept == 0 else (
		"%d of your boats float here. Sail one again or scrap it." % kept if kept > 1 else "One boat floats here. Sail it again or scrap it."
	)
	var needed: int = mini(tuning.gutters_for_maker, tuning.gutters.size())
	var to_go: int = maxi(needed - player.cleared.size(), 0)
	_tiles[4].disabled = to_go > 0
	_tiles[4].action = "Make" if to_go == 0 else "Shut"
	_tiles[4].line = "Bend it, tip it and fill it with trouble." if to_go == 0 else (
		"Reach the end of %d gutters to open this. %d to go." % [needed, to_go]
	)
	_tiles[5].line = "%s is playing. Each player has their own book." % ("Nobody" if player.name.is_empty() else player.name)
	_who.text = "%s: %d cred" % [player.name, player.cred]
	_who.visible = not player.name.is_empty()
	for tile: UiTile in _tiles:
		tile.visible = page == Page.HOME
	_back.visible = page != Page.HOME
	_build_cards()
	_lay_out()
	_canvas.queue_redraw()


func _gutter(index: int) -> Gutter:
	if index >= 0 and index < tuning.gutters.size():
		return tuning.gutters[index]
	return own_gutter


## A card for each street, and one for the kid's own if there is one.
func _build_cards() -> void:
	for card: UiTile in _cards:
		card.queue_free()
	_cards.clear()
	if _page == Page.PLAYERS:
		_build_player_cards()
	if _page != Page.GUTTERS:
		return
	var player: Profile = Profile.current
	for index: int in tuning.gutters.size():
		var gutter: Gutter = _gutter(index)
		var card: UiTile = UiTile.new()
		card.card = true
		card.tint = Style.tint(index)
		card.heading = gutter.display_name
		card.line = gutter.blurb
		card.arrives_after = 0.07 * float(index)
		var is_open_now: bool = _opened.has(gutter.id)
		card.status_ok = is_open_now
		if player.cleared.has(gutter.id) and player.best.has(gutter.id):
			card.status = "Cleared in %d s" % int(round(player.best[gutter.id]))
		elif index == _gutter_index:
			card.status = "You are here"
		elif is_open_now:
			card.status = "Open"
		else:
			card.status = "Shut"
			card.disabled = true
		var path: Curve3D = gutter.path if gutter.path != null else home_path
		if path != null:
			var long: float = path.get_baked_length()
			var drop: float = path.get_point_position(0).y - path.get_point_position(path.point_count - 1).y
			card.tags = PackedStringArray(["%d m" % int(round(long)), "%.1f%%" % (drop / maxf(long, 1.0) * 100.0)])
		var prize: BoatPart = tuning.parts.get(gutter.prize) as BoatPart
		if prize != null:
			card.tags.append(("Won: %s" if player.cleared.has(gutter.id) else "Wins %s") % Pocket.some(prize))
		card.pressed.connect(func() -> void: gutter_picked.emit(index))
		_canvas.add_child(card)
		_cards.append(card)


## A card for everyone the club keeps a book for, and one for somebody new.
func _build_player_cards() -> void:
	var everyone: Array[Dictionary] = Profile.everyone()
	for index: int in mini(everyone.size(), 5):
		var who: Dictionary = everyone[index]
		var card: UiTile = UiTile.new()
		card.card = true
		card.tint = clampi(who[&"tint"] as int, 1, 4)
		card.heading = who[&"name"]
		card.line = "%s. %d street cred." % [Profile.rank_for(who[&"cred"] as int, tuning), who[&"cred"] as int]
		card.tags = PackedStringArray(["%d of %d gutters" % [who[&"cleared"] as int, tuning.gutters.size()], "%d kept" % (who[&"boats"] as int)])
		card.arrives_after = 0.07 * float(index)
		var is_playing: bool = (who[&"name"] as String) == Profile.current.name
		card.status = "Playing now" if is_playing else "Play"
		card.status_ok = true
		var name: String = who[&"name"]
		card.pressed.connect(func() -> void:
			if is_playing:
				show_page(Page.HOME)
			else:
				player_picked.emit(name)
		)
		_canvas.add_child(card)
		_cards.append(card)
	var new: UiTile = UiTile.new()
	new.card = true
	new.tint = Style.tint(_cards.size())
	new.heading = "Somebody new"
	new.line = "Start a book of your own: your gutters, your parts, your boats."
	new.status = "Add a player"
	new.status_ok = false
	new.arrives_after = 0.07 * float(_cards.size())
	new.pressed.connect(ask_name)
	_canvas.add_child(new)
	_cards.append(new)
	# The sheet stays on top of the cards.
	_canvas.move_child(_name_sheet, -1)


func _lay_out() -> void:
	if _canvas == null:
		return
	var page: Vector2 = _canvas.size
	var wide: float = page_wide(page.x)
	var left: float = (page.x - wide) * 0.5
	# The top bar: the theme button and the hold button at the right.
	_quit.size = _quit.get_combined_minimum_size()
	_quit.position = Vector2(left + wide - _quit.size.x, BAR_TOP)
	_theme.text = "Light" if Style.dark else "Dark"
	_theme.size = _theme.get_combined_minimum_size()
	_theme.position = Vector2(
		_quit.position.x - Style.GRID_GAP - _theme.size.x, BAR_TOP + (Style.CONTROL_HEIGHT - Style.BUTTON_HEIGHT) * 0.5
	)
	_back.size = _back.get_combined_minimum_size()
	_back.position = Vector2(left, BAR_TOP + Style.CONTROL_HEIGHT + Style.GRID_GAP)
	_who.size = _who.get_combined_minimum_size()
	_who.position = Vector2(_theme.position.x - Style.GRID_GAP - _who.size.x, _theme.position.y)
	# Tiles, three across.
	var tile_wide: float = (wide - Style.GRID_GAP * 2.0) / 3.0
	var tiles_top: float = TitleCanvas.TILES_TOP
	var tile_high: float = (page.y - tiles_top - Style.GUTTER - Style.GRID_GAP) * 0.5
	for index: int in _tiles.size():
		@warning_ignore("integer_division")
		var row: int = index / 3
		_tiles[index].position = Vector2(
			left + float(index % 3) * (tile_wide + Style.GRID_GAP), tiles_top + float(row) * (tile_high + Style.GRID_GAP)
		)
		_tiles[index].size = Vector2(tile_wide, tile_high)
	# Cards under the page head: five across for the gutters, three for the players.
	var across: int = 5 if _page == Page.GUTTERS else 3
	var gap: float = Style.GRID_GAP * (0.7 if across > 3 else 1.0)
	var card_wide: float = (wide - gap * float(across - 1)) / float(across)
	var cards_top: float = TitleCanvas.HEAD_TOP + TitleCanvas.HEAD_HIGH + Style.GRID_GAP
	var card_high: float = (page.y - cards_top - Style.GUTTER - gap) * 0.5
	for index: int in _cards.size():
		@warning_ignore("integer_division")
		var row: int = index / across
		_cards[index].position = Vector2(left + float(index % across) * (card_wide + gap), cards_top + float(row) * (card_high + gap))
		_cards[index].size = Vector2(card_wide, card_high)


func _lower_first(words: String) -> String:
	return words.left(1).to_lower() + words.substr(1)


## The page itself: everything on it that is not a button.
class TitleCanvas:
	extends Control

	const TILES_TOP: float = 960.0
	const HEAD_TOP: float = 150.0 * Style.U
	const HEAD_HIGH: float = 104.0 * Style.U

	var page: TitlePage = null
	var shown: TitlePage.Page = TitlePage.Page.HOME
	## How much of the squiggle has drawn itself, 0 to 1.
	var _drawn: float = 0.0
	var _float: float = 0.0
	var _title: Font = null
	var _title_italic: Font = null

	func _ready() -> void:
		_title = _spaced(Style.display(144.0, 650.0))
		_title_italic = _spaced(Style.display_italic(144.0, 500.0))

	func _spaced(face: Font) -> Font:
		var tight: FontVariation = (face as FontVariation).duplicate() as FontVariation
		tight.spacing_glyph = int(-0.045 * float(Style.T_TITLE))
		return tight

	func restyle() -> void:
		page._lay_out()
		queue_redraw()

	## The squiggle draws itself a moment after the page opens.
	func arrive() -> void:
		_drawn = 0.0
		var draw: Tween = create_tween()
		draw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		draw.tween_interval(0.35)
		draw.tween_method(func(value: float) -> void: _drawn = value, 0.0, 1.0, 0.9).set_trans(Tween.TRANS_QUART).set_ease(
			Tween.EASE_OUT
		)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_float = fmod(_float + delta / 6.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Style.cream())
		var wide: float = page.page_wide(size.x)
		var left: float = (size.x - wide) * 0.5
		_draw_bar(left)
		if shown == TitlePage.Page.HOME:
			_draw_hero()
		else:
			_draw_head(Rect2(left, HEAD_TOP, wide, HEAD_HIGH))

	## The mark and the name, at the left of the top bar.
	func _draw_bar(left: float) -> void:
		var across: float = 40.0 * Style.U
		var top: float = TitlePage.BAR_TOP + (Style.CONTROL_HEIGHT - across) * 0.5
		TitlePage.draw_mark(self, Rect2(left, top, across, across))
		var pen: Vector2 = Vector2(left + across + Style.CHIP_GAP * 1.4, top + across * 0.5 + Style.T_PANEL * 0.33)
		var plain: Font = Style.display(27.0)
		var slanted: Font = Style.display_italic(27.0)
		for piece: Array in [["Rainy Day ", plain, Style.ink()], ["Regatta", slanted, Style.coral()], [" Club", plain, Style.ink()]]:
			Style.draw_words(self, piece[1] as Font, pen, piece[0] as String, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_PANEL, piece[2] as Color)
			pen.x += (piece[1] as Font).get_string_size(piece[0] as String, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_PANEL).x

	## The one title, its squiggle, the line under it and the floating bits.
	func _draw_hero() -> void:
		var big: int = Style.T_TITLE
		var middle: float = size.x * 0.5
		var first: String = "Rainy Day"
		var first_wide: float = _title.get_string_size(first, HORIZONTAL_ALIGNMENT_LEFT, -1.0, big).x
		var base: float = 192.0 * Style.U
		Style.draw_words(self, _title, Vector2(middle - first_wide * 0.5, base), first, HORIZONTAL_ALIGNMENT_LEFT, -1.0, big, Style.ink())
		var slanted: String = "Regatta"
		var rest: String = " Club"
		var slanted_wide: float = _title_italic.get_string_size(slanted, HORIZONTAL_ALIGNMENT_LEFT, -1.0, big).x
		var rest_wide: float = _title.get_string_size(rest, HORIZONTAL_ALIGNMENT_LEFT, -1.0, big).x
		var from: float = middle - (slanted_wide + rest_wide) * 0.5
		base += float(big) * 0.9
		Style.draw_squiggle(
			self, Vector2(from - slanted_wide * 0.02, base + float(big) * 0.12), slanted_wide * 1.04, 9.0 * Style.U * 0.8, _drawn
		)
		Style.draw_words(self, _title_italic, Vector2(from, base), slanted, HORIZONTAL_ALIGNMENT_LEFT, -1.0, big, Style.coral())
		Style.draw_words(self, _title, Vector2(from + slanted_wide, base), rest, HORIZONTAL_ALIGNMENT_LEFT, -1.0, big, Style.ink())
		# The line under the title: muted, with the key words in ink.
		var pieces: Array[Array] = [
			["Build a little ", false], ["boat", true], [", sail it down the ", false], ["gutter", true],
			[" and see what the ", false], ["rain", true], [" does.", false],
		]
		var plain: Font = Style.sans()
		var strong: Font = Style.sans(600.0)
		var lede_wide: float = 0.0
		for piece: Array in pieces:
			lede_wide += (strong if piece[1] else plain).get_string_size(piece[0] as String, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_LEDE).x
		var pen: Vector2 = Vector2(middle - lede_wide * 0.5, base + 56.0 * Style.U)
		for piece: Array in pieces:
			var face: Font = strong if piece[1] else plain
			Style.draw_words(
				self, face, pen, piece[0] as String, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_LEDE,
				Style.ink() if piece[1] else Style.muted(),
			)
			pen.x += face.get_string_size(piece[0] as String, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_LEDE).x
		# Four small shapes float either side of the title, clear of the words.
		var bits: Array[Array] = [
			[0.09, 140.0 * Style.U, 86.0, Style.pale2(3), -1.0], [0.13, 270.0 * Style.U, 58.0, Style.pale2(2), -3.0],
			[0.9, 150.0 * Style.U, 96.0, Style.pale2(1), -2.0], [0.87, 280.0 * Style.U, 64.0, Style.pale2(4), -4.5],
		]
		for index: int in bits.size():
			var bit: Array = bits[index]
			var swing: float = sin((_float - (bit[4] as float) / 6.0) * TAU)
			Shapes.draw_bit(
				self, index, Vector2(size.x * (bit[0] as float), (bit[1] as float) - 14.0 * Style.U * (swing * 0.5 + 0.5)),
				(bit[2] as float) * Style.U, bit[3] as Color, deg_to_rad(8.0) * (swing * 0.5 + 0.5),
			)

	## The page head: a pastel block with the heading, one line and the shape.
	func _draw_head(block: Rect2) -> void:
		var is_gutters: bool = shown == TitlePage.Page.GUTTERS
		var tint: int = 3 if is_gutters else 2
		Style.draw_box(self, block, Style.pale(tint), Style.RADIUS_BLOCK)
		var title: Font = Style.display(54.0)
		var at: Vector2 = block.position + Vector2(Style.BLOCK_PAD * 1.2, block.size.y * 0.5 + Style.T_PAGE * 0.12)
		Style.draw_words(self, title, at, "Gutters" if is_gutters else "Players", HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_PAGE, Style.INK_ON_PASTEL)
		Style.draw_words(
			self, Style.sans(), at + Vector2(0.0, 25.0 * Style.U),
			"Every street runs its own way. Reach the drain to open the next." if is_gutters else
			"Each player has their own gutters, parts, boats and street cred.",
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(18.0 * Style.U), Style.soft(tint),
		)
		var across: float = block.size.y - Style.BLOCK_PAD
		var bob: float = sin(_float * TAU) * 5.0 * Style.U
		Shapes.draw(
			self, Shapes.Kind.BARS if is_gutters else Shapes.Kind.DOOR,
			Rect2(block.end - Vector2(Style.BLOCK_PAD * 1.4 + across, Style.BLOCK_PAD * 0.5 + across - bob), Vector2(across, across)),
			Style.lit(tint), Style.INK_ON_PASTEL, Style.PAPER_ON_PASTEL, deg_to_rad(3.0) * sin(_float * TAU),
		)


## The mark: four overlapping circles in four pastels, with R and C drawn
## on top in ink with round caps.
static func draw_mark(canvas: CanvasItem, where: Rect2) -> void:
	var unit: float = where.size.x / 64.0
	var centres: Array[Vector2] = [Vector2(21.0, 21.0), Vector2(43.0, 21.0), Vector2(21.0, 43.0), Vector2(43.0, 43.0)]
	for index: int in 4:
		canvas.draw_circle(where.position + centres[index] * unit, 19.0 * unit, Style.MARK[index])
	var thick: float = 6.25 * unit
	var ink: Color = Style.INK_ON_PASTEL
	# R: a stem, a bowl and a leg.
	var stem: PackedVector2Array = PackedVector2Array([Vector2(16.0, 44.0), Vector2(16.0, 20.5)])
	var bowl: PackedVector2Array = PackedVector2Array()
	for step: int in 13:
		var angle: float = -PI * 0.5 + PI * float(step) / 12.0
		bowl.append(Vector2(20.5 + cos(angle) * 7.0, 26.5 + sin(angle) * 6.0))
	bowl.insert(0, Vector2(16.0, 20.5))
	bowl.append(Vector2(16.0, 32.5))
	var leg: PackedVector2Array = PackedVector2Array([Vector2(21.0, 32.5), Vector2(28.5, 44.0)])
	# C: most of a circle, open to the right.
	var curve: PackedVector2Array = PackedVector2Array()
	for step: int in 21:
		var angle: float = deg_to_rad(52.0) + deg_to_rad(256.0) * float(step) / 20.0
		curve.append(Vector2(43.5 + cos(angle) * 9.5, 32.0 + sin(angle) * 11.5))
	for stroke: PackedVector2Array in [stem, bowl, leg, curve]:
		var placed: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in stroke:
			placed.append(where.position + point * unit)
		canvas.draw_polyline(placed, ink, thick, true)
		canvas.draw_circle(placed[0], thick * 0.5, ink)
		canvas.draw_circle(placed[placed.size() - 1], thick * 0.5, ink)
