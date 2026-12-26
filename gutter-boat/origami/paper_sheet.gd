class_name PaperSheet
extends RefCounted
## A sheet of paper lying flat on a table, as the flat pieces of it
## stacked one on another. Folding it along a line lifts whatever lies
## on one side of the line, turns it over and lays it on top, which is
## all a flat fold is. Coordinates are in sheet widths, y up.

## Pieces smaller than this are slivers left by the arithmetic.
const SLIVER: float = 0.00002

## The pieces, bottom first.
var shapes: Array[PackedVector2Array] = []
## Which ply of the sheet each piece belongs to, for folds that lift
## only the front or only the back.
var plies: PackedInt32Array = PackedInt32Array()
## 1 where the side of the paper that started face up is showing.
var faces: PackedByteArray = PackedByteArray()
## Creases left by folding and opening again: pairs of points.
var creases: Array[PackedVector2Array] = []
## Lines drawn on the finished shape, to show its edges: pairs of points.
var marks: Array[PackedVector2Array] = []


static func flat(outline: PackedVector2Array) -> PaperSheet:
	var sheet: PaperSheet = PaperSheet.new()
	sheet.shapes.append(outline)
	sheet.plies.append(0)
	sheet.faces.append(1)
	return sheet


func copy() -> PaperSheet:
	var twin: PaperSheet = PaperSheet.new()
	twin.shapes = shapes.duplicate()
	twin.plies = plies.duplicate()
	twin.faces = faces.duplicate()
	twin.creases = creases.duplicate()
	twin.marks = marks.duplicate()
	return twin


## Which pieces a fold along the line from [param a] to [param b] would
## lift, given that [param grab] is on the side that moves. Returns the
## pieces that stay and the pieces that move, each as [shape, ply, face],
## still where they lie now. [param only] names the plies that fold; empty
## for all of them.
func split(a: Vector2, b: Vector2, grab: Vector2, only: Array = []) -> Array:
	var along: Vector2 = (b - a).normalized()
	var across: Vector2 = Vector2(-along.y, along.x)
	if (grab - a).dot(across) < 0.0:
		across = -across
	var far: float = 20.0
	var half: PackedVector2Array = PackedVector2Array([
		a - along * far, a + along * far, a + along * far + across * far, a - along * far + across * far,
	])
	var stay: Array[Array] = []
	var move: Array[Array] = []
	for index: int in shapes.size():
		if not only.is_empty() and not only.has(plies[index]):
			stay.append([shapes[index], plies[index], faces[index]])
			continue
		for piece: PackedVector2Array in Geometry2D.clip_polygons(shapes[index], half):
			if not Geometry2D.is_polygon_clockwise(piece) and area(piece) > SLIVER:
				stay.append([piece, plies[index], faces[index]])
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(shapes[index], half):
			if not Geometry2D.is_polygon_clockwise(piece) and area(piece) > SLIVER:
				move.append([piece, plies[index], faces[index]])
	return [stay, move]


## The sheet after that fold: what moved is turned over and laid on top,
## the piece that was uppermost now undermost. [param ply] names the ply
## the moved pieces become, or -1 to leave them as they were.
func folded(a: Vector2, b: Vector2, grab: Vector2, only: Array = [], ply: int = -1) -> PaperSheet:
	var parts: Array = split(a, b, grab, only)
	var after: PaperSheet = PaperSheet.new()
	for piece: Array in parts[0]:
		after.shapes.append(piece[0])
		after.plies.append(piece[1])
		after.faces.append(piece[2])
	var moved: Array = parts[1]
	moved.reverse()
	for piece: Array in moved:
		after.shapes.append(mirrored(piece[0], a, b))
		after.plies.append(ply if ply >= 0 else piece[1])
		after.faces.append(1 - (piece[2] as int))
	return after


## The sheet turned over, left to right.
func turned() -> PaperSheet:
	var after: PaperSheet = PaperSheet.new()
	for index: int in range(shapes.size() - 1, -1, -1):
		var flipped: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in shapes[index]:
			flipped.append(Vector2(-point.x, point.y))
		flipped.reverse()
		after.shapes.append(flipped)
		after.plies.append(plies[index])
		after.faces.append(1 - faces[index])
	return after


## Everything the sheet covers, as one outline round it.
func hull() -> PackedVector2Array:
	var all: PackedVector2Array = PackedVector2Array()
	for shape: PackedVector2Array in shapes:
		all.append_array(shape)
	var round: PackedVector2Array = Geometry2D.convex_hull(all)
	if round.size() > 1 and round[0].is_equal_approx(round[round.size() - 1]):
		round.remove_at(round.size() - 1)
	return round


func bounds() -> Rect2:
	var box: Rect2 = Rect2()
	var first: bool = true
	for shape: PackedVector2Array in shapes:
		for point: Vector2 in shape:
			if first:
				box = Rect2(point, Vector2.ZERO)
				first = false
			else:
				box = box.expand(point)
	return box


## The part of the line through [param a] and [param b] that lies on the paper.
func across(a: Vector2, b: Vector2) -> PackedVector2Array:
	var along: Vector2 = (b - a).normalized()
	var least: float = INF
	var most: float = -INF
	var line: PackedVector2Array = PackedVector2Array([a - along * 20.0, a + along * 20.0])
	for shape: PackedVector2Array in shapes:
		for piece: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(line, shape):
			for point: Vector2 in piece:
				least = minf(least, (point - a).dot(along))
				most = maxf(most, (point - a).dot(along))
	if least >= most:
		return PackedVector2Array([a, b])
	return PackedVector2Array([a + along * least, a + along * most])


static func mirrored(shape: PackedVector2Array, a: Vector2, b: Vector2) -> PackedVector2Array:
	var turned_over: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in shape:
		turned_over.append(mirror(point, a, b))
	turned_over.reverse()
	return turned_over


static func mirror(point: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var along: Vector2 = (b - a).normalized()
	var across_line: Vector2 = Vector2(-along.y, along.x)
	return point - across_line * 2.0 * (point - a).dot(across_line)


static func area(of: PackedVector2Array) -> float:
	var twice: float = 0.0
	for corner: int in of.size():
		var next: Vector2 = of[(corner + 1) % of.size()]
		twice += of[corner].x * next.y - next.x * of[corner].y
	return absf(twice) * 0.5


## An outline as [param count] points evenly spaced round it, starting at
## its topmost point and going anticlockwise, so that any two outlines can
## be melted one into the other.
static func evenly(outline: PackedVector2Array, count: int = 64) -> PackedVector2Array:
	var round: PackedVector2Array = outline.duplicate()
	if Geometry2D.is_polygon_clockwise(round):
		round.reverse()
	var top: int = 0
	for index: int in round.size():
		if round[index].y > round[top].y + 0.0001 or (absf(round[index].y - round[top].y) <= 0.0001 and round[index].x < round[top].x):
			top = index
	var lengths: PackedFloat32Array = PackedFloat32Array()
	var whole: float = 0.0
	for index: int in round.size():
		var from: Vector2 = round[(top + index) % round.size()]
		var to: Vector2 = round[(top + index + 1) % round.size()]
		lengths.append(from.distance_to(to))
		whole += lengths[index]
	var spaced: PackedVector2Array = PackedVector2Array()
	var side: int = 0
	var before: float = 0.0
	for step: int in count:
		var at: float = whole * float(step) / float(count)
		while side < lengths.size() - 1 and before + lengths[side] < at:
			before += lengths[side]
			side += 1
		var from: Vector2 = round[(top + side) % round.size()]
		var to: Vector2 = round[(top + side + 1) % round.size()]
		spaced.append(from.lerp(to, clampf((at - before) / maxf(lengths[side], 0.00001), 0.0, 1.0)))
	return spaced
