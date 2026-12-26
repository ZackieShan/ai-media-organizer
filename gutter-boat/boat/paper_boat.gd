class_name PaperBoat
extends FloatingBody
## Something folded from a sheet of paper and set on the water: the paper
## boat, or any other page of the origami book. It floats well, because
## its walls keep a lot of water out for very little weight, and it does
## not last, because it is paper.
##
## Each part of the hull soaks by itself: fastest where it sits deepest
## and where water comes over the side, and the wet spreads through the
## paper from there. Wet paper forgets its creases. Once a part of the
## hull is wet enough its folds let go, its wall sags outward and lies
## down, and it keeps less water out, so the boat lists toward its
## wettest side, ships water there, and that side soaks faster still. A
## fold whose layers lock each other holds its shape for longer.
##
## The paper boat is the model made in Blender (art/models/paper_boat.glb),
## stretched to its sizes. The other folds are drawn in code.

## A fold has begun to come undone (1), the hull is opening out (2), it is a flat sheet (3).
signal fold_gave(stage: int)
## The hull has gone over on its side, and water is coming in.
signal tipped_over

const DRY_COLOR: Color = Color(0.97, 0.95, 0.88)

## Size the Blender model was made at: beam, side height, length.
const MODEL_SIZE: Vector3 = Vector3(0.065, 0.026, 0.15)
## How often the hull is redrawn as it sags.
const REDRAW_EVERY: float = 0.12

## The hull as modelled in Blender. Leave empty to draw the hull in code.
@export var model: PackedScene

## Which page of the origami book this is. Leave empty for the plain paper boat.
var fold: OrigamiFold = null
## How wet each part of the hull is, from 0 to 1: one for each float point.
var point_soak: PackedFloat32Array = PackedFloat32Array()
## How far the folds of each part of the hull have come undone, from 0 to 1.
var point_undone: PackedFloat32Array = PackedFloat32Array()
## How far the folds have come undone over the whole hull, from 0 to 1.
var undone: float = 0.0

var _paper: ShaderMaterial = null
var _side: float = 0.026
var _length: float = 0.15
var _beam: float = 0.065
var _locks: float = 0.7
## The hull as drawn when dry: corners of its triangles, three by three.
var _dry_hull: PackedVector3Array = PackedVector3Array()
var _dry_points: PackedVector3Array = PackedVector3Array()
var _dry_footprints: PackedFloat32Array = PackedFloat32Array()
var _dry_windage: float = 0.0
var _drawn_for: float = -1.0
var _redraw_in: float = 0.0
var _stage: int = 0
var _on_its_side: bool = false

@onready var _hull: MeshInstance3D = $Hull
@onready var _collision: CollisionShape3D = $Collision


func _ready() -> void:
	material_id = &"paper"
	_length = tuning.paper_boat_length
	_beam = tuning.paper_boat_beam
	_side = tuning.paper_boat_side_height
	_locks = tuning.paper_boat_locks
	var wind_catch: float = 1.7
	if fold != null:
		_length = fold.length
		_beam = fold.beam
		_side = fold.side
		_locks = fold.locks
		wind_catch = fold.wind_catch
		# The same paper, in a different shape.
		material = (tuning.paper as BoatMaterial).duplicate() as BoatMaterial
		material.display_name = fold.display_name
		material.weight = fold.weight
		material.stability = fold.stability
	float_depth = _side
	_paper = PartLook.paper_look(DRY_COLOR)
	var shape: OrigamiFold.Shape = fold.shape if fold != null else OrigamiFold.Shape.BOAT
	var corners: PackedVector3Array = PackedVector3Array()
	match shape:
		OrigamiFold.Shape.HAT:
			corners = _build_hat()
		OrigamiFold.Shape.CUP:
			corners = _build_cup()
		OrigamiFold.Shape.SAMPAN:
			corners = _build_sampan()
		OrigamiFold.Shape.BOX:
			corners = _build_box()
		_:
			corners = _build_boat()
	var solid: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	solid.points = corners
	_collision.shape = solid
	windage = _length * _side * wind_catch
	_dry_windage = windage
	# Every float point keeps an equal share of the water out, and soaks by itself.
	var count: int = float_points.size()
	_dry_points = float_points.duplicate()
	point_soak.resize(count)
	point_soak.fill(0.0)
	point_undone.resize(count)
	point_undone.fill(0.0)
	point_footprints.resize(count)
	point_footprints.fill(volume / float(count) / _side)
	_dry_footprints = point_footprints.duplicate()
	point_depths.resize(count)
	point_depths.fill(_side)
	_draw_hull()
	super._ready()


func _process(delta: float) -> void:
	# It is dark where it sits in the water, and the wet climbs from there as it soaks.
	_paper.set_shader_parameter(&"soak", sogginess)
	_paper.set_shader_parameter(&"water_y", water_level)
	_paper.set_shader_parameter(&"wick_height", sogginess * _side * 2.4)
	_redraw_in -= delta
	if _redraw_in <= 0.0 and absf(sogginess + undone - _drawn_for) > 0.004:
		_redraw_in = REDRAW_EVERY
		_draw_hull()


## A few grams of paper cannot keep a speed the air would not let it
## have: thrown up by a wave or knocked by something heavy, it is slowed
## at once, as a sheet of paper is.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var rise: float = state.linear_velocity.y
	var thick_air: float = 0.5 * tuning.air_density * tuning.air_drag * _length * _beam * 0.6 / maxf(mass, 0.0001)
	state.linear_velocity.y = rise / (1.0 + thick_air * absf(rise) * state.step)
	var speed: float = state.linear_velocity.length()
	if speed > tuning.paper_top_speed:
		state.linear_velocity *= tuning.paper_top_speed / speed


## Soaks each part of the hull by itself, and lets its folds go as it does.
func _soak(delta: float) -> void:
	var count: int = point_soak.size()
	if material.soak_rate <= 0.0 or count == 0 or point_wet.size() != count:
		return
	if wet_fraction <= 0.0 and pelted <= 0.0:
		return
	var mean: float = 0.0
	for index: int in count:
		mean += point_soak[index]
	mean /= float(count)
	var total: float = 0.0
	var most_undone: float = 0.0
	var all_undone: float = 0.0
	var opens_from: float = lerpf(tuning.fold_opens_loose, tuning.fold_opens_locked, _locks)
	var kept_out: float = 0.0
	# Over on its side, an open shape has no wall between the water and its inside.
	var on_its_side: bool = wet_fraction > 0.0 and global_transform.basis.y.y < cos(deg_to_rad(tuning.paper_ships_lean))
	if on_its_side and not _on_its_side:
		tipped_over.emit()
	_on_its_side = on_its_side
	for index: int in count:
		# Paper in the water drinks fastest. Paper above it gets what the rain and the spray bring.
		var under: float = minf(point_wet[index], 1.0)
		var over_the_side: float = 1.0 if on_its_side else clampf((point_wet[index] - 1.0) * 2.0, 0.0, 1.0)
		var rate: float = material.soak_rate * (tuning.paper_dry_soak + (2.0 - 2.0 * tuning.paper_dry_soak) * under) * (
			1.0 + tuning.splash_soak_boost * splashed + tuning.swamp_soak_boost * over_the_side
		)
		# The wet spreads through the sheet, from the wetter parts to the drier.
		var wet: float = point_soak[index] + rate * delta + (mean - point_soak[index]) * tuning.paper_wick_rate * delta
		wet = clampf(wet, 0.0, 1.0)
		point_soak[index] = wet
		total += wet
		# Wet paper forgets its creases.
		var gone: float = clampf((wet - opens_from) / maxf(tuning.fold_open_span, 0.01), 0.0, 1.0)
		point_undone[index] = gone
		most_undone = maxf(most_undone, gone)
		all_undone += gone
		# A wall that has lain down keeps less water out, and soggy paper lets it through.
		var wall: float = _side * (1.0 - tuning.fold_flatten * gone)
		point_depths[index] = wall
		point_footprints[index] = _dry_footprints[index] * (1.0 - wet * tuning.paper_leak)
		float_points[index].y = _dry_points[index].y - (_side - wall) * 0.5
		kept_out += _dry_footprints[index] * wall
	sogginess = total / float(count)
	undone = all_undone / float(count)
	volume = kept_out
	windage = _dry_windage * (1.0 - tuning.fold_flatten * undone * 0.8)
	# Wet paper weighs more than dry.
	var soaked: float = material.weight * (1.0 + tuning.soggy_weight_gain * sogginess)
	if absf(soaked - mass) > material.weight * 0.02:
		mass = soaked
	var stage: int = 3 if undone > 0.95 else (2 if undone > 0.5 else (1 if most_undone > 0.2 else 0))
	if stage > _stage:
		_stage = stage
		fold_gave.emit(stage)


## The water the hull can still keep out: what its walls, as they stand now, hold back.
func dry_volume() -> float:
	if point_footprints.size() != point_depths.size() or point_depths.is_empty():
		return super.dry_volume()
	var keeps_out: float = 0.0
	for index: int in point_depths.size():
		keeps_out += point_footprints[index] * point_depths[index]
	return maxf(keeps_out, material.buoyancy * material.weight / tuning.water_density)


## How soft and how far undone the paper is at a place on the hull: the
## nearer a float point, the more that point's paper counts.
func _paper_at(place: Vector3) -> Vector2:
	var weight_sum: float = 0.0
	var soak_sum: float = 0.0
	var undone_sum: float = 0.0
	var reach: float = maxf(_length, _beam) * 0.25
	for index: int in _dry_points.size():
		var away: float = Vector2(place.x - _dry_points[index].x, place.z - _dry_points[index].z).length() / reach
		var weight: float = 1.0 / (0.05 + away * away)
		weight_sum += weight
		soak_sum += weight * point_soak[index]
		undone_sum += weight * point_undone[index]
	if weight_sum <= 0.0:
		return Vector2.ZERO
	return Vector2(soak_sum, undone_sum) / weight_sum


## Draws the hull as it is now: limp where it is wet, and with its walls
## lying outward where the folds have let go.
func _draw_hull() -> void:
	_drawn_for = sogginess + undone
	var bottom: float = -_side * 0.5
	var corners: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	corners.resize(_dry_hull.size())
	normals.resize(_dry_hull.size())
	var changes: bool = sogginess > 0.0
	for index: int in _dry_hull.size():
		var corner: Vector3 = _dry_hull[index]
		if changes:
			var paper: Vector2 = _paper_at(corner)
			var up: float = maxf(corner.y - bottom, 0.0)
			var stands: float = (1.0 - tuning.paper_slump * paper.x) * (1.0 - tuning.fold_flatten * paper.y)
			# What the wall loses in height it gains in reach: it lies down outward.
			var out: Vector2 = Vector2(corner.x, corner.z)
			var lies: float = up * (1.0 - stands) * tuning.fold_splay
			if out.length() > 0.0001:
				out += out.normalized() * lies
			corner = Vector3(out.x, bottom + up * stands, out.y)
		corners[index] = corner
	for index: int in range(0, corners.size(), 3):
		var normal: Vector3 = (corners[index + 2] - corners[index]).cross(corners[index + 1] - corners[index]).normalized()
		normals[index] = normal
		normals[index + 1] = normal
		normals[index + 2] = normal
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _paper)
	_hull.mesh = mesh


## Adds a triangle to the hull, its front facing [param facing].
func _face(p0: Vector3, p1: Vector3, p2: Vector3, facing: Vector3) -> void:
	if (p2 - p0).cross(p1 - p0).dot(facing) < 0.0:
		_dry_hull.append_array(PackedVector3Array([p0, p2, p1]))
	else:
		_dry_hull.append_array(PackedVector3Array([p0, p1, p2]))


## Adds the walls between a lower ring of corners and an upper one, facing outward.
func _walls(lower: PackedVector3Array, upper: PackedVector3Array) -> void:
	for index: int in lower.size():
		var next: int = (index + 1) % lower.size()
		var away: Vector3 = (lower[index] + lower[next] + upper[index] + upper[next]) * 0.25
		away.y = 0.0
		_face(lower[index], lower[next], upper[next], away)
		_face(lower[index], upper[next], upper[index], away)


## Adds a flat floor or deck inside a ring of corners.
func _floor(ring: PackedVector3Array, facing: Vector3) -> void:
	var middle: Vector3 = Vector3.ZERO
	for corner: Vector3 in ring:
		middle += corner
	middle /= float(ring.size())
	for index: int in ring.size():
		_face(middle, ring[index], ring[(index + 1) % ring.size()], facing)


static func _ring(across: PackedVector2Array, height: float) -> PackedVector3Array:
	var ring: PackedVector3Array = PackedVector3Array()
	for point: Vector2 in across:
		ring.append(Vector3(point.x, height, point.y))
	return ring


## Sets the float points inside a rim, and the water the hull keeps out
## between its floor and its rim.
func _float_in(rim: PackedVector2Array, floor_area: float, pulled_in: float = 0.72) -> void:
	float_points = PackedVector3Array()
	for point: Vector2 in PaperSheet.evenly(rim, 8):
		float_points.append(Vector3(point.x, 0.0, point.y) * pulled_in)
	var rim_area: float = PaperSheet.area(rim)
	volume = _side / 3.0 * (rim_area + floor_area + sqrt(rim_area * floor_area))


## The pointed boat with a peak in the middle.
func _build_boat() -> PackedVector3Array:
	var half_length: float = _length * 0.5
	var half_beam: float = _beam * 0.5
	var bottom: float = -_side * 0.5
	var rim: float = _side * 0.5
	# Bottom of the hull: a small flat diamond.
	var keel_bow: Vector3 = Vector3(0.0, bottom, -half_length * 0.55)
	var keel_stern: Vector3 = Vector3(0.0, bottom, half_length * 0.55)
	var keel_port: Vector3 = Vector3(-half_beam * 0.5, bottom, 0.0)
	var keel_starboard: Vector3 = Vector3(half_beam * 0.5, bottom, 0.0)
	# Top edge: pointed, raised ends and a wide middle.
	var bow: Vector3 = Vector3(0.0, rim + _side * 0.4, -half_length)
	var stern: Vector3 = Vector3(0.0, rim + _side * 0.4, half_length)
	var port: Vector3 = Vector3(-half_beam, rim, 0.0)
	var starboard: Vector3 = Vector3(half_beam, rim, 0.0)
	if not _use_model():
		# Inside: a crease along the middle, and the sail standing on it.
		var crease_bow: Vector3 = Vector3(0.0, bottom + _side * 0.3, -half_length * 0.5)
		var crease_stern: Vector3 = Vector3(0.0, bottom + _side * 0.3, half_length * 0.5)
		var peak: Vector3 = Vector3(0.0, rim + _side * 1.3, 0.0)
		_walls(PackedVector3Array([keel_bow, keel_port, keel_stern, keel_starboard]), PackedVector3Array([bow, port, stern, starboard]))
		_floor(PackedVector3Array([keel_bow, keel_port, keel_stern, keel_starboard]), Vector3.DOWN)
		for triangle: Array in [
			[bow, port, crease_bow], [port, crease_stern, crease_bow], [port, stern, crease_stern],
			[bow, starboard, crease_bow], [starboard, crease_stern, crease_bow], [starboard, stern, crease_stern],
		]:
			_face(triangle[0], triangle[1], triangle[2], Vector3.UP)
		_face(crease_bow, peak, crease_stern, Vector3.RIGHT)
	# The hull is a diamond that widens from its small flat bottom to its rim.
	var rim_area: float = _length * _beam * 0.5
	var bottom_area: float = rim_area * 0.55 * 0.5
	volume = _side / 3.0 * (rim_area + bottom_area + sqrt(rim_area * bottom_area))
	# Float points at half the height of the sides: the ends, the sides and the quarters.
	float_points = PackedVector3Array([
		Vector3(0.0, 0.0, -half_length * 0.8),
		Vector3(0.0, 0.0, half_length * 0.8),
		Vector3(-half_beam * 0.85, 0.0, 0.0),
		Vector3(half_beam * 0.85, 0.0, 0.0),
		Vector3(-half_beam * 0.5, 0.0, -half_length * 0.45),
		Vector3(half_beam * 0.5, 0.0, -half_length * 0.45),
		Vector3(-half_beam * 0.5, 0.0, half_length * 0.45),
		Vector3(half_beam * 0.5, 0.0, half_length * 0.45),
	])
	return PackedVector3Array([keel_bow, keel_stern, keel_port, keel_starboard, bow, stern, port, starboard])


## A paper hat set down on its brim: a tent, pointed at both ends, riding on the air caught under it.
func _build_hat() -> PackedVector3Array:
	var bottom: float = -_side * 0.5
	var brim: float = bottom + _side * 0.22
	var foot: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, -_length * 0.5), Vector2(_beam * 0.5, 0.0), Vector2(0.0, _length * 0.5), Vector2(-_beam * 0.5, 0.0),
	])
	var waist: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in foot:
		waist.append(point * 0.86)
	var peak: Vector3 = Vector3(0.0, _side * 0.5, 0.0)
	# The brim turned up all round, and the two sloping sides above it.
	_walls(_ring(foot, bottom), _ring(foot, brim))
	var shoulders: PackedVector3Array = _ring(waist, brim)
	for index: int in shoulders.size():
		var next: Vector3 = shoulders[(index + 1) % shoulders.size()]
		_face(shoulders[index], next, peak, (shoulders[index] + next) * 0.5 + Vector3.UP * 0.01)
	_float_in(foot, 0.0, 0.6)
	var corners: PackedVector3Array = _ring(foot, bottom)
	corners.append(peak)
	return corners


## A cup: narrow at the bottom, wide and a little flattened at the rim.
func _build_cup() -> PackedVector3Array:
	var bottom: float = -_side * 0.5
	var rim: float = _side * 0.5
	var foot: PackedVector2Array = PackedVector2Array()
	var mouth: PackedVector2Array = PackedVector2Array()
	for step: int in 8:
		var angle: float = TAU * float(step) / 8.0
		foot.append(Vector2(cos(angle) * _beam * 0.2, sin(angle) * _length * 0.21))
		mouth.append(Vector2(cos(angle) * _beam * 0.5, sin(angle) * _length * 0.5))
	_walls(_ring(foot, bottom), _ring(mouth, rim))
	_floor(_ring(foot, bottom), Vector3.DOWN)
	_float_in(mouth, PaperSheet.area(foot), 0.55)
	var corners: PackedVector3Array = _ring(foot, bottom)
	corners.append_array(_ring(mouth, rim))
	return corners


## A sampan: a long low boat with a deck over each end.
func _build_sampan() -> PackedVector3Array:
	var bottom: float = -_side * 0.5
	var rim: float = _side * 0.5
	var half: float = _length * 0.5
	var wide: float = _beam * 0.5
	var foot: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, -half * 0.72), Vector2(wide * 0.7, -half * 0.5), Vector2(wide * 0.7, half * 0.5), Vector2(0.0, half * 0.72),
		Vector2(-wide * 0.7, half * 0.5), Vector2(-wide * 0.7, -half * 0.5),
	])
	var top: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, -half), Vector2(wide, -half * 0.56), Vector2(wide, half * 0.56), Vector2(0.0, half),
		Vector2(-wide, half * 0.56), Vector2(-wide, -half * 0.56),
	])
	_walls(_ring(foot, bottom), _ring(top, rim))
	_floor(_ring(foot, bottom), Vector3.DOWN)
	# The decks: the ends are covered over.
	for end: float in [-1.0, 1.0]:
		_face(Vector3(0.0, rim, half * end), Vector3(wide, rim, half * 0.56 * end), Vector3(-wide, rim, half * 0.56 * end), Vector3.UP)
	# Flat bottomed and nearly as wide below as above: it stands on the water right out to its sides.
	_float_in(top, PaperSheet.area(foot), 0.9)
	var corners: PackedVector3Array = _ring(foot, bottom)
	corners.append_array(_ring(top, rim))
	return corners


## A square box with straight sides.
func _build_box() -> PackedVector3Array:
	var bottom: float = -_side * 0.5
	var rim: float = _side * 0.5
	var square: PackedVector2Array = PackedVector2Array([
		Vector2(-_beam * 0.5, -_length * 0.5), Vector2(_beam * 0.5, -_length * 0.5), Vector2(_beam * 0.5, _length * 0.5), Vector2(-_beam * 0.5, _length * 0.5),
	])
	_walls(_ring(square, bottom), _ring(square, rim))
	_floor(_ring(square, bottom), Vector3.DOWN)
	_float_in(square, PaperSheet.area(square), 0.85)
	var corners: PackedVector3Array = _ring(square, bottom)
	corners.append_array(_ring(square, rim))
	return corners


## Takes the hull from the Blender model, stretched to the sizes of this
## boat. The model sits with its keel at the origin, the hull here is
## centred on the middle of its sides. Returns false if there is no model.
func _use_model() -> bool:
	if model == null:
		return false
	var source: Node = model.instantiate()
	var found: Array[Node] = source.find_children("*", "MeshInstance3D", true, false)
	var stretch: Vector3 = Vector3(_beam, _side, _length) / MODEL_SIZE
	for node: Node in found:
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for surface: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(surface)
			var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if order.is_empty():
				for corner: Vector3 in corners:
					_dry_hull.append(corner * stretch + Vector3.DOWN * _side * 0.5)
			else:
				for index: int in order:
					_dry_hull.append(corners[index] * stretch + Vector3.DOWN * _side * 0.5)
		break
	source.free()
	return not _dry_hull.is_empty()
