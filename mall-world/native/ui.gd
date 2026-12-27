class_name DreamUI
extends CanvasLayer
## Title screen, pause and end dialogs, captions and the "use" prompt, drawn like a late-90s desktop:
## system fonts (Arial, Helvetica, Segoe UI), grey bevels, a navy title bar, blue underlined links.

signal enter_pressed
signal again_pressed
signal resume_pressed
signal quit_pressed
signal use_pressed
signal quality_picked(level: String)
signal form_picked(index: int)
signal continue_pressed
signal restart_pressed
signal option_changed(key: String, value: Variant)

const FACE := Color("c0c0c0")
const HI := Color("ffffff")
const LO := Color("808080")
const DK := Color("000000")
const NAVY := Color("000080")
const LINK := Color("0000ee")
const FONTS := ["Arial", "Helvetica", "Segoe UI", "Tahoma", "Liberation Sans", "DejaVu Sans"]

const PLACES := { "mall": "Level 1", "hall": "Concourse", "upper": "Upper level", "bath": "Restrooms", "hosp": "Hospital, airport", "beach": "The beach", "school": "The school", "office": "The office" }
# how a dream can end: [title, line, button, picture]
const ENDS := {
	"fail": ["\u201cLet\u2019s begin again.\u201d", "It was never a dream. It is something you remember.", "Begin again", "cup"],
	"pass": ["You have been selected.", "The elevator does not stop at any floor you can count to. They are very pleased with you.", "Begin again", "bag"],
	"refuse": ["You are awake.", "It is morning, in your own bed. There is a paper cup on the table beside it.", "Go back to sleep", "moon"],
	"watch": ["You take your usual chair.", "On the screen, the child looks up. You write that down.", "Let the next one in", "pencil"],
}

var font: SystemFont
var bold: SystemFont
var post: ShaderMaterial

var _title: Control
var _pause: Control
var _end: Control
var _msg: Label
var _voice: Label
var _cue: Label
var _options: Control
var _sliders := {}
var _checks := {}
var _quality2: HBoxContainer
var _cont: Button
var _endtitle: Label
var _endline: Label
var _endicon: TextureRect
var _again: Button
var _prompt: Button
var _bar: Control
var _bar_frac := 0.0
var _enter: Button
var _tag: Label
var _here: RichTextLabel
var _endstat: Label
var _styles := {}
var _blink := 0.0
var _click: Label
var _quality: HBoxContainer
var _form: Control
var _form_box: VBoxContainer
var _form_title: Label
var _form_text: Label
var _form_note: Label
var _form_grid: GridContainer
var _form_buttons: Array[Button] = []
var _form_lit := -1


func _ready() -> void:
	layer = 10
	font = SystemFont.new()
	font.font_names = PackedStringArray(FONTS)
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	bold = SystemFont.new()
	bold.font_names = PackedStringArray(FONTS)
	bold.font_weight = 700

	# the grade: everything drawn so far, through one last pass (see shaders/post.gdshader)
	var grade := ColorRect.new()
	grade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	post.shader = load("res://native/shaders/post.gdshader")
	grade.material = post
	add_child(grade)

	_msg = _caption(20, Color.WHITE, font)
	_msg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_msg.offset_left = 60
	_msg.offset_right = -60
	_msg.offset_top = -150
	_msg.offset_bottom = -54
	_msg.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_voice = _caption(19, Color("ffff66"), bold)
	_voice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_voice.anchor_top = 0.28
	_voice.anchor_bottom = 0.28
	_voice.offset_left = 60
	_voice.offset_right = -60
	_voice.offset_top = 0
	_voice.offset_bottom = 40

	_cue = _caption(13, Color("b8f0ff"), font)                  # sounds that point the way, written down
	_cue.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_cue.offset_top = -44
	_cue.offset_bottom = -22

	_prompt = _button("", 12)
	_prompt.custom_minimum_size = Vector2(0, 0)
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 0.58
	_prompt.anchor_bottom = 0.58
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.visible = false
	_prompt.focus_mode = Control.FOCUS_NONE
	_prompt.pressed.connect(func() -> void: use_pressed.emit())
	add_child(_prompt)

	_build_form()
	_pause = _layer(Color(0, 0, 0, 0.35))
	_build_pause()
	_pause.visible = false
	_title = _layer(Color(0, 40.0 / 255.0, 48.0 / 255.0, 0.55))
	_build_title()
	_end = _layer(Color.WHITE)
	_build_end()
	_end.visible = false
	_options = _layer(Color(0, 0, 0, 0.45))
	_build_options()
	_options.visible = false


func _process(dt: float) -> void:
	_blink += dt
	if _here != null and _title.visible:
		var on := fmod(_blink, 1.1) < 0.55
		if _click != null:
			_click.modulate.a = 1.0 if fmod(_blink, 0.8) < 0.5 else 0.0
		_here.text = "[color=#0000ee][u]Clothing[/u][/color] · [color=#0000ee][u]Books[/u][/color] · [color=#0000ee][u]Candles[/u][/color] · [color=#0000ee][u]Fountain[/u][/color] · [color=#0000ee][u]Food Court[/u][/color] [b][color=%s]● YOU ARE HERE[/color][/b]" % ("#c00000" if on else "#c0000000")


# ----------------------------------------------------------------------------------------- pieces
func _bevel(kind: String) -> StyleBoxTexture:
	if _styles.has(kind):
		return _styles[kind]
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	var face := FACE
	var rings := []           # [top-left colour, bottom-right colour] from the outside in
	match kind:
		"raised": rings = [[HI, DK], [Color("dfdfdf"), LO]]
		"pressed": rings = [[DK, HI], [LO, FACE]]
		"sunken":
			rings = [[LO, HI], [LO, HI]]
			face = Color.WHITE
		"field":
			rings = [[LO, HI], [DK, FACE]]
			face = Color.WHITE
		"status": rings = [[LO, HI]]
		"cell":
			rings = [[Color("999999"), Color("999999")]]
			face = Color.WHITE
		"cell_alt":
			rings = [[Color("999999"), Color("999999")]]
			face = Color("eeeeff")
		"cell_head":
			rings = [[Color("999999"), Color("999999")]]
			face = NAVY
	img.fill(face)
	for i in rings.size():
		for k in range(i, 8 - i):
			img.set_pixel(k, 7 - i, rings[i][1])
			img.set_pixel(7 - i, k, rings[i][1])
		for k in range(i, 7 - i):
			img.set_pixel(k, i, rings[i][0])
			img.set_pixel(i, k, rings[i][0])
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(img)
	var m := float(rings.size())
	sb.texture_margin_left = m
	sb.texture_margin_right = m
	sb.texture_margin_top = m
	sb.texture_margin_bottom = m
	_styles[kind] = sb
	return sb


func _pad(sb: StyleBox, l: float, t: float, r: float, b: float) -> StyleBox:
	var c := sb.duplicate() as StyleBox
	c.content_margin_left = l
	c.content_margin_top = t
	c.content_margin_right = r
	c.content_margin_bottom = b
	return c


func _label(text: String, size: int, color := Color.BLACK, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f if f != null else font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _caption(size: int, color: Color, f: Font) -> Label:
	var l := _label("", size, color, f)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 9)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.modulate.a = 0.0
	add_child(l)
	return l


func _button(text: String, size := 13) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", size)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color.BLACK)
	b.add_theme_color_override("font_disabled_color", LO)
	var up := _pad(_bevel("raised"), 22, 6, 22, 6)
	var down := _pad(_bevel("pressed"), 23, 7, 21, 5)
	b.add_theme_stylebox_override("normal", up)
	b.add_theme_stylebox_override("hover", up)
	b.add_theme_stylebox_override("disabled", up)
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.custom_minimum_size = Vector2(118, 0)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return b


func _layer(color: Color) -> Control:
	var bg := ColorRect.new()
	bg.color = color
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var centre := CenterContainer.new()
	centre.name = "centre"
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_child(centre)
	return bg


## A window: bevelled grey frame, navy title bar with the usual little buttons, then whatever goes inside.
## One of the menus' small pictures (assets/art/ui_icon_*.png), drawn with hard pixels.
func _icon(name: String, px: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://assets/art/ui_icon_%s.png" % name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if px >= 32 else CanvasItem.TEXTURE_FILTER_LINEAR
	t.custom_minimum_size = Vector2(px, px)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _window(parent: Control, title: String, width: float, buttons: Array, icon := "bag") -> VBoxContainer:
	var shadow := PanelContainer.new()
	var sh := StyleBoxFlat.new()
	sh.bg_color = Color(0, 0, 0, 0)
	sh.shadow_color = Color(0, 0, 0, 0.35)
	sh.shadow_size = 1
	sh.shadow_offset = Vector2(4, 4)
	shadow.add_theme_stylebox_override("panel", sh)
	parent.get_node("centre").add_child(shadow)
	var win := PanelContainer.new()
	win.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	win.add_theme_stylebox_override("panel", _pad(_bevel("raised"), 5, 5, 5, 5))
	win.custom_minimum_size = Vector2(width, 0)
	shadow.add_child(win)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	win.add_child(v)
	var tb := PanelContainer.new()
	var grad := Gradient.new()
	grad.set_color(0, NAVY)
	grad.set_color(1, Color("1084d0"))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 256
	gt.height = 4
	var tbs := StyleBoxTexture.new()
	tbs.texture = gt
	tbs.content_margin_left = 6
	tbs.content_margin_right = 4
	tbs.content_margin_top = 3
	tbs.content_margin_bottom = 3
	tb.add_theme_stylebox_override("panel", tbs)
	tb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	v.add_child(tb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	tb.add_child(h)
	if icon != "" and ResourceLoader.exists("res://assets/art/ui_icon_%s.png" % icon):
		h.add_child(_icon(icon, 16))
		h.add_theme_constant_override("separation", 4)
	var tl := _label(title, 13, Color.WHITE, bold)
	tl.name = "title"
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.clip_text = true
	h.add_child(tl)
	for g in buttons:
		var b := PanelContainer.new()
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		b.add_theme_stylebox_override("panel", _bevel("raised"))
		b.custom_minimum_size = Vector2(16, 14)
		var gl := _label(g, 10, Color.BLACK, bold)
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(gl)
		h.add_child(b)
	return v


func _rich(bb: String, size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.add_theme_font_override("normal_font", font)
	r.add_theme_font_override("bold_font", bold)
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", Color.BLACK)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.text = bb
	return r


func _centered(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return c


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


# ------------------------------------------------------------------------------------------ title
func _build_title() -> void:
	var v := _window(_title, "The Mall World - Store Directory", 560, ["_", "□", "×"], "bag")
	var menu := MarginContainer.new()
	menu.add_theme_constant_override("margin_left", 6)
	menu.add_theme_constant_override("margin_top", 2)
	menu.add_theme_constant_override("margin_bottom", 3)
	menu.add_child(_rich("[u]F[/u]ile    [u]E[/u]dit    [u]V[/u]iew    [u]G[/u]o    F[u]a[/u]vorites    [u]H[/u]elp", 12))
	v.add_child(menu)
	var addr := HBoxContainer.new()
	addr.add_theme_constant_override("separation", 6)
	var am := MarginContainer.new()
	am.add_theme_constant_override("margin_left", 4)
	am.add_theme_constant_override("margin_right", 4)
	am.add_theme_constant_override("margin_bottom", 4)
	am.add_child(addr)
	addr.add_child(_label("Address", 12))
	var field := PanelContainer.new()
	field.add_theme_stylebox_override("panel", _pad(_bevel("field"), 6, 3, 6, 3))
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_child(_label("http://www.the-mall-world/directory/index.htm", 12))
	addr.add_child(field)
	v.add_child(am)

	var page := PanelContainer.new()
	v.add_child(page)
	var p := VBoxContainer.new()
	p.add_theme_constant_override("separation", 0)
	if ResourceLoader.exists("res://assets/art/ui_tile.png"):
		# the page has a background picture, repeated, as home pages of the time did
		page.add_theme_stylebox_override("panel", _pad(_bevel("sunken"), 2, 2, 2, 2))
		var paper := PanelContainer.new()
		var tile := StyleBoxTexture.new()
		tile.texture = load("res://assets/art/ui_tile.png")
		tile.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		tile.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		paper.add_theme_stylebox_override("panel", _pad(tile, 18, 14, 18, 16))
		page.add_child(paper)
		paper.add_child(p)
	else:
		page.add_theme_stylebox_override("panel", _pad(_bevel("sunken"), 20, 16, 20, 18))
		page.add_child(p)
	if ResourceLoader.exists("res://assets/art/title.jpg"):           # a photograph, as a web page of the time would have
		var ph := PanelContainer.new()
		ph.add_theme_stylebox_override("panel", _pad(_bevel("sunken"), 2, 2, 2, 2))
		var tr := TextureRect.new()
		tr.texture = load("res://assets/art/title.jpg")
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = Vector2(0, 124)
		ph.add_child(tr)
		p.add_child(ph)
		p.add_child(_gap(10))
	var h1 := _label("The Mall World", 40, NAVY, bold)
	h1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(h1)
	_tag = _label("Welcome back, shopper. You have never been here.", 13, Color("333333"))
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(_tag)
	p.add_child(_gap(8))
	p.add_child(_rule())
	p.add_child(_gap(9))
	p.add_child(_label("Store directory", 12, Color.BLACK, bold))
	p.add_child(_gap(4))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", -1)
	grid.add_theme_constant_override("v_separation", -1)
	p.add_child(grid)
	var rows := [
		["Level 1", ""],
		["Lift", "Glass. Serves all floors, and some that are not floors."],
		["Concourse", "Stores 100 and up. Please allow extra time."],
		["Upper level", "[color=#0000ee][u]Cinema[/u][/color] (1 screen) · [color=#0000ee][u]Department Store[/u][/color] · Ocean view"],
		["Restrooms", "Yes."],
		["Exits", "Please ask a member of staff."],
	]
	for i in rows.size():
		var head := PanelContainer.new()
		head.add_theme_stylebox_override("panel", _pad(_bevel("cell_head"), 7, 4, 7, 4))
		head.add_child(_label(rows[i][0], 12, Color.WHITE, bold))
		grid.add_child(head)
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", _pad(_bevel("cell_alt" if i % 2 == 1 else "cell"), 7, 4, 7, 4))
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var r := _rich(rows[i][1], 12)
		if i == 0:
			_here = r
		cell.add_child(r)
		grid.add_child(cell)
	p.add_child(_gap(12))
	var bar_box := PanelContainer.new()
	bar_box.add_theme_stylebox_override("panel", _pad(_bevel("field"), 4, 4, 4, 4))
	bar_box.custom_minimum_size = Vector2(300, 18)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(0, 10)
	_bar.draw.connect(_draw_bar)
	bar_box.add_child(_bar)
	p.add_child(_centered(bar_box))
	p.add_child(_gap(10))
	_enter = _button("Loading...")
	_enter.disabled = true
	_enter.pressed.connect(func() -> void: enter_pressed.emit())
	var go := HBoxContainer.new()
	go.add_theme_constant_override("separation", 8)
	_cont = _button("Continue")
	_cont.visible = false
	_cont.pressed.connect(func() -> void: continue_pressed.emit())
	go.add_child(_cont)
	go.add_child(_enter)
	var opt := _button("Options...")
	opt.custom_minimum_size = Vector2(96, 0)
	opt.pressed.connect(show_options.bind(true))
	go.add_child(opt)
	p.add_child(_centered(go))
	p.add_child(_gap(10))
	var keys := _label("W A S D = walk   |   mouse = look   |   Shift = hurry   |   E = use   |   Esc = stop", 11, Color("444444"))
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(keys)
	p.add_child(_gap(6))
	_quality = HBoxContainer.new()
	_quality.alignment = BoxContainer.ALIGNMENT_CENTER
	_quality.add_theme_constant_override("separation", 8)
	p.add_child(_quality)
	p.add_child(_gap(8))
	if ResourceLoader.exists("res://assets/art/ui_icon_cup.png"):
		p.add_child(_centered(_banner()))
		p.add_child(_gap(8))
	var fine := _label("Best viewed with your eyes closed. Page last updated: never.", 10, Color("777777"))
	fine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(fine)

	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 3)
	var sm := MarginContainer.new()
	sm.add_theme_constant_override("margin_top", 3)
	sm.add_child(status)
	var s1 := PanelContainer.new()
	s1.add_theme_stylebox_override("panel", _pad(_bevel("status"), 6, 2, 6, 2))
	s1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s1.add_child(_label("Done", 11))
	var s2 := PanelContainer.new()
	s2.add_theme_stylebox_override("panel", _pad(_bevel("status"), 6, 2, 6, 2))
	s2.add_child(_label("Visitors today: 0000001", 11))
	status.add_child(s1)
	status.add_child(s2)
	v.add_child(sm)


func _rule() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 2)
	c.draw.connect(func() -> void:
		c.draw_rect(Rect2(0, 0, c.size.x, 1), LO)
		c.draw_rect(Rect2(0, 1, c.size.x, 1), HI))
	return c


func _draw_bar() -> void:
	# a progress bar made of blocks, the way they were
	var w := _bar.size.x * _bar_frac
	var x := 0.0
	while x < w:
		_bar.draw_rect(Rect2(x, 0, minf(9.0, w - x), _bar.size.y), NAVY)
		x += 11.0


func _dialog(parent: Control, lines: Array, buttons: Array, icon := "") -> Array:
	var v := _window(parent, "Mall World", 360, ["×"])
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 12)
	v.add_child(m)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	m.add_child(box)
	var text := box
	var has_icon := icon != "" and ResourceLoader.exists("res://assets/art/ui_icon_%s.png" % icon)
	if has_icon:
		# the picture on the left and the words beside it, as these boxes were laid out
		var row0 := HBoxContainer.new()
		row0.add_theme_constant_override("separation", 14)
		box.add_child(row0)
		row0.add_child(_icon(icon, 48))
		text = VBoxContainer.new()
		text.add_theme_constant_override("separation", 6)
		text.alignment = BoxContainer.ALIGNMENT_CENTER
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row0.add_child(text)
	var labels := []
	for l in lines:
		var lab := _label(l[0], l[1], l[2], bold if l[3] else font)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if has_icon else HORIZONTAL_ALIGNMENT_CENTER
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if has_icon else TextServer.AUTOWRAP_OFF
		text.add_child(lab)
		labels.append(lab)
	box.add_child(_gap(4))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for b in buttons:
		row.add_child(b)
	return labels


## The advertisement at the foot of the page: the shape every one of them was, 468 by 60.
func _banner() -> Control:
	var frame := PanelContainer.new()
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color.BLACK
	fs.set_content_margin_all(1)
	frame.add_theme_stylebox_override("panel", fs)
	frame.custom_minimum_size = Vector2(468, 60)
	var grad := Gradient.new()
	grad.set_color(0, Color("ff7ac8"))
	grad.set_color(1, Color("fff3a8"))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 256
	gt.height = 4
	var bs := StyleBoxTexture.new()
	bs.texture = gt
	bs.content_margin_left = 10
	bs.content_margin_right = 12
	var back := PanelContainer.new()
	back.add_theme_stylebox_override("panel", bs)
	back.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	frame.add_child(back)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	back.add_child(h)
	h.add_child(_icon("cup", 48))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(words)
	var big := _label("Thirsty? Have the pink one.", 19, Color("7a0050"), bold)
	words.add_child(big)
	words.add_child(_label("Cold. Sweet. You have had it before.", 11, Color("40002a")))
	_click = _label("CLICK HERE", 12, LINK, bold)
	_click.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_click.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_click)
	return frame


func _build_pause() -> void:
	var ok := _button("OK")
	ok.pressed.connect(func() -> void: resume_pressed.emit())
	var quit := _button("Wake up")
	quit.pressed.connect(func() -> void: quit_pressed.emit())
	var opt := _button("Options...")
	opt.pressed.connect(show_options.bind(true))
	var again := _button("Start this place again")
	again.pressed.connect(func() -> void: restart_pressed.emit())
	for b in [ok, opt, again, quit]:
		b.custom_minimum_size = Vector2(86, 0)
	_dialog(_pause, [["You have stopped walking.", 13, Color.BLACK, false], ["Click OK to keep dreaming. The dream is kept each time you come to a new place.", 11, Color("444444"), false]], [ok, opt, again, quit], "moon")


func _build_end() -> void:
	var again := _button("Begin again")
	again.pressed.connect(func() -> void: again_pressed.emit())
	var quit := _button("Wake up")
	quit.pressed.connect(func() -> void: quit_pressed.emit())
	var labels := _dialog(_end, [["-", 13, Color.BLACK, true], ["-", 12, Color.BLACK, false], ["", 11, Color("444444"), false]], [again, quit], "cup")
	_endtitle = labels[0]
	_endline = labels[1]
	_endstat = labels[2]
	_again = again
	for l in labels:
		if l.get_parent().get_parent().get_child(0) is TextureRect:
			_endicon = l.get_parent().get_parent().get_child(0)


# --------------------------------------------------------------------------------------------- options
## A slider as they were: a grey groove and a raised grey thumb.
func _slider(key: String, lo: float, hi: float, step: float) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.custom_minimum_size = Vector2(150, 22)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var thumb := Image.create(11, 21, false, Image.FORMAT_RGBA8)
	thumb.fill(FACE)
	for y in 21:
		thumb.set_pixel(0, y, HI)
		thumb.set_pixel(9, y, LO)
		thumb.set_pixel(10, y, DK)
	for x in 11:
		thumb.set_pixel(x, 0, HI if x < 10 else DK)
		thumb.set_pixel(x, 19, LO if x > 0 and x < 10 else (HI if x == 0 else DK))
		thumb.set_pixel(x, 20, DK)
	var tt := ImageTexture.create_from_image(thumb)
	for n in ["grabber", "grabber_highlight", "grabber_disabled"]:
		sl.add_theme_icon_override(n, tt)
	sl.add_theme_stylebox_override("slider", _pad(_bevel("field"), 0, 2, 0, 2))
	sl.add_theme_stylebox_override("grabber_area", StyleBoxEmpty.new())
	sl.add_theme_stylebox_override("grabber_area_highlight", StyleBoxEmpty.new())
	sl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sliders[key] = sl
	return sl


func _build_options() -> void:
	var v := _window(_options, "Mall World - Options", 400, ["×"], "bag")
	var m := MarginContainer.new()
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 16)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 12)
	v.add_child(m)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	m.add_child(box)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for row in [["volume", "Volume", 0.0, 1.0, 0.05], ["mouse", "Mouse speed", 0.25, 3.0, 0.05], ["fov", "Field of view", 60.0, 100.0, 1.0]]:
		var key: String = row[0]
		var name_l := _label(row[1], 12)
		name_l.custom_minimum_size = Vector2(110, 0)
		grid.add_child(name_l)
		var sl := _slider(key, row[2], row[3], row[4])
		grid.add_child(sl)
		var val := _label("", 12)
		val.custom_minimum_size = Vector2(56, 0)
		grid.add_child(val)
		sl.set_meta("shown", val)
		sl.value_changed.connect(func(x: float) -> void:
			_show_value(key, x)
			option_changed.emit(key, x))
	for row in [["invert", "Turn up and down the other way round"], ["cues", "Write sounds down (a tone that shows the way: \u201ctone: left\u201d)"]]:
		var key: String = row[0]
		var b := _button("")
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(18, 18)
		b.add_theme_stylebox_override("normal", _pad(_bevel("field"), 2, 0, 2, 0))
		b.add_theme_stylebox_override("hover", _pad(_bevel("field"), 2, 0, 2, 0))
		b.add_theme_stylebox_override("pressed", _pad(_bevel("field"), 2, 0, 2, 0))
		b.add_theme_stylebox_override("hover_pressed", _pad(_bevel("field"), 2, 0, 2, 0))
		b.add_theme_font_override("font", bold)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.toggled.connect(func(on: bool) -> void:
			b.text = "x" if on else " "
			option_changed.emit(key, on))
		_checks[key] = b
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		h.add_child(b)
		h.add_child(_label(row[1], 12))
		box.add_child(h)
	box.add_child(_rule())
	_quality2 = HBoxContainer.new()
	_quality2.add_theme_constant_override("separation", 8)
	box.add_child(_quality2)
	box.add_child(_gap(2))
	var ok := _button("OK")
	ok.pressed.connect(show_options.bind(false))
	box.add_child(_centered(ok))


func _show_value(key: String, x: float) -> void:
	var l := (_sliders[key] as HSlider).get_meta("shown") as Label
	l.text = "%d%%" % roundi(x * 100.0) if key != "fov" else "%d\u00b0" % roundi(x)


func set_options(o: Dictionary) -> void:
	for k in _sliders:
		(_sliders[k] as HSlider).set_value_no_signal(o[k])
		_show_value(k, o[k])
	for k in _checks:
		(_checks[k] as Button).set_pressed_no_signal(o[k])
		(_checks[k] as Button).text = "x" if o[k] else " "


func show_options(on: bool) -> void:
	_options.visible = on
	if on: (_sliders.volume as HSlider).grab_focus()


func options_open() -> bool:
	return _options.visible


# ------------------------------------------------------------------------------------- the test form
## The answer form for the tests at the end: a small window to the right of what you are looking at.
func _build_form() -> void:
	_form = Control.new()
	_form.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_form.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_form)
	var centre := CenterContainer.new()
	centre.name = "centre"
	centre.anchor_left = 0.62
	centre.anchor_right = 0.98
	centre.anchor_top = 0.18
	centre.anchor_bottom = 0.9
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_form.add_child(centre)
	var v := _window(_form, "Step", 300, ["×"], "pencil")
	_form_title = v.get_child(0).get_child(0).get_node("title")
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_right", 14)
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_bottom", 10)
	v.add_child(m)
	_form_box = VBoxContainer.new()
	_form_box.add_theme_constant_override("separation", 8)
	m.add_child(_form_box)
	_form_text = _label("", 13)
	_form_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_form_box.add_child(_form_text)
	_form_grid = GridContainer.new()
	_form_grid.add_theme_constant_override("h_separation", 6)
	_form_grid.add_theme_constant_override("v_separation", 6)
	_form_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_form_box.add_child(_form_grid)
	_form_note = _label("", 11, Color("444444"))
	_form_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_form_box.add_child(_form_note)
	_form.visible = false


## Show the form. `buttons` is a list of [words, picture or null]; picking one sends form_picked with its place.
func form(title: String, text: String, buttons: Array, columns: int, focus: bool) -> void:
	_form_title.text = title
	_form_text.text = text
	_form_note.text = ""
	_form_lit = -1
	for b in _form_buttons:
		_form_grid.remove_child(b)
		b.queue_free()
	_form_buttons.clear()
	_form_grid.columns = maxi(1, columns)
	var dotted := StyleBoxFlat.new()
	dotted.bg_color = Color(0, 0, 0, 0)
	dotted.border_color = Color.BLACK
	dotted.set_border_width_all(1)
	dotted.set_expand_margin_all(-4.0)
	for i in buttons.size():
		var b := _button(buttons[i][0], 13)
		if buttons[i][1] != null:
			b.icon = buttons[i][1]
			b.expand_icon = false
			b.custom_minimum_size = Vector2(56, 60)
			if buttons[i].size() > 2:                         # a photograph, at the size asked for
				b.expand_icon = true
				b.custom_minimum_size = buttons[i][2]
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.add_theme_stylebox_override("normal", _pad(_bevel("raised"), 4, 4, 4, 4))
			b.add_theme_stylebox_override("hover", _pad(_bevel("raised"), 4, 4, 4, 4))
			b.add_theme_stylebox_override("disabled", _pad(_bevel("raised"), 4, 4, 4, 4))
			b.add_theme_stylebox_override("pressed", _pad(_bevel("pressed"), 5, 5, 3, 3))
		elif columns == 3:
			b.custom_minimum_size = Vector2(52, 46)
		if focus:
			b.add_theme_stylebox_override("focus", dotted)
		else:
			b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: form_picked.emit(i))
		_form_grid.add_child(b)
		_form_buttons.append(b)
	_form.visible = true
	_form.modulate.a = 1.0
	if focus and not _form_buttons.is_empty():
		_form_buttons[0].grab_focus.call_deferred()


func form_text(text: String) -> void:
	_form_text.text = text


func form_note(text: String) -> void:
	_form_note.text = text


func form_enable(on: bool) -> void:
	for b in _form_buttons:
		b.disabled = not on


## Light one of the form's buttons, as the lamp on the desk is lit (-1: none).
func form_light(index: int) -> void:
	if _form_lit >= 0 and _form_lit < _form_buttons.size():
		_form_buttons[_form_lit].modulate = Color.WHITE
	_form_lit = index
	if index >= 0 and index < _form_buttons.size():
		_form_buttons[index].modulate = Color(1.0, 0.78, 0.25)


func form_hide() -> void:
	if _form != null:
		_form.visible = false
	_form_lit = -1


## The row of links that sets how hard the graphics card is worked.
func show_quality(now: String) -> void:
	for row in [_quality, _quality2]:
		_fill_quality(row, now)


func _fill_quality(_quality: HBoxContainer, now: String) -> void:
	for c in _quality.get_children():
		c.queue_free()
	_quality.add_child(_label("Picture quality:", 11, Color("444444")))
	for level in ["ultra", "high", "medium", "low"]:
		if level == now:
			_quality.add_child(_label(level.capitalize(), 11, Color.BLACK, bold))
			continue
		var b := LinkButton.new()
		b.text = level.capitalize()
		b.underline = LinkButton.UNDERLINE_MODE_ALWAYS
		b.add_theme_font_override("font", font)
		b.add_theme_font_size_override("font_size", 11)
		for col in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(col, LINK if col != "font_pressed_color" else Color("551a8b"))
		b.pressed.connect(func() -> void:
			quality_picked.emit(level)
			show_quality(level))
		_quality.add_child(b)


# -------------------------------------------------------------------------------------------- use
func set_progress(f: float) -> void:
	_bar_frac = clampf(f, 0.0, 1.0)
	_bar.queue_redraw()


## `kept`: where a dream was left ("" if none was).
func set_ready(kept := "") -> void:
	set_progress(1.0)
	_enter.disabled = false
	_enter.text = "Fall asleep"
	if kept == "":
		_enter.grab_focus()
		return
	_enter.text = "Start over"
	_cont.visible = true
	_cont.text = "Continue"
	_cont.grab_focus()
	set_tag("Welcome back, shopper. You were here: %s." % kept)


func set_tag(text: String) -> void:
	_tag.text = text


func show_title(on: bool) -> void:
	_fade_layer(_title, on, 0.6)


func show_pause(on: bool) -> void:
	_pause.visible = on


func show_end(on: bool, how := "fail", stat := "") -> void:
	if on:
		var e: Array = ENDS.get(how, ENDS.fail)
		_endtitle.text = e[0]
		_endline.text = e[1]
		_again.text = e[2]
		if _endicon != null: _endicon.texture = load("res://assets/art/ui_icon_%s.png" % e[3])
		_endstat.text = stat
	_fade_layer(_end, on, 0.6)


func _fade_layer(c: Control, on: bool, secs: float) -> void:
	if on:
		c.visible = true
		c.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(c, "modulate:a", 1.0 if on else 0.0, secs)
	if not on:
		tw.tween_callback(func() -> void: c.visible = false)


func caption(text: String) -> void:
	if text != "":
		_msg.text = text
	create_tween().tween_property(_msg, "modulate:a", 1.0 if text != "" else 0.0, 0.5)


func voice(text: String) -> void:
	if text != "":
		_voice.text = text
	create_tween().tween_property(_voice, "modulate:a", 1.0 if text != "" else 0.0, 0.2)


func cue(text: String) -> void:
	if text != "":
		_cue.text = "[ %s ]" % text
	_cue.modulate.a = 1.0 if text != "" else 0.0


func prompt(text: String) -> void:
	_prompt.visible = text != ""
	if text != "":
		_prompt.text = text + "   (E)"
		_prompt.reset_size()
