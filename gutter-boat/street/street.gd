class_name Street
extends Node3D
## One block of street: sidewalk, curb, gutter and road, built in code along
## the GutterPath curve. Placeholder art, flat shaded.
##
## The curve runs along the foot of the curb, at the height of the gutter's
## deepest line, and drops as it goes downstream. Everything else finds its
## place with two "course" numbers: distance along the gutter, and lateral
## offset from the curb face out toward the road.

## The photographs the street's surface is made from, by the name each has in its shader.
const STREET_PHOTOGRAPHS: Dictionary[String, String] = {
	"tar_map": "asphalt_floor/diff", "tar_normal": "asphalt_floor/nor", "tar_arm": "asphalt_floor/arm",
	"stone_map": "granular_concrete/diff", "stone_normal": "granular_concrete/nor", "stone_arm": "granular_concrete/arm",
	"lawn_map": "leafy_grass/diff",
}
## Spacing of the lookup table that turns a distance into a position.
const FRAME_STEP: float = 0.1
## Size of the small facets the pothole is cut from.
const PIT_GRAIN: float = 0.07

## The lawns climb gently away from the street: this much for each metre back.
const LAWN_SLOPE: float = 0.06

@export var tuning: Tuning
@export var sidewalk_color: Color = Color(0.8, 0.78, 0.73)
@export var curb_color: Color = Color(0.83, 0.81, 0.76)
@export var gutter_color: Color = Color(0.64, 0.62, 0.6)
@export var road_color: Color = Color(0.23, 0.22, 0.28)
@export var lawn_color: Color = Color(0.37, 0.68, 0.24)
@export var driveway_color: Color = Color(0.6, 0.58, 0.63)
@export var pothole_color: Color = Color(0.1, 0.09, 0.13)
@export var drain_color: Color = Color(0.04, 0.03, 0.06)
## How shiny the wet street is. Lower is shinier.
@export_range(0.05, 1.0, 0.01) var wet_roughness: float = 0.36
## How lumpy the lawns are.
@export_range(0.0, 1.0, 0.01, "suffix:m") var lawn_bumpiness: float = 0.22
## How much alternate slabs differ in shade, so movement reads without textures.
@export_range(0.0, 0.3, 0.01) var slab_contrast: float = 0.035

## Length of the gutter in metres.
var length: float = 0.0

var _positions: PackedVector3Array = PackedVector3Array()
var _tangents: PackedVector3Array = PackedVector3Array()
var _road_dirs: PackedVector3Array = PackedVector3Array()
var _slopes: PackedFloat32Array = PackedFloat32Array()
## How steeply the whole block falls, end to end.
var mean_slope: float = 0.02

@onready var _path: Path3D = $GutterPath
@onready var _mesh_instance: MeshInstance3D = $Mesh
@onready var _collision: CollisionShape3D = $Body/Collision


func _ready() -> void:
	_bake_frames()
	_measure_slope()
	_build_mesh()


## World position on the foot of the curb at this distance.
func position_at(distance: float) -> Vector3:
	return _lookup(_positions, distance)


## Downstream direction at this distance, following the slope.
func tangent_at(distance: float) -> Vector3:
	return _lookup(_tangents, distance).normalized()


## How steeply the gutter falls at this distance: metres down for each metre along.
func slope_at(distance: float) -> float:
	var scaled: float = clampf(distance, 0.0, length) / FRAME_STEP
	var index: int = mini(int(scaled), _slopes.size() - 2)
	return lerpf(_slopes[index], _slopes[index + 1], scaled - float(index))


## Level direction pointing from the curb out across the road.
func road_dir_at(distance: float) -> Vector3:
	return _lookup(_road_dirs, distance).normalized()


## Turns a world position into (distance along the gutter, offset from the curb).
func to_course(world_position: Vector3) -> Vector2:
	var distance: float = _path.curve.get_closest_offset(_path.to_local(world_position))
	var offset: float = (world_position - position_at(distance)).dot(road_dir_at(distance))
	return Vector2(distance, offset)


## Turns course numbers back into a world position.
## [param height] is measured up from the gutter's deepest line.
func to_world(distance: float, offset: float, height: float = 0.0) -> Vector3:
	return position_at(distance) + road_dir_at(distance) * offset + Vector3.UP * height


## Height of the ground above the gutter's deepest line, at this offset from the curb.
func profile_height(offset: float) -> float:
	if offset < 0.0:
		# The sidewalk tips gently toward the street, so it sheds water.
		return tuning.curb_height - offset * tuning.sidewalk_slope
	if offset < tuning.channel_offset:
		return tuning.curb_fillet_height * (1.0 - offset / tuning.channel_offset)
	if offset < tuning.pan_width:
		return (offset - tuning.channel_offset) * tuning.pan_slope
	return (
		(tuning.pan_width - tuning.channel_offset) * tuning.pan_slope
		+ (offset - tuning.pan_width) * tuning.road_slope
	)


## Distance along the gutter where the storm drain opening begins.
func drain_start() -> float:
	return length - tuning.drain_end_margin - tuning.drain_length


## Distance along the gutter where the storm drain opening ends.
func drain_end() -> float:
	return length - tuning.drain_end_margin


## How far the gutter bed is raised above the smooth curve at this distance.
## This is the driveway dip, a gentle hump that ends in a short, sharp drop,
## and the rise that closes off the gutter past the storm drain.
func bed_offset(distance: float) -> float:
	var end_rise: float = tuning.drain_end_rise * smoothstep(drain_end(), drain_end() + 0.3, distance)
	# A street that goes down in steps has more drops like the driveway's.
	for step: float in tuning.step_distances:
		var to_step: float = step - distance
		if to_step >= 0.0:
			end_rise += tuning.step_drop * (1.0 - smoothstep(0.0, tuning.step_approach_length, to_step))
		else:
			end_rise += tuning.step_drop * maxf(1.0 + to_step / tuning.dip_ramp_length, 0.0)
	var before: float = tuning.dip_distance - distance
	if before >= 0.0:
		return end_rise + tuning.dip_drop * (1.0 - smoothstep(0.0, tuning.dip_approach_length, before))
	return end_rise + tuning.dip_drop * maxf(1.0 + before / tuning.dip_ramp_length, 0.0)


## How far the pothole sinks the ground below the street's smooth shape at
## this spot. Zero everywhere outside it.
func pit_depth(distance: float, offset: float) -> float:
	var along: float = (distance - tuning.pothole_distance) / (tuning.pothole_length * 0.5)
	if absf(along) >= 1.35:
		return 0.0
	var across: float = (offset - tuning.pothole_offset) / (tuning.pothole_width * 0.5)
	if absf(across) >= 1.35:
		return 0.0
	# A ragged outline, not a neat oval.
	var angle: float = atan2(across, along)
	var edge: float = 1.0 + 0.2 * sin(angle * 3.0 + 1.3) + 0.1 * sin(angle * 7.0)
	var from_middle: float = sqrt(along * along + across * across) / edge
	return tuning.pothole_depth * (1.0 - smoothstep(0.45, 1.0, from_middle))


## World height of the ground at this spot.
func ground_height(distance: float, offset: float) -> float:
	return position_at(distance).y + profile_height(offset) - pit_depth(distance, offset)


func _lookup(table: PackedVector3Array, distance: float) -> Vector3:
	var scaled: float = clampf(distance, 0.0, length) / FRAME_STEP
	var index: int = mini(int(scaled), table.size() - 2)
	return table[index].lerp(table[index + 1], scaled - float(index))


func _bake_frames() -> void:
	var curve: Curve3D = _path.curve
	length = curve.get_baked_length()
	var count: int = int(ceilf(length / FRAME_STEP)) + 2
	_positions.resize(count)
	_tangents.resize(count)
	_road_dirs.resize(count)
	_slopes.resize(count)
	var to_world_space: Transform3D = _path.global_transform
	for i: int in count:
		var distance: float = minf(float(i) * FRAME_STEP, length)
		var before: Vector3 = curve.sample_baked(maxf(distance - 0.05, 0.0), true)
		var after: Vector3 = curve.sample_baked(minf(distance + 0.05, length), true)
		var tangent: Vector3 = (to_world_space.basis * (after - before)).normalized()
		_positions[i] = to_world_space * curve.sample_baked(distance, true)
		_positions[i].y += bed_offset(distance)
		_tangents[i] = tangent
		_slopes[i] = maxf(-tangent.y, tuning.slope_floor)
		# Looking downstream, the curb is on the right and the road on the left.
		_road_dirs[i] = Vector3.UP.cross(tangent).normalized()


func _measure_slope() -> void:
	var fall: float = _positions[0].y - bed_offset(0.0) - _positions[_positions.size() - 1].y + bed_offset(length)
	mean_slope = maxf(fall / length, tuning.slope_floor)


func _build_mesh() -> void:
	var curb_top: float = tuning.curb_height
	var far_walk: float = profile_height(tuning.road_width) + tuning.curb_height

	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces: PackedVector3Array = PackedVector3Array()
	var to_local_space: Transform3D = global_transform.affine_inverse()
	var joints: PackedFloat32Array = _slab_joints()
	var driveway_from: float = tuning.dip_distance - tuning.driveway_width
	var pit_reach: float = tuning.pothole_length * 0.7
	for slab: int in joints.size() - 1:
		var start: float = joints[slab]
		var end: float = joints[slab + 1]
		var middle: float = (start + end) * 0.5
		var even: bool = int(floorf(middle / tuning.street_segment_length)) % 2 == 0
		var shade: float = 1.0 + (slab_contrast if even else -slab_contrast)
		var on_driveway: bool = middle > driveway_from and middle < tuning.dip_distance
		var at_drain: bool = middle > drain_start() and middle < drain_end()
		# The street's cross-section here, from the back of the near sidewalk
		# to the back of the far one, as (offset from curb, height) pairs.
		# Around the pothole it is cut much finer so the hole has a shape.
		var section: Array[Vector2] = _rounded(
			_section(absf(middle - tuning.pothole_distance) < pit_reach)
		)
		var slopes: Array[Vector2] = _section_normals(section)
		var across_start: Vector3 = to_local_space.basis * road_dir_at(start)
		var across_end: Vector3 = to_local_space.basis * road_dir_at(end)
		var up: Vector3 = to_local_space.basis * Vector3.UP
		for strip: int in section.size() - 1:
			var near: Vector2 = section[strip]
			var far: Vector2 = section[strip + 1]
			var sunk: Array[float] = [
				pit_depth(start, near.x), pit_depth(start, far.x),
				pit_depth(end, far.x), pit_depth(end, near.x),
			]
			var a: Vector3 = to_local_space * to_world(start, near.x, near.y - sunk[0])
			var b: Vector3 = to_local_space * to_world(start, far.x, far.y - sunk[1])
			var c: Vector3 = to_local_space * to_world(end, far.x, far.y - sunk[2])
			var d: Vector3 = to_local_space * to_world(end, near.x, near.y - sunk[3])
			var across: float = (near.x + far.x) * 0.5
			var color: Color = road_color
			# The mouth of the storm drain is a real opening: the drain builds what is behind it.
			var open_mouth: bool = false
			if across < -0.16:
				color = driveway_color if on_driveway else sidewalk_color
			elif across <= 0.0:
				color = driveway_color if on_driveway and near.x < -0.0005 else curb_color
				var in_mouth: bool = (
					is_zero_approx(near.x) and is_zero_approx(far.x)
					and maxf(near.y, far.y) <= tuning.drain_height + 0.001
				)
				if at_drain and in_mouth:
					color = drain_color / shade
					open_mouth = true
			elif across < tuning.pan_width:
				color = gutter_color
			elif across > tuning.road_width + 0.01:
				color = sidewalk_color
			elif is_equal_approx(near.x, far.x):
				color = curb_color
			color *= shade
			var hole: float = (sunk[0] + sunk[1] + sunk[2] + sunk[3]) * 0.25 / tuning.pothole_depth
			if hole > 0.0:
				# Broken asphalt: darker the deeper it goes, in uneven chips.
				var chip: float = 0.8 + 0.4 * absf(sin(across * 91.0 + middle * 57.0))
				color = color.lerp(pothole_color * chip, clampf(hole * 1.6, 0.0, 1.0))
			if open_mouth:
				pass
			elif hole > 0.0:
				# Broken ground stays sharp.
				_add_triangle(surface, a, c, d, color)
				_add_triangle(surface, a, b, c, color)
			else:
				var na: Vector3 = across_start * slopes[strip].x + up * slopes[strip].y
				var nb: Vector3 = across_start * slopes[strip + 1].x + up * slopes[strip + 1].y
				var nc: Vector3 = across_end * slopes[strip + 1].x + up * slopes[strip + 1].y
				var nd: Vector3 = across_end * slopes[strip].x + up * slopes[strip].y
				_add_smooth_triangle(surface, [a, c, d], [na, nc, nd], color)
				_add_smooth_triangle(surface, [a, b, c], [na, nb, nc], color)
			faces.append_array(PackedVector3Array([a, c, d, a, b, c]))

	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	_collision.shape = shape

	_add_lawn(surface, to_local_space, -tuning.sidewalk_width, profile_height(-tuning.sidewalk_width), -1.0)
	_add_lawn(surface, to_local_space, tuning.road_width + tuning.sidewalk_width, far_walk, 1.0)

	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = preload("res://street/street_surface.gdshader")
	for map: String in ["tar_map", "tar_normal", "tar_arm", "stone_map", "stone_normal", "stone_arm", "lawn_map"]:
		material.set_shader_parameter(map, Textures.map(STREET_PHOTOGRAPHS[map]))
	surface.set_material(material)
	_mesh_instance.mesh = surface.commit()


## The street's cross-section as (offset from curb, height) pairs. The fine
## version adds a row of points across the pothole.
func _section(fine: bool) -> Array[Vector2]:
	var curb_top: float = tuning.curb_height
	var road_edge: float = profile_height(tuning.road_width)
	var far_walk: float = road_edge + tuning.curb_height
	var section: Array[Vector2] = [
		Vector2(-tuning.sidewalk_width, profile_height(-tuning.sidewalk_width)),
		Vector2(-0.16, profile_height(-0.16)),
		Vector2(0.0, curb_top),
		Vector2(0.0, maxf(tuning.drain_height, tuning.curb_fillet_height)),
		Vector2(0.0, tuning.curb_fillet_height),
	]
	var inner: Array[float] = [tuning.channel_offset, tuning.pan_width]
	if fine:
		var from: float = maxf(tuning.pothole_offset - tuning.pothole_width * 0.7, 0.02)
		var to: float = tuning.pothole_offset + tuning.pothole_width * 0.7
		var steps: int = maxi(int(ceilf((to - from) / PIT_GRAIN)), 1)
		for step: int in steps + 1:
			inner.append(lerpf(from, to, float(step) / float(steps)))
		inner.sort()
	var last: float = 0.0
	for offset: float in inner:
		if offset - last > 0.012 and offset < tuning.road_width:
			section.append(Vector2(offset, profile_height(offset)))
			last = offset
	section.append(Vector2(tuning.road_width, road_edge))
	section.append(Vector2(tuning.road_width, far_walk))
	section.append(Vector2(tuning.road_width + tuning.sidewalk_width, far_walk))
	return section


## Rounds off the sharp corners of a cross-section, the way a poured curb is finished.
func _rounded(section: Array[Vector2]) -> Array[Vector2]:
	var radius: float = tuning.curb_rounding
	if radius <= 0.0:
		return section
	var result: Array[Vector2] = [section[0]]
	for index: int in range(1, section.size() - 1):
		var corner: Vector2 = section[index]
		var into: Vector2 = corner - section[index - 1]
		var onward: Vector2 = section[index + 1] - corner
		var room: float = minf(into.length(), onward.length())
		if absf(into.angle_to(onward)) < 0.5 or room < radius * 2.2:
			result.append(corner)
			continue
		var from: Vector2 = corner - into.normalized() * radius
		var to: Vector2 = corner + onward.normalized() * radius
		for step: int in 5:
			var t: float = float(step) / 4.0
			result.append(from.lerp(corner, t).lerp(corner.lerp(to, t), t))
	result.append(section[section.size() - 1])
	return result


## Which way each point of a cross-section faces, as (out from the curb, up).
## Long flat stretches outweigh short ones, so only the rounded corners shade round.
func _section_normals(section: Array[Vector2]) -> Array[Vector2]:
	var normals: Array[Vector2] = []
	for index: int in section.size():
		var sum: Vector2 = Vector2.ZERO
		if index > 0:
			var before: Vector2 = section[index] - section[index - 1]
			sum += Vector2(-before.y, before.x)
		if index < section.size() - 1:
			var after: Vector2 = section[index + 1] - section[index]
			sum += Vector2(-after.y, after.x)
		normals.append(sum.normalized())
	return normals


## Distances where one slab of street ends and the next begins. Evenly spaced,
## plus joints at the top and foot of the driveway drop and around the storm
## drain, so those are built exactly where the flow field thinks they are.
func _slab_joints() -> PackedFloat32Array:
	var slabs: int = maxi(int(ceilf(length / tuning.street_segment_length)), 1)
	var joints: Array[float] = []
	for slab: int in slabs + 1:
		joints.append(length * float(slab) / float(slabs))
	var extras: Array[float] = [
		tuning.dip_distance, tuning.dip_distance + tuning.dip_ramp_length,
		drain_start(), drain_end(), drain_end() + 0.3,
	]
	for step: float in tuning.step_distances:
		extras.append(step)
		extras.append(step + tuning.dip_ramp_length)
	for extra: float in extras:
		if extra > 0.0 and extra < length:
			joints.append(extra)
	# Fine slices through the pothole.
	var pit_from: float = tuning.pothole_distance - tuning.pothole_length * 0.7
	var pit_slices: int = int(ceilf(tuning.pothole_length * 1.4 / PIT_GRAIN))
	for slice: int in pit_slices + 1:
		var at: float = pit_from + float(slice) * PIT_GRAIN
		if at > 0.0 and at < length:
			joints.append(at)
	joints.sort()
	var result: PackedFloat32Array = PackedFloat32Array()
	for joint: float in joints:
		# Skip joints that would make a sliver of a slab.
		if result.is_empty() or joint - result[result.size() - 1] > 0.04:
			result.append(joint)
	result[result.size() - 1] = length
	return result


## Adds one flat-shaded triangle. Corners are given clockwise seen from above,
## which is the way Godot's front faces wind.
func _add_triangle(surface: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, color: Color) -> void:
	var normal: Vector3 = (p2 - p0).cross(p1 - p0).normalized()
	color.a = 1.0
	for point: Vector3 in [p0, p1, p2]:
		surface.set_color(color)
		surface.set_normal(normal)
		surface.add_vertex(point)


## Adds one smooth-shaded triangle, each corner with its own normal.
func _add_smooth_triangle(
	surface: SurfaceTool, points: Array[Vector3], normals: Array[Vector3], color: Color
) -> void:
	color.a = 1.0
	for corner: int in 3:
		surface.set_color(color)
		surface.set_normal(normals[corner].normalized())
		surface.add_vertex(points[corner])


## A lumpy lawn running along the back of a sidewalk. Scenery only.
## How much higher the lawn is, give or take its bumps, this far back from
## the sidewalk.
func lawn_rise(out: float) -> float:
	return out * LAWN_SLOPE


## [param side] is -1 behind the near sidewalk and 1 behind the far one.
func _add_lawn(
	surface: SurfaceTool, to_local_space: Transform3D, edge: float, edge_height: float, side: float
) -> void:
	if tuning.lawn_width <= 0.0:
		return
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 7 if side < 0.0 else 11
	var rows: int = maxi(int(length / 2.0), 1)
	var columns: int = 4
	var grid: Array[PackedVector3Array] = []
	for row: int in rows + 1:
		var line: PackedVector3Array = PackedVector3Array()
		for column: int in columns + 1:
			var along: float = length * float(row) / float(rows)
			var out: float = tuning.lawn_width * pow(float(column) / float(columns), 1.5)
			var height: float = edge_height
			if column > 0:
				along += random.randf_range(-0.6, 0.6)
				out += random.randf_range(-0.2, 0.2) * tuning.lawn_width / float(columns)
				height += lawn_rise(out) + random.randf_range(-1.0, 1.0) * lawn_bumpiness
			line.append(to_local_space * to_world(clampf(along, 0.0, length), edge + side * out, height))
		grid.append(line)
	# Each grid point faces the way its neighbours say the ground slopes.
	var facing: Array[PackedVector3Array] = []
	for row: int in rows + 1:
		var line: PackedVector3Array = PackedVector3Array()
		for column: int in columns + 1:
			var along: Vector3 = grid[mini(row + 1, rows)][column] - grid[maxi(row - 1, 0)][column]
			var out: Vector3 = grid[row][mini(column + 1, columns)] - grid[row][maxi(column - 1, 0)]
			var normal: Vector3 = along.cross(out).normalized()
			line.append(normal if normal.y > 0.0 else -normal)
		facing.append(line)
	for row: int in rows:
		for column: int in columns:
			var a: Vector3 = grid[row][column]
			var b: Vector3 = grid[row][column + 1]
			var c: Vector3 = grid[row + 1][column + 1]
			var d: Vector3 = grid[row + 1][column]
			var na: Vector3 = facing[row][column]
			var nb: Vector3 = facing[row][column + 1]
			var nc: Vector3 = facing[row + 1][column + 1]
			var nd: Vector3 = facing[row + 1][column]
			if side < 0.0:
				_add_smooth_triangle(surface, [a, d, c], [na, nd, nc], lawn_color)
				_add_smooth_triangle(surface, [a, c, b], [na, nc, nb], lawn_color)
			else:
				_add_smooth_triangle(surface, [a, c, d], [na, nc, nd], lawn_color)
				_add_smooth_triangle(surface, [a, b, c], [na, nb, nc], lawn_color)
