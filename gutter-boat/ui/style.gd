class_name Style
extends RefCounted
## The look of everything flat on the screen: the title page, the menus,
## the bench's trays and the panels over the gutter. It is the CX Hub style
## guide, carried over from the web to the game: a cream page, ink
## outlines, big soft pastel blocks, one chunky shape a block, Fraunces
## with some wobble for headings, DM Sans for the rest, hard shadows that
## only show when something lifts, and nothing blurred or graded.
##
## Every colour, size and corner here is one of the guide's tokens, under
## the guide's name. Sizes are the guide's pixels times [constant U], which
## is what one of its pixels comes to on the 3840 by 2160 base.

## One of the guide's pixels, in ours.
const U: float = 2.6

## Colours that are the same in both themes.
const INK_ON_PASTEL: Color = Color("1f1b16")
const PAPER_ON_PASTEL: Color = Color("fffdf8")
const MUTED_ON_PASTEL: Color = Color("6b6359")
const LINE_ON_PASTEL: Color = Color("e6dcc9")
const SQUIGGLE: Color = Color("f3b63a")
const HIGHLIGHT: Color = Color("fbe08a")
const HEART: Color = Color("f0486a")
const OK_SOFT: Color = Color("cfe9da")
const OK_TEXT: Color = Color("1a6b42")
const WAIT_SOFT: Color = Color("fbd0bd")
const WAIT_TEXT: Color = Color("a83512")
const GOLD: Color = Color("f7d877")
const SILVER: Color = Color("e3ded3")
const BRONZE: Color = Color("f6b59b")
const MUD: Color = Color("d9c6b0")

## The tints: the block, a deeper pastel, and the strong one. 0 is the home
## tint, 1 to 4 are yellow, coral, blue and violet.
const TINTS: Array[Array] = [
	[Color("fbe3d6"), Color("f8d2bf"), Color("f0643c")],
	[Color("fbe6a2"), Color("f7d877"), Color("e39a12")],
	[Color("fbd0bd"), Color("f6b59b"), Color("e5582e")],
	[Color("c9e3f7"), Color("a9d2f3"), Color("2f7fd0")],
	[Color("dfd3f8"), Color("cdbdf3"), Color("7b56d6")],
]
## The four circles of the mark.
const MARK: Array[Color] = [Color("f9d877"), Color("f6a98a"), Color("a9d2f3"), Color("cdbdf3")]

## Type sizes.
const T_TITLE: int = 300
const T_PAGE: int = 140
const T_FIGURE: int = 114
const T_TILE: int = 94
const T_PANEL: int = 70
const T_CARD: int = 65
const T_LEDE: int = 52
const T_BODY: int = 42
const T_CONTROL: int = 40
const T_CAPTION: int = 34
const T_LABEL: int = 32

## Gaps.
const GUTTER: float = 32.0 * U
const GRID_GAP: float = 20.0 * U
const BLOCK_PAD: float = 34.0 * U
const SHEET_PAD: float = 22.0 * U
const CHIP_GAP: float = 10.0 * U
const SECTION_GAP: float = 44.0 * U

## Corners.
const RADIUS_BLOCK: float = 36.0 * U
const RADIUS_SHEET: float = 28.0 * U
const RADIUS_CONTROL: float = 24.0 * U
const RADIUS_PILL: float = 22.0 * U
const RADIUS_BUTTON: float = 20.0 * U
const RADIUS_ROW: float = 16.0 * U
const RADIUS_TAG: float = 12.0 * U

## Fixed heights and strokes.
const CONTROL_HEIGHT: float = 48.0 * U
const BUTTON_HEIGHT: float = 40.0 * U
const STROKE: float = 2.0 * U
const STROKE_FINE: float = 1.5 * U
## The hard shadows: how far down and right of the thing they sit.
const SHADOW_LIFT: Vector2 = Vector2(4.0, 5.0) * U
const SHADOW_MENU: Vector2 = Vector2(6.0, 8.0) * U

## Nodes in this group have a restyle() that is called when the theme changes.
const STYLED: StringName = &"styled"

## What a page has drawn, for the layout checks: a box, a run of words, or
## some other thing with an edge (a shape, a token).
enum Seen { BOX, WORDS, THING }

## Dark or light. The pastels are the same in both.
static var dark: bool = false

static var _fonts: Dictionary[String, Font] = {}

## Off in the game. The layout checks run from the command line turn it on,
## and then every box, shape and run of words a page draws through this
## class is written down in [member seen] as [canvas, what, where, words,
## what is wrong with it, the frame it was drawn in].
static var watching: bool = false
static var seen: Array[Array] = []


static func cream() -> Color:
	return Color("15131c") if dark else Color("faf5ea")


static func paper() -> Color:
	return Color("1f1c29") if dark else Color("fffdf8")


static func ink() -> Color:
	return Color("f7f1e4") if dark else Color("1f1b16")


static func muted() -> Color:
	return Color("aaa4b8") if dark else Color("6b6359")


static func line() -> Color:
	return Color("373346") if dark else Color("e6dcc9")


static func coral() -> Color:
	return Color("ff7d57") if dark else Color("f0643c")


static func up() -> Color:
	return Color("4cc487") if dark else Color("3aa76d")


static func hold_fill() -> Color:
	return Color("7b56d6") if dark else Color("fbd35a")


static func pale(tint: int) -> Color:
	return TINTS[tint % TINTS.size()][0]


static func pale2(tint: int) -> Color:
	return TINTS[tint % TINTS.size()][1]


static func lit(tint: int) -> Color:
	return TINTS[tint % TINTS.size()][2]


## The tint of the i-th block down a page: yellow, coral, blue, violet, and round again.
static func tint(index: int) -> int:
	return 1 + posmod(index, 4)


## Second-line text on a pastel block: ink mixed with the block's strong colour.
static func soft(tint_index: int) -> Color:
	return INK_ON_PASTEL.lerp(lit(tint_index), 0.3)


## Fraunces, soft and wonky, for headings, the brand and big figures.
## [param optical] is the size it was drawn for, in the guide's pixels.
static func display(optical: float = 54.0, weight: float = 600.0) -> Font:
	return _font("res://art/ui/fonts/Fraunces.woff2", {"wght": weight, "opsz": optical, "SOFT": 100.0, "WONK": 1.0})


## The italic, for the one coral word in a title and in the brand.
static func display_italic(optical: float = 54.0, weight: float = 500.0) -> Font:
	return _font(
		"res://art/ui/fonts/Fraunces-Italic.woff2", {"wght": weight, "opsz": optical, "SOFT": 100.0, "WONK": 1.0}
	)


## DM Sans, for everything that is not a heading or a big figure.
static func sans(weight: float = 400.0) -> Font:
	return _font("res://art/ui/fonts/DMSans.woff2", {"wght": weight, "opsz": 24.0})


static func _font(path: String, axes: Dictionary[String, float]) -> Font:
	var key: String = "%s %s" % [path, axes]
	if _fonts.has(key):
		return _fonts[key]
	var face: FontVariation = FontVariation.new()
	face.base_font = load(path) as Font
	var server: TextServer = TextServerManager.get_primary_interface()
	var coordinates: Dictionary = {}
	for axis: String in axes:
		coordinates[server.name_to_tag(axis)] = axes[axis]
	face.variation_opentype = coordinates
	_fonts[key] = face
	return face


## A filled, rounded box with an outline or without.
static func box(fill: Color, radius: float, edge: Color = Color.TRANSPARENT, stroke: float = 0.0) -> StyleBoxFlat:
	var made: StyleBoxFlat = StyleBoxFlat.new()
	made.bg_color = fill
	made.set_corner_radius_all(int(radius))
	made.corner_detail = 12
	made.anti_aliasing_size = 1.5
	if stroke > 0.0:
		made.border_color = edge
		made.set_border_width_all(int(round(stroke)))
	return made


## Outlined paper: cards, sheets, panels. Paper, a 2px ink border, a 28px corner.
static func sheet() -> StyleBoxFlat:
	var made: StyleBoxFlat = box(paper(), RADIUS_SHEET, ink(), STROKE)
	made.set_content_margin_all(SHEET_PAD)
	return made


## A pastel block: a fill, no border, a 36px corner.
static func block(tint_index: int) -> StyleBoxFlat:
	var made: StyleBoxFlat = box(pale(tint_index), RADIUS_BLOCK)
	made.set_content_margin_all(BLOCK_PAD)
	return made


## The theme the plain controls take: text in ink, in DM Sans.
static func theme() -> Theme:
	var made: Theme = Theme.new()
	made.default_font = sans()
	made.default_font_size = T_BODY
	made.set_color(&"font_color", &"Label", ink())
	made.set_color(&"default_color", &"RichTextLabel", ink())
	made.set_font(&"normal_font", &"RichTextLabel", sans())
	made.set_font(&"bold_font", &"RichTextLabel", sans(600.0))
	made.set_font_size(&"normal_font_size", &"RichTextLabel", T_BODY)
	made.set_font_size(&"bold_font_size", &"RichTextLabel", T_BODY)
	made.set_stylebox(&"panel", &"PanelContainer", sheet())
	return made


## A line of text in one of the guide's styles.
static func text(words: String, size: int = T_BODY, color: Variant = null, weight: float = 400.0) -> Label:
	var label: Label = Label.new()
	label.text = words
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override(&"font", sans(weight))
	label.add_theme_font_size_override(&"font_size", size)
	if color != null:
		label.add_theme_color_override(&"font_color", color as Color)
	return label


## A heading, in Fraunces.
static func heading(words: String, size: int = T_PAGE, color: Variant = null) -> Label:
	var label: Label = Label.new()
	label.text = words
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override(&"font", display(float(size) / U))
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_constant_override(&"line_spacing", int(-0.08 * float(size)))
	if color != null:
		label.add_theme_color_override(&"font_color", color as Color)
	return label


## A small uppercase label: a section heading or a column head.
static func label(words: String, color: Variant = null) -> Label:
	var made: Label = text(words.to_upper(), T_LABEL, muted() if color == null else color, 700.0)
	made.add_theme_constant_override(&"outline_size", 0)
	return made


## Draws a string in a small uppercase label style straight onto a canvas.
static func draw_label(canvas: CanvasItem, at: Vector2, words: String, color: Color, size: int = T_LABEL) -> void:
	var font: Font = sans(700.0)
	var pen: Vector2 = at
	# Letter-spaced by .12em, a letter at a time.
	for index: int in words.length():
		var letter: String = words[index].to_upper()
		canvas.draw_string(font, pen, letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)
		pen.x += font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x + float(size) * 0.12
	if watching and not words.is_empty():
		seen.append([
			canvas, Seen.WORDS, Rect2(at.x, at.y - float(size) * 0.72, pen.x - at.x, float(size) * 0.84), words, "",
			Engine.get_process_frames(),
		])


## How wide [method draw_label] makes a string.
static func label_width(words: String, size: int = T_LABEL) -> float:
	var font: Font = sans(700.0)
	var wide: float = 0.0
	for index: int in words.length():
		wide += font.get_string_size(words[index].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
		wide += float(size) * 0.12
	return wide


## A rounded box drawn straight onto a canvas.
static func draw_box(
	canvas: CanvasItem, where: Rect2, fill: Color, radius: float, edge: Color = Color.TRANSPARENT, stroke: float = 0.0
) -> void:
	canvas.draw_style_box(box(fill, minf(radius, minf(where.size.x, where.size.y) * 0.5), edge, stroke), where)
	if watching:
		seen.append([canvas, Seen.BOX, where, "", "", Engine.get_process_frames()])


## Writes down something a page drew that is not a box or words, for the layout checks.
static func note(canvas: CanvasItem, where: Rect2, what: String) -> void:
	if watching:
		seen.append([canvas, Seen.THING, where, what, "", Engine.get_process_frames()])


## Draws one line of words, as [method CanvasItem.draw_string] does. Pages
## use this so that the layout checks can see where their words went, and
## whether any were cut short.
static func draw_words(
	canvas: CanvasItem, font: Font, at: Vector2, words: String, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
	wide: float = -1.0, size: int = 16, color: Color = Color.WHITE,
) -> void:
	canvas.draw_string(font, at, words, align, wide, size, color)
	if not watching or words.is_empty():
		return
	var needs: float = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	var shown: float = needs if wide <= 0.0 else minf(needs, wide)
	var from: float = at.x
	if wide > 0.0 and align == HORIZONTAL_ALIGNMENT_CENTER:
		from += (wide - shown) * 0.5
	elif wide > 0.0 and align == HORIZONTAL_ALIGNMENT_RIGHT:
		from += wide - shown
	seen.append([
		canvas, Seen.WORDS, Rect2(from, at.y - float(size) * 0.72, shown, float(size) * 0.84), words,
		"cut short" if wide > 0.0 and needs > wide + 1.0 else "", Engine.get_process_frames(),
	])


## Draws words on as many lines as they need, up to [param most], as
## [method CanvasItem.draw_multiline_string] does, and notes where they went.
static func draw_lines(
	canvas: CanvasItem, font: Font, at: Vector2, words: String, align: HorizontalAlignment, wide: float, size: int,
	most: int, color: Color,
) -> void:
	canvas.draw_multiline_string(font, at, words, align, wide, size, most, color)
	if not watching or words.is_empty():
		return
	var high: float = font.get_height(size)
	var all: Vector2 = font.get_multiline_string_size(words, align, wide, size, -1)
	var lines: int = int(round(all.y / high))
	var drawn: int = lines if most <= 0 else mini(lines, most)
	seen.append([
		canvas, Seen.WORDS, Rect2(at.x, at.y - float(size) * 0.72, minf(all.x, wide), float(drawn - 1) * high + float(size) * 0.84),
		words, "" if drawn == lines else "cut short: %d lines of %d" % [drawn, lines], Engine.get_process_frames(),
	])


## How many lines words take when they are wrapped to a width.
static func lines_of(font: Font, words: String, wide: float, size: int) -> int:
	if words.is_empty():
		return 0
	return int(round(font.get_multiline_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, wide, size, -1).y / font.get_height(size)))


## A meter: a labelled bar. A pill of paper with an ink outline, filled
## from the left in the strong colour of a tint.
static func draw_meter(canvas: CanvasItem, where: Rect2, share: float, fill: Color) -> void:
	draw_box(canvas, where, paper(), where.size.y * 0.5, ink(), STROKE)
	var inside: Rect2 = where.grow(-STROKE * 2.0)
	var wide: float = inside.size.x * clampf(share, 0.0, 1.0)
	if wide >= inside.size.y * 0.5:
		draw_box(canvas, Rect2(inside.position, Vector2(wide, inside.size.y)), fill, inside.size.y * 0.5)
	elif wide > 1.0:
		canvas.draw_circle(inside.position + Vector2(inside.size.y, inside.size.y) * 0.5, wide * 0.5 + 2.0, fill)


## The hand-drawn line under the italic word in a title.
static func draw_squiggle(canvas: CanvasItem, from: Vector2, wide: float, thick: float, drawn: float = 1.0) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	var steps: int = 48
	for step: int in int(float(steps) * clampf(drawn, 0.0, 1.0)) + 1:
		var along: float = float(step) / float(steps)
		points.append(from + Vector2(along * wide, sin(along * TAU * 2.5) * thick * 0.9 - along * thick * 0.6))
	if points.size() < 2:
		return
	canvas.draw_polyline(points, SQUIGGLE, thick, true)
	canvas.draw_circle(points[0], thick * 0.5, SQUIGGLE)
	canvas.draw_circle(points[points.size() - 1], thick * 0.5, SQUIGGLE)


## Tells every styled thing on the screen that the theme has changed.
static func switch(tree: SceneTree, to_dark: bool) -> void:
	dark = to_dark
	tree.call_group(STYLED, &"restyle")
