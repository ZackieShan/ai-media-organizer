class_name Shapes
extends RefCounted
## The chunky shapes that stand in for icons. Each is two or three solid
## pieces on a 200 by 200 grid, built from circles, rounded rectangles and
## arches, in three flat colours: A is the block's strong colour, B is ink
## and C is paper. No outlines, and no detail smaller than 18 units.

enum Kind {
	## A hull with a sail: sail a gutter.
	BOAT,
	## Stacked boxes: build.
	BOXES,
	## Rising bars: the gutters, one after the next.
	BARS,
	## A bending road with a drop of rain: make your own.
	BEND,
	## A cloud with rain under it.
	CLOUD,
	## A round stone.
	STONE,
	## A puff of breath.
	BREATH,
	## A drop.
	DROP,
	## A doorway: go in.
	DOOR,
}


## Draws a shape into a square on a canvas.
static func draw(canvas: CanvasItem, kind: Kind, where: Rect2, a: Color, b: Color, c: Color, turn: float = 0.0) -> void:
	var unit: float = minf(where.size.x, where.size.y) / 200.0
	var middle: Vector2 = where.get_center()
	Style.note(canvas, where, "shape")
	canvas.draw_set_transform(middle, turn, Vector2(unit, unit))
	match kind:
		Kind.BOAT:
			# A hull like half a plate, a mast, and a sail.
			_arch(canvas, Vector2(0.0, 28.0), 86.0, 58.0, true, b)
			_bar(canvas, Rect2(-9.0, -84.0, 18.0, 118.0), 9.0, b)
			canvas.draw_colored_polygon(
				PackedVector2Array([Vector2(16.0, -80.0), Vector2(82.0, 6.0), Vector2(16.0, 6.0)]), a
			)
			canvas.draw_circle(Vector2(-44.0, 52.0), 12.0, c)
		Kind.BOXES:
			_bar(canvas, Rect2(-80.0, 6.0, 160.0, 74.0), 20.0, b)
			_bar(canvas, Rect2(-52.0, -76.0, 104.0, 70.0), 20.0, a)
			_bar(canvas, Rect2(-22.0, 30.0, 44.0, 22.0), 11.0, c)
		Kind.BARS:
			_bar(canvas, Rect2(-82.0, 14.0, 44.0, 66.0), 16.0, b)
			_bar(canvas, Rect2(-22.0, -30.0, 44.0, 110.0), 16.0, a)
			_bar(canvas, Rect2(38.0, -78.0, 44.0, 158.0), 16.0, b)
		Kind.BEND:
			# A road that turns a corner, and a drop falling on it.
			_bar(canvas, Rect2(-82.0, 20.0, 150.0, 54.0), 27.0, b)
			_bar(canvas, Rect2(14.0, -80.0, 54.0, 150.0), 27.0, b)
			_bar(canvas, Rect2(-56.0, 38.0, 60.0, 18.0), 9.0, c)
			canvas.draw_circle(Vector2(-44.0, -40.0), 30.0, a)
			canvas.draw_colored_polygon(
				PackedVector2Array([Vector2(-72.0, -50.0), Vector2(-44.0, -98.0), Vector2(-16.0, -50.0)]), a
			)
		Kind.CLOUD:
			canvas.draw_circle(Vector2(-38.0, -24.0), 40.0, b)
			canvas.draw_circle(Vector2(18.0, -42.0), 50.0, b)
			_bar(canvas, Rect2(-80.0, -34.0, 150.0, 52.0), 26.0, b)
			_bar(canvas, Rect2(-56.0, 38.0, 22.0, 46.0), 11.0, a)
			_bar(canvas, Rect2(-10.0, 38.0, 22.0, 46.0), 11.0, a)
			_bar(canvas, Rect2(36.0, 38.0, 22.0, 46.0), 11.0, a)
		Kind.STONE:
			canvas.draw_circle(Vector2(-6.0, 16.0), 66.0, b)
			canvas.draw_circle(Vector2(34.0, -30.0), 44.0, a)
			canvas.draw_circle(Vector2(-30.0, -2.0), 14.0, c)
		Kind.BREATH:
			_bar(canvas, Rect2(-84.0, -62.0, 130.0, 34.0), 17.0, a)
			_bar(canvas, Rect2(-56.0, -17.0, 140.0, 34.0), 17.0, b)
			_bar(canvas, Rect2(-84.0, 28.0, 100.0, 34.0), 17.0, a)
		Kind.DROP:
			canvas.draw_circle(Vector2(0.0, 26.0), 56.0, a)
			canvas.draw_colored_polygon(
				PackedVector2Array([Vector2(-51.0, 4.0), Vector2(0.0, -86.0), Vector2(51.0, 4.0)]), a
			)
			canvas.draw_circle(Vector2(-20.0, 34.0), 13.0, c)
		Kind.DOOR:
			_bar(canvas, Rect2(-84.0, 56.0, 168.0, 26.0), 13.0, b)
			_arch(canvas, Vector2(0.0, -14.0), 62.0, 62.0, false, a)
			_bar(canvas, Rect2(-62.0, -16.0, 124.0, 76.0), 0.0, a)
			canvas.draw_circle(Vector2(30.0, 18.0), 11.0, c)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A small floating bit for a hero: a circle, a pill, an arch or a ring.
static func draw_bit(canvas: CanvasItem, which: int, middle: Vector2, across: float, fill: Color, turn: float) -> void:
	canvas.draw_set_transform(middle, turn, Vector2.ONE * across / 100.0)
	match posmod(which, 4):
		0:
			canvas.draw_circle(Vector2.ZERO, 50.0, fill)
		1:
			_bar(canvas, Rect2(-50.0, -26.0, 100.0, 52.0), 26.0, fill)
		2:
			_arch(canvas, Vector2(0.0, 22.0), 50.0, 50.0, false, fill)
		3:
			canvas.draw_colored_polygon(
				PackedVector2Array([Vector2(-44.0, 12.0), Vector2(0.0, -58.0), Vector2(44.0, 12.0)]), fill
			)
			canvas.draw_circle(Vector2(0.0, 12.0), 44.0, fill)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _bar(canvas: CanvasItem, where: Rect2, radius: float, fill: Color) -> void:
	if radius <= 0.0:
		canvas.draw_rect(where, fill)
		return
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(int(radius))
	box.corner_detail = 10
	canvas.draw_style_box(box, where)


## Half an ellipse: bowl down for a hull, bowl up for a doorway's top.
static func _arch(canvas: CanvasItem, middle: Vector2, wide: float, tall: float, bowl_down: bool, fill: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for step: int in 25:
		var angle: float = PI * float(step) / 24.0
		var up: float = sin(angle) * tall
		points.append(middle + Vector2(cos(angle) * wide, up if bowl_down else -up))
	canvas.draw_colored_polygon(points, fill)
