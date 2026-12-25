class_name Hud
extends Control
## What the kid sees over the gutter during a run, made to be read by
## someone who cannot read much yet: how much breath is left, the rocks in
## hand, how far down the gutter the boat is, how fast it is going, which
## way the wind blows, and what shape the boat is in. While the pointer is
## held down it draws the breath as a big arrow. Until the kid has blown
## once and set a rock down once, it says how in large letters.

const INK: Color = Color(0.07, 0.09, 0.13, 0.7)
const PAPER: Color = Color(1.0, 0.98, 0.9)
const SHADE: Color = Color(0.05, 0.06, 0.09)
const BREATH: Color = Color(0.55, 0.88, 1.0)
const STONE: Color = Color(0.72, 0.7, 0.66)
const GOOD: Color = Color(0.45, 0.9, 0.4)
const LOOSE: Color = Color(1.0, 0.78, 0.15)
const GONE: Color = Color(1.0, 0.33, 0.25)
const WET: Color = Color(0.35, 0.6, 1.0)
const FAST: Color = Color(1.0, 0.72, 0.2)
const MARGIN: float = 48.0
const SMALL: int = 44
const BIG: int = 96

## True once the kid has done each thing, so the hint for it stops. They
## outlast a change of gutter.
static var has_blown: bool = false
static var has_set_rock: bool = false

var tuning: Tuning
var kid: Kid
var pointer: PointerInput
var street: Street
var wind: Wind
## The boat on the water, or null at the bench.
var boat: FloatingBody = null
## False while a message fills the bottom of the screen, so hints keep out of its way.
var hints_allowed: bool = true

var _top_speed: float = 0.0
var _followed: FloatingBody = null
var _panel: StyleBoxFlat = StyleBoxFlat.new()
var _bubble: StyleBoxFlat = StyleBoxFlat.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.bg_color = INK
	_panel.set_corner_radius_all(36)
	_bubble.bg_color = Color(1.0, 0.97, 0.86, 0.94)
	_bubble.set_corner_radius_all(60)
	_bubble.border_color = SHADE
	_bubble.set_border_width_all(8)
	kid.blew.connect(func() -> void: has_blown = true)
	kid.rock_set.connect(func() -> void: has_set_rock = true)


func _process(_delta: float) -> void:
	if boat != _followed:
		_followed = boat
		_top_speed = 0.0
	if boat != null:
		_top_speed = maxf(_top_speed, boat.linear_velocity.length())
	queue_redraw()


func _draw() -> void:
	if boat == null or not kid.active:
		return
	_draw_hands()
	_draw_course()
	_draw_boat()
	_draw_breath_arrow()
	_draw_hint()


## Top left: breath and rocks.
func _draw_hands() -> void:
	var box: Rect2 = Rect2(MARGIN, MARGIN, 900.0, 250.0)
	draw_style_box(_panel, box)
	_write("BREATH", box.position + Vector2(40.0, 82.0), SMALL, PAPER)
	var bar: Rect2 = Rect2(box.position + Vector2(260.0, 40.0), Vector2(600.0, 56.0))
	_bar(bar, kid.lungs, BREATH if kid.lungs > 0.25 else GONE)
	_write("ROCKS", box.position + Vector2(40.0, 190.0), SMALL, PAPER)
	for rock: int in tuning.rock_count:
		var at: Vector2 = box.position + Vector2(288.0 + float(rock) * 49.0, 174.0)
		if rock < kid.rocks_in_hand:
			draw_circle(at, 21.0, SHADE)
			draw_circle(at, 17.0, STONE)
			draw_circle(at + Vector2(-5.0, -6.0), 6.0, STONE.lightened(0.35))
		else:
			draw_arc(at, 17.0, 0.0, TAU, 20, Color(STONE, 0.4), 4.0)


## Top middle: the gutter as a line, with the boat on it and the drain at the end.
func _draw_course() -> void:
	var wide: float = minf(size.x - 2.0 * (MARGIN + 960.0), 1700.0)
	if wide < 500.0:
		return
	var left: Vector2 = Vector2((size.x - wide) * 0.5, MARGIN + 60.0)
	var right: Vector2 = left + Vector2(wide, 0.0)
	draw_line(left, right, SHADE, 30.0)
	draw_line(left, right, Color(0.45, 0.62, 0.8), 18.0)
	var share: float = clampf(boat.course.x / maxf(street.drain_start(), 1.0), 0.0, 1.0)
	draw_line(left, left.lerp(right, share), BREATH, 18.0)
	# The drain: a dark slot.
	draw_rect(Rect2(right + Vector2(-10.0, -40.0), Vector2(70.0, 80.0)), SHADE)
	draw_rect(Rect2(right + Vector2(2.0, -22.0), Vector2(46.0, 44.0)), Color(0.02, 0.02, 0.03))
	# The boat: a little hull and sail.
	var at: Vector2 = left.lerp(right, share)
	var hull: PackedVector2Array = PackedVector2Array([
		at + Vector2(-44.0, -6.0), at + Vector2(44.0, -6.0), at + Vector2(26.0, 24.0), at + Vector2(-26.0, 24.0),
	])
	draw_colored_polygon(hull, Color(0.75, 0.5, 0.26))
	draw_polyline(hull + PackedVector2Array([hull[0]]), SHADE, 6.0)
	var sail: PackedVector2Array = PackedVector2Array([at + Vector2(-2.0, -62.0), at + Vector2(34.0, -12.0), at + Vector2(-2.0, -12.0)])
	draw_colored_polygon(sail, PAPER)
	draw_polyline(sail + PackedVector2Array([sail[0]]), SHADE, 6.0)
	_write("%d of %d m" % [int(boat.course.x), int(street.drain_start())], left + Vector2(0.0, 104.0), SMALL, PAPER)
	_draw_wind(right + Vector2(-150.0, 120.0))


## An arrow that points the way the wind is blowing, as seen on the screen.
func _draw_wind(at: Vector2) -> void:
	if wind == null:
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var blowing: Vector3 = wind.velocity
	blowing.y = 0.0
	var speed: float = blowing.length()
	_write("WIND", at + Vector2(-230.0, 16.0), SMALL, PAPER)
	if speed < 0.2:
		draw_circle(at, 12.0, PAPER)
		return
	var from: Vector3 = boat.global_position
	var on_screen: Vector2 = camera.unproject_position(from + blowing / speed * 0.3) - camera.unproject_position(from)
	if on_screen.length() < 1.0:
		return
	var reach: float = clampf(speed / maxf(tuning.wind_speed_downpour, 0.1), 0.25, 1.0) * 110.0
	_arrow(at - on_screen.normalized() * reach * 0.5, at + on_screen.normalized() * reach * 0.5, 16.0, PAPER.lerp(FAST, speed / maxf(tuning.wind_speed_downpour, 0.1)))


## Top right: how fast, and what shape the boat is in.
func _draw_boat() -> void:
	var box: Rect2 = Rect2(size.x - MARGIN - 900.0, MARGIN, 900.0, 420.0)
	draw_style_box(_panel, box)
	var speed: float = boat.linear_velocity.length()
	_write("SPEED", box.position + Vector2(40.0, 82.0), SMALL, PAPER)
	_bar(Rect2(box.position + Vector2(260.0, 40.0), Vector2(400.0, 56.0)), speed / 2.0, FAST)
	_write("%.1f" % speed, box.position + Vector2(690.0, 90.0), 64, PAPER)
	_write("fastest %.1f metres a second" % _top_speed, box.position + Vector2(260.0, 150.0), 34, Color(PAPER, 0.8))
	var built: BuiltBoat = boat as BuiltBoat
	_write("BOAT", box.position + Vector2(40.0, 238.0), SMALL, PAPER)
	var soaked: float = boat.sogginess
	if built != null:
		var ship: ShipLog = built.ship
		var count: int = ship.gone.size()
		var step: float = minf(52.0, 600.0 / float(maxi(count, 1)))
		var wet: float = 0.0
		for part: int in count:
			var at: Vector2 = box.position + Vector2(286.0 + float(part) * step, 222.0)
			var color: Color = GOOD
			if ship.gone[part] != 0:
				color = GONE
			elif ship.flooded[part] != 0:
				color = WET
			elif ship.loose[part] != 0:
				color = LOOSE
			draw_circle(at, step * 0.42, SHADE)
			draw_circle(at, step * 0.42 - 5.0, color)
			if ship.gone[part] != 0:
				var cross: float = step * 0.2
				draw_line(at - Vector2(cross, cross), at + Vector2(cross, cross), SHADE, 6.0)
				draw_line(at - Vector2(cross, -cross), at + Vector2(cross, -cross), SHADE, 6.0)
			else:
				wet += ship.soak[part]
		soaked = wet / float(maxi(ship.kept(), 1))
		_write("hardest bump %.1f" % ship.worst_knock, box.position + Vector2(260.0, 386.0), 34, Color(PAPER, 0.8))
	_write("SOAKED", box.position + Vector2(40.0, 330.0), SMALL, PAPER)
	_bar(Rect2(box.position + Vector2(260.0, 288.0), Vector2(600.0, 56.0)), soaked, WET)


## While the pointer is held down: the breath, from where it went down to where it is now.
func _draw_breath_arrow() -> void:
	if not pointer.is_down:
		return
	var from: Vector2 = kid.press_screen()
	var to: Vector2 = pointer.screen_position
	draw_circle(from, 26.0, Color(PAPER, 0.85))
	draw_arc(from, 26.0, 0.0, TAU, 24, SHADE, 5.0)
	if from.distance_to(to) < 40.0:
		return
	_arrow(from, to, 26.0, Color(BREATH, 0.9) if kid.is_blowing() else Color(1.0, 1.0, 1.0, 0.45))


## How to blow, then how to set a rock down, until each has been done once.
func _draw_hint() -> void:
	if not hints_allowed:
		return
	var words: String = ""
	if not has_blown:
		words = "Hold the mouse button and drag. That BLOWS on your boat!"
	elif not has_set_rock:
		words = "Click in the water to put a ROCK there. The water goes round it."
	if words.is_empty():
		return
	var font: Font = get_theme_default_font()
	var wide: float = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 76).x + 160.0
	var box: Rect2 = Rect2((size.x - wide) * 0.5, size.y - 330.0, wide, 170.0)
	draw_style_box(_bubble, box)
	draw_string(font, box.position + Vector2(80.0, 112.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 76, SHADE)


func _write(text: String, at: Vector2, font_size: int, color: Color) -> void:
	var font: Font = get_theme_default_font()
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 10, SHADE)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


func _bar(box: Rect2, share: float, color: Color) -> void:
	draw_rect(box.grow(6.0), SHADE)
	draw_rect(box, Color(1.0, 1.0, 1.0, 0.14))
	draw_rect(Rect2(box.position, Vector2(box.size.x * clampf(share, 0.0, 1.0), box.size.y)), color)


func _arrow(from: Vector2, to: Vector2, thick: float, color: Color) -> void:
	var along: Vector2 = (to - from).normalized()
	var side: Vector2 = along.orthogonal()
	var neck: Vector2 = to - along * thick * 2.4
	var shape: PackedVector2Array = PackedVector2Array([
		from + side * thick * 0.5, neck + side * thick * 0.5, neck + side * thick * 1.5, to,
		neck - side * thick * 1.5, neck - side * thick * 0.5, from - side * thick * 0.5,
	])
	draw_colored_polygon(shape, color)
	draw_polyline(shape + PackedVector2Array([shape[0]]), SHADE, 6.0)
