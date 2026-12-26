class_name OrigamiSteps
extends RefCounted
## The steps of every fold in the origami book, as they are done with a
## real sheet of paper, and the drawing of them. Each fold is a
## traditional one. A step is a sentence and one of:
##   "fold": [a, b, grab]    fold along the line from a to b; grab is the
##                           corner that is picked up
##   "crease": [a, b, grab]  the same, opened out again to leave a crease
##   "turn": true            turn the paper over
##   "to": [points]          open it up or press it flat: the paper takes
##                           this outline (the parts no flat fold can show)
## with "only" (which plies fold), "ply" (what the folded part becomes),
## "plies" and "face" (for "to"), "marks" (lines on the result) and
## "arrows" (which way to pull). Coordinates are in sheet widths, y up.

const R2: float = 0.70710678
## Where the left corner of the cup lands on the right edge, and the crease that takes it there.
const CUP_LAND: Vector2 = Vector2(0.29289, 0.41421)
const CUP_FOOT: float = 0.12132
## Where the sampan's second folds reach the top edge, and how tall its point is after them.
const SAMPAN_REACH: float = 0.10355
const SAMPAN_PEAK: float = 0.20711

const FRONT: Color = Color("fffdf8")
const BACK: Color = Color("cfe3f5")
const EDGE: Color = Color("1f1b16")
const CREASE: Color = Color("9a8f80")
const GRAB: Color = Color("f3b63a")

static var _steps: Dictionary[StringName, Array] = {}
static var _states: Dictionary[StringName, Array] = {}


## The outline of the sheet a fold starts from.
static func sheet(id: StringName) -> PackedVector2Array:
	match id:
		&"boat", &"hat":
			return PackedVector2Array([Vector2(-0.5, -R2), Vector2(0.5, -R2), Vector2(0.5, R2), Vector2(-0.5, R2)])
		&"cup", &"box":
			return PackedVector2Array([Vector2(0.0, -R2), Vector2(R2, 0.0), Vector2(0.0, R2), Vector2(-R2, 0.0)])
	return PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])


static func has(id: StringName) -> bool:
	return not steps(id).is_empty()


## The steps of a fold, in order.
static func steps(id: StringName) -> Array:
	if not _steps.has(id):
		_steps[id] = _write(id)
	return _steps[id]


## The paper before each step, and after the last.
static func states(id: StringName) -> Array:
	if _states.has(id):
		return _states[id]
	var paper: PaperSheet = PaperSheet.flat(sheet(id))
	var all: Array = [paper]
	for step: Dictionary in steps(id):
		var next: PaperSheet = null
		if step.has("fold"):
			var fold: Array = step["fold"]
			next = paper.folded(fold[0], fold[1], fold[2], step.get("only", []), step.get("ply", -1))
		elif step.has("crease"):
			var crease: Array = step["crease"]
			next = paper.copy()
			next.creases.append(paper.across(crease[0], crease[1]))
		elif step.has("turn"):
			next = paper.turned()
		else:
			next = PaperSheet.new()
			for ply: int in step.get("plies", 1):
				next.shapes.append(PackedVector2Array(step["to"]))
				next.plies.append(ply)
				next.faces.append(step.get("face", 1))
			for mark: Array in step.get("marks", []):
				next.marks.append(PackedVector2Array(mark))
		all.append(next)
		paper = next
	_states[id] = all
	return all


## The room every stage of a fold needs, so that the paper is drawn at one size all the way through.
static func room(id: StringName) -> Rect2:
	var all: Array = states(id)
	var box: Rect2 = (all[0] as PaperSheet).bounds()
	for paper: PaperSheet in all:
		box = box.merge(paper.bounds())
	return box


## Where the corner to pick up is in a step, and where it goes. Both are
## Vector2.INF for a step with nothing to drag.
static func handle(step: Dictionary) -> Array:
	var line: Array = step.get("fold", step.get("crease", []))
	if line.is_empty():
		return [Vector2.INF, Vector2.INF]
	return [line[2], PaperSheet.mirror(line[2], line[0], line[1])]


## How to get from sheet widths to a place on a canvas: the fold drawn as
## big as will go in [param where], the same size at every step.
static func onto(id: StringName, where: Rect2) -> Transform2D:
	var box: Rect2 = room(id)
	var size: float = minf(where.size.x / maxf(box.size.x, 0.01), where.size.y / maxf(box.size.y, 0.01))
	var middle: Vector2 = box.get_center()
	return Transform2D(Vector2(size, 0.0), Vector2(0.0, -size), where.get_center() - Vector2(middle.x * size, -middle.y * size))


## The same, for one step: the paper is the size it is at every step, and
## this step's paper, before and after, sits in the middle of [param where].
static func onto_step(id: StringName, index: int, where: Rect2) -> Transform2D:
	var all: Array = states(id)
	var box: Rect2 = (all[index] as PaperSheet).bounds().merge((all[index + 1] as PaperSheet).bounds())
	var ends: Array = handle(steps(id)[index])
	if ends[1] != Vector2.INF:
		box = box.expand(ends[1])
	var whole: Transform2D = onto(id, where)
	var size: float = whole.x.x
	# No bigger than fits, if this step's paper and the room it moves through are wider than the sheet it began as.
	size = minf(size, minf(where.size.x / maxf(box.size.x, 0.01), where.size.y / maxf(box.size.y, 0.01)))
	var middle: Vector2 = box.get_center()
	return Transform2D(Vector2(size, 0.0), Vector2(0.0, -size), where.get_center() - Vector2(middle.x * size, -middle.y * size))


## Draws the paper as it lies.
static func draw_paper(canvas: CanvasItem, paper: PaperSheet, place: Transform2D, thick: float) -> void:
	for index: int in paper.shapes.size():
		_piece(canvas, place * paper.shapes[index], paper.faces[index] != 0, thick, 0.0)
	for crease: PackedVector2Array in paper.creases:
		canvas.draw_line(place * crease[0], place * crease[1], CREASE, thick * 0.6)
	for mark: PackedVector2Array in paper.marks:
		canvas.draw_line(place * mark[0], place * mark[1], EDGE, thick * 0.7)


## Draws a step part way through: [param done] is 0 before it and 1 after.
## With [param guides], the fold line, the arrow and the corner to pick up are drawn too.
static func draw_step(
	canvas: CanvasItem, before: PaperSheet, step: Dictionary, after: PaperSheet, done: float, place: Transform2D,
	thick: float, guides: bool,
) -> void:
	var line: Array = step.get("fold", step.get("crease", []))
	if done >= 1.0:
		draw_paper(canvas, after, place, thick)
	elif done <= 0.0 and not step.has("to"):
		draw_paper(canvas, before, place, thick)
	elif not line.is_empty():
		var parts: Array = before.split(line[0], line[1], line[2], step.get("only", []))
		for piece: Array in parts[0]:
			_piece(canvas, place * (piece[0] as PackedVector2Array), (piece[2] as int) != 0, thick, 0.0)
		for crease: PackedVector2Array in before.creases:
			canvas.draw_line(place * crease[0], place * crease[1], CREASE, thick * 0.6)
		var moving: Array = parts[1]
		if done > 0.5:
			moving = moving.duplicate()
			moving.reverse()
		for piece: Array in moving:
			var lifted: PackedVector2Array = PackedVector2Array()
			for point: Vector2 in piece[0] as PackedVector2Array:
				lifted.append(place * point.lerp(PaperSheet.mirror(point, line[0], line[1]), done))
			_piece(canvas, lifted, ((piece[2] as int) != 0) == (done <= 0.5), thick, sin(done * PI) * 0.18)
	elif step.has("turn"):
		var paper: PaperSheet = before if done < 0.5 else after
		var squash: float = absf(1.0 - 2.0 * done)
		var middle: float = (place * before.bounds().get_center()).x
		var squashed: Transform2D = Transform2D(Vector2(squash, 0.0), Vector2(0.0, 1.0), Vector2(middle * (1.0 - squash), 0.0)) * place
		draw_paper(canvas, paper, squashed, thick)
	else:
		if done <= 0.0:
			draw_paper(canvas, before, place, thick)
		else:
			var from: PackedVector2Array = PaperSheet.evenly(before.hull())
			var to: PackedVector2Array = PaperSheet.evenly(PackedVector2Array(step["to"]))
			var melted: PackedVector2Array = PackedVector2Array()
			for index: int in from.size():
				melted.append(place * from[index].lerp(to[index], done))
			_piece(canvas, melted, step.get("face", 1) != 0, thick, 0.0)
	if not guides or done > 0.02:
		return
	if not line.is_empty():
		var reach: PackedVector2Array = before.across(line[0], line[1])
		canvas.draw_dashed_line(place * reach[0], place * reach[1], EDGE, thick * 0.8, thick * 5.0)
		var ends: Array = handle(step)
		_arrow(canvas, place * (ends[0] as Vector2), place * (ends[1] as Vector2), thick, step.has("crease"))
		canvas.draw_circle(place * (ends[1] as Vector2), thick * 5.0, GRAB, false, thick * 1.2)
		canvas.draw_circle(place * (ends[0] as Vector2), thick * 5.5, GRAB)
		canvas.draw_circle(place * (ends[0] as Vector2), thick * 5.5, EDGE, false, thick * 0.8)
	for arrow: Array in step.get("arrows", []):
		_arrow(canvas, place * (arrow[0] as Vector2), place * (arrow[1] as Vector2), thick, false)
	if step.has("turn"):
		var box: Rect2 = before.bounds()
		var low: float = box.position.y - box.size.y * 0.12
		_arrow(canvas, place * Vector2(box.position.x + box.size.x * 0.25, low), place * Vector2(box.end.x - box.size.x * 0.25, low), thick, true)


static func _piece(canvas: CanvasItem, outline: PackedVector2Array, front: bool, thick: float, shade: float) -> void:
	if outline.size() < 3 or PaperSheet.area(outline) < 1.0:
		if outline.size() >= 2:
			canvas.draw_polyline(outline, EDGE, thick)
		return
	canvas.draw_colored_polygon(outline, (FRONT if front else BACK).darkened(shade))
	var closed: PackedVector2Array = outline.duplicate()
	closed.append(outline[0])
	canvas.draw_polyline(closed, EDGE, thick, true)


## A bowed arrow from one place to another. A crease's arrow has a head at both ends: there and back.
static func _arrow(canvas: CanvasItem, from: Vector2, to: Vector2, thick: float, both: bool) -> void:
	var span: Vector2 = to - from
	if span.length() < 1.0:
		return
	var bow: Vector2 = Vector2(span.y, -span.x) * 0.22
	if bow.y > 0.0:
		bow = -bow
	var curve: PackedVector2Array = PackedVector2Array()
	for index: int in 17:
		var along: float = 0.08 + 0.84 * float(index) / 16.0
		curve.append(from.lerp(to, along) + bow * 4.0 * along * (1.0 - along))
	canvas.draw_polyline(curve, EDGE, thick * 0.9, true)
	_head(canvas, curve[curve.size() - 1], curve[curve.size() - 1] - curve[curve.size() - 3], thick)
	if both:
		_head(canvas, curve[0], curve[0] - curve[2], thick)


static func _head(canvas: CanvasItem, tip: Vector2, toward: Vector2, thick: float) -> void:
	var along: Vector2 = toward.normalized()
	var across: Vector2 = Vector2(-along.y, along.x)
	var long: float = thick * 6.0
	canvas.draw_colored_polygon(
		PackedVector2Array([tip + along * long * 0.4, tip - along * long * 0.6 + across * long * 0.45, tip - along * long * 0.6 - across * long * 0.45]), EDGE
	)


static func _write(id: StringName) -> Array:
	match id:
		&"boat":
			return _hat("Fold the little corners that stick out round the edges, so it is a neat triangle. That is a paper hat.") + [
				{
					"say": "Put your thumbs inside the hat and pull the front and back apart until the two ends meet. Press it flat into a square.",
					"to": [Vector2(0.0, 0.0), Vector2(-0.35355, -0.35355), Vector2(0.0, -R2), Vector2(0.35355, -0.35355)], "plies": 2,
					"arrows": [[Vector2(-0.46, -0.56), Vector2(-0.1, -0.62)], [Vector2(0.46, -0.56), Vector2(0.1, -0.62)]],
				},
				{
					"say": "Fold the front bottom corner up to the top corner.",
					"fold": [Vector2(-0.35355, -0.35355), Vector2(0.35355, -0.35355), Vector2(0.0, -R2)], "only": [1],
				},
				{"say": "Turn the paper over.", "turn": true},
				{
					"say": "Fold this bottom corner up too.",
					"fold": [Vector2(-0.35355, -0.35355), Vector2(0.35355, -0.35355), Vector2(0.0, -R2)], "only": [0],
				},
				{
					"say": "Open it from underneath again, the same way, and press it flat into a smaller square.",
					"to": [Vector2(0.0, 0.0), Vector2(-0.25, -0.25), Vector2(0.0, -0.5), Vector2(0.25, -0.25)], "plies": 2,
					"arrows": [[Vector2(-0.33, -0.4), Vector2(-0.08, -0.45)], [Vector2(0.33, -0.4), Vector2(0.08, -0.45)]],
				},
				{
					"say": "Hold the two points at the top and pull them gently apart. The boat opens. Pinch along the bottom so it stands.",
					"to": [
						Vector2(-0.36, -0.2), Vector2(-0.1, -0.2), Vector2(0.0, -0.04), Vector2(0.1, -0.2), Vector2(0.36, -0.2),
						Vector2(0.2, -0.4), Vector2(-0.2, -0.4),
					],
					"marks": [[Vector2(-0.1, -0.2), Vector2(0.1, -0.2)], [Vector2(0.0, -0.04), Vector2(0.0, -0.4)]],
					"arrows": [[Vector2(-0.05, 0.05), Vector2(-0.32, -0.02)], [Vector2(0.05, 0.05), Vector2(0.32, -0.02)]],
				},
			]
		&"hat":
			return _hat("Fold the little corners that stick out round the edges, so it is a neat triangle. That is a paper hat. Set it on the water on its brim.")
		&"cup":
			var land: Vector2 = CUP_LAND
			return [
				{
					"say": "Start with a square, a corner toward you. Fold the bottom corner up to the top corner.",
					"fold": [Vector2(-R2, 0.0), Vector2(R2, 0.0), Vector2(0.0, -R2)], "ply": 1,
				},
				{
					"say": "Fold the left corner across to the right edge. Its top edge should lie level.",
					"fold": [Vector2(-CUP_FOOT, 0.0), Vector2(-land.x, land.y), Vector2(-R2, 0.0)],
				},
				{
					"say": "Fold the right corner across to the left edge, the same way.",
					"fold": [Vector2(CUP_FOOT, 0.0), Vector2(land.x, land.y), Vector2(R2, 0.0)],
				},
				{
					"say": "Fold the front top corner down over the flaps.",
					"fold": [Vector2(-land.x, land.y), Vector2(land.x, land.y), Vector2(0.0, R2)], "only": [1],
				},
				{"say": "Turn the paper over.", "turn": true},
				{
					"say": "Fold this top corner down too.",
					"fold": [Vector2(-land.x, land.y), Vector2(land.x, land.y), Vector2(0.0, R2)], "only": [0],
				},
				{
					"say": "Squeeze the two sides gently. The cup opens.",
					"to": [
						Vector2(-CUP_FOOT, 0.0), Vector2(CUP_FOOT, 0.0), Vector2(0.26, land.y), Vector2(0.13, land.y + 0.05),
						Vector2(-0.13, land.y + 0.05), Vector2(-0.26, land.y),
					],
					"marks": [[Vector2(-0.26, land.y), Vector2(-0.13, land.y - 0.04)], [Vector2(-0.13, land.y - 0.04), Vector2(0.13, land.y - 0.04)], [Vector2(0.13, land.y - 0.04), Vector2(0.26, land.y)]],
					"arrows": [[Vector2(-0.45, 0.2), Vector2(-0.27, 0.2)], [Vector2(0.45, 0.2), Vector2(0.27, 0.2)]],
				},
			]
		&"sampan":
			var reach: float = SAMPAN_REACH
			var peak: float = SAMPAN_PEAK
			return [
				{
					"say": "Start with a square. Fold the bottom edge up to the top edge, crease it well, and open it again.",
					"crease": [Vector2(-0.5, 0.0), Vector2(0.5, 0.0), Vector2(0.0, -0.5)],
				},
				{"say": "Fold the bottom edge up to the crease in the middle.", "fold": [Vector2(-0.5, -0.25), Vector2(0.5, -0.25), Vector2(0.0, -0.5)]},
				{"say": "Fold the top edge down to the middle.", "fold": [Vector2(-0.5, 0.25), Vector2(0.5, 0.25), Vector2(0.0, 0.5)]},
				{"say": "Fold the bottom left corner in to the middle line.", "fold": [Vector2(-0.5, 0.0), Vector2(-0.25, -0.25), Vector2(-0.5, -0.25)]},
				{"say": "And the top left corner.", "fold": [Vector2(-0.5, 0.0), Vector2(-0.25, 0.25), Vector2(-0.5, 0.25)]},
				{"say": "The bottom right corner.", "fold": [Vector2(0.5, 0.0), Vector2(0.25, -0.25), Vector2(0.5, -0.25)]},
				{"say": "And the top right corner.", "fold": [Vector2(0.5, 0.0), Vector2(0.25, 0.25), Vector2(0.5, 0.25)]},
				{
					"say": "Fold the slanting edge at the bottom left in to the middle line again. The point gets sharper.",
					"fold": [Vector2(-0.5, 0.0), Vector2(reach, -0.25), Vector2(-0.25, -0.25)],
				},
				{"say": "The same at the top left.", "fold": [Vector2(-0.5, 0.0), Vector2(reach, 0.25), Vector2(-0.25, 0.25)]},
				{"say": "The bottom right.", "fold": [Vector2(0.5, 0.0), Vector2(-reach, -0.25), Vector2(0.25, -0.25)]},
				{"say": "And the top right.", "fold": [Vector2(0.5, 0.0), Vector2(-reach, 0.25), Vector2(0.25, 0.25)]},
				{"say": "Fold the bottom corner up to the middle.", "fold": [Vector2(-0.5, -peak * 0.5), Vector2(0.5, -peak * 0.5), Vector2(0.0, -peak)]},
				{"say": "Fold the top corner down to the middle.", "fold": [Vector2(-0.5, peak * 0.5), Vector2(0.5, peak * 0.5), Vector2(0.0, peak)]},
				{
					"say": "Open the slit along the middle. Hold both sides and turn the whole thing inside out, one end at a time. Go gently: this is the tricky part.",
					"to": [
						Vector2(-0.47, 0.0), Vector2(-0.3, -0.12), Vector2(0.3, -0.12), Vector2(0.47, 0.0), Vector2(0.3, 0.12), Vector2(-0.3, 0.12),
					],
					"marks": [[Vector2(-0.22, -0.12), Vector2(-0.22, 0.12)], [Vector2(0.22, -0.12), Vector2(0.22, 0.12)], [Vector2(-0.47, 0.0), Vector2(-0.22, 0.0)], [Vector2(0.47, 0.0), Vector2(0.22, 0.0)]],
					"arrows": [[Vector2(-0.1, 0.02), Vector2(-0.1, 0.3)], [Vector2(0.1, -0.02), Vector2(0.1, -0.3)]],
				},
			]
		&"box":
			var half: float = 0.35355
			var wall: float = 0.17678
			return [
				{
					"say": "Start with a square, a corner toward you. Fold the bottom corner up to the top corner, crease it, and open it again.",
					"crease": [Vector2(-R2, 0.0), Vector2(R2, 0.0), Vector2(0.0, -R2)],
				},
				{
					"say": "Fold the left corner over to the right corner, crease it, and open it again.",
					"crease": [Vector2(0.0, -R2), Vector2(0.0, R2), Vector2(-R2, 0.0)],
				},
				{"say": "Fold the top corner down to the middle, where the creases cross.", "fold": [Vector2(-half, half), Vector2(half, half), Vector2(0.0, R2)]},
				{"say": "Fold the bottom corner up to the middle.", "fold": [Vector2(-half, -half), Vector2(half, -half), Vector2(0.0, -R2)]},
				{"say": "The left corner.", "fold": [Vector2(-half, -half), Vector2(-half, half), Vector2(-R2, 0.0)]},
				{"say": "And the right corner. Now it is a smaller square.", "fold": [Vector2(half, -half), Vector2(half, half), Vector2(R2, 0.0)]},
				{"say": "Fold the bottom edge up to the middle, crease it, and open it again.", "crease": [Vector2(-half, -wall), Vector2(half, -wall), Vector2(0.0, -half)]},
				{"say": "The same with the top edge.", "crease": [Vector2(-half, wall), Vector2(half, wall), Vector2(0.0, half)]},
				{"say": "The left edge.", "crease": [Vector2(-wall, -half), Vector2(-wall, half), Vector2(-half, 0.0)]},
				{"say": "And the right edge.", "crease": [Vector2(wall, -half), Vector2(wall, half), Vector2(half, 0.0)]},
				{
					"say": "Open the left flap and the right flap out flat again.",
					"to": [Vector2(-R2, 0.0), Vector2(-half, -half), Vector2(half, -half), Vector2(R2, 0.0), Vector2(half, half), Vector2(-half, half)],
					"marks": [
						[Vector2(-half, -wall), Vector2(half, -wall)], [Vector2(-half, wall), Vector2(half, wall)], [Vector2(-wall, -half), Vector2(-wall, half)],
						[Vector2(wall, -half), Vector2(wall, half)], [Vector2(-half, -half), Vector2(-half, half)], [Vector2(half, -half), Vector2(half, half)],
					],
					"arrows": [[Vector2(-0.1, 0.0), Vector2(-0.6, 0.0)], [Vector2(0.1, 0.0), Vector2(0.6, 0.0)]],
				},
				{
					"say": "Fold the top and bottom edges in on their creases and stand them up. They are two walls.",
					"to": [Vector2(-R2, 0.0), Vector2(-half, -wall), Vector2(half, -wall), Vector2(R2, 0.0), Vector2(half, wall), Vector2(-half, wall)],
					"marks": [[Vector2(-wall, -wall), Vector2(-wall, wall)], [Vector2(wall, -wall), Vector2(wall, wall)], [Vector2(-half, -wall), Vector2(-half, wall)], [Vector2(half, -wall), Vector2(half, wall)]],
				},
				{
					"say": "Lift the left point. The corners fold in on the creases you made. Wrap the point over the end and press it down inside. Do the same on the right. Ask someone to help the first time.",
					"to": [Vector2(-0.3, -0.16), Vector2(0.08, -0.16), Vector2(0.3, 0.0), Vector2(0.3, 0.2), Vector2(-0.08, 0.2), Vector2(-0.3, 0.04)],
					"marks": [
						[Vector2(-0.3, 0.04), Vector2(0.08, 0.04)], [Vector2(0.08, 0.04), Vector2(0.3, 0.2)], [Vector2(0.08, 0.04), Vector2(0.08, -0.16)],
						[Vector2(-0.08, 0.2), Vector2(-0.08, 0.04)],
					],
				},
			]
	return []


## The first seven steps of the boat, which are a hat. The last sentence differs.
static func _hat(last: String) -> Array:
	return [
		{
			"say": "Start with a whole sheet, a short side toward you. Fold the top edge down to the bottom edge.",
			"fold": [Vector2(-0.5, 0.0), Vector2(0.5, 0.0), Vector2(0.0, R2)], "ply": 1,
		},
		{
			"say": "The folded edge is at the top. Fold the top left corner down to the middle.",
			"fold": [Vector2(0.0, 0.0), Vector2(-0.5, -0.5), Vector2(-0.5, 0.0)],
		},
		{"say": "Fold the top right corner down to meet it.", "fold": [Vector2(0.0, 0.0), Vector2(0.5, -0.5), Vector2(0.5, 0.0)]},
		{
			"say": "Fold the front strip at the bottom up, over the triangles.",
			"fold": [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.0, -R2)], "only": [1],
		},
		{"say": "Turn the paper over.", "turn": true},
		{"say": "Fold this strip up too.", "fold": [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.0, -R2)], "only": [0]},
		{
			"say": last,
			"to": [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.0, 0.0)], "plies": 2,
			"marks": [[Vector2(-0.293, -0.293), Vector2(0.293, -0.293)]],
		},
	]
