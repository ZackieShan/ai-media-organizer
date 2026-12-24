class_name Street
extends Node3D
## One block of street: sidewalk, curb, gutter and road, built in code along
## the GutterPath curve. Placeholder art, flat shaded.
##
## The curve runs along the foot of the curb, at the height of the gutter's
## deepest line, and drops as it goes downstream. Everything else finds its
## place with two "course" numbers: distance along the gutter, and lateral
## offset from the curb face out toward the road.

## Spacing of the lookup table that turns a distance into a position.
const FRAME_STEP: float = 0.1

@export var tuning: Tuning
@export var sidewalk_color: Color = Color(0.66, 0.6, 0.5)
@export var curb_color: Color = Color(0.74, 0.68, 0.57)
@export var gutter_color: Color = Color(0.46, 0.42, 0.42)
@export var road_color: Color = Color(0.27, 0.24, 0.32)
@export var lawn_color: Color = Color(0.5, 0.6, 0.22)
@export var driveway_color: Color = Color(0.58, 0.56, 0.6)
@export var drain_color: Color = Color(0.04, 0.03, 0.06)
## Width of the bumpy lawn built behind each sidewalk.
@export_range(0.0, 20.0, 0.5, "suffix:m") var lawn_width: float = 7.0
## How lumpy the lawns are.
@export_range(0.0, 1.0, 0.01, "suffix:m") var lawn_bumpiness: float = 0.22
## How much alternate slabs differ in shade, so movement reads without textures.
@export_range(0.0, 0.3, 0.01) var slab_contrast: float = 0.07

## Length of the gutter in metres.
var length: float = 0.0

var _positions: PackedVector3Array = PackedVector3Array()
var _tangents: PackedVector3Array = PackedVector3Array()
var _road_dirs: PackedVector3Array = PackedVector3Array()

@onready var _path: Path3D = $GutterPath
@onready var _mesh_instance: MeshInstance3D = $Mesh
@onready var _collision: CollisionShape3D = $Body/Collision


func _ready() -> void:
	_bake_frames()
	_build_mesh()


## World position on the foot of the curb at this distance.
func position_at(distance: float) -> Vector3:
	return _lookup(_positions, distance)


## Downstream direction at this distance, following the slope.
func tangent_at(distance: float) -> Vector3:
	return _lookup(_tangents, distance).normalized()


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
		return tuning.curb_height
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
	var before: float = tuning.dip_distance - distance
	if before >= 0.0:
		return end_rise + tuning.dip_drop * (1.0 - smoothstep(0.0, tuning.dip_approach_length, before))
	return end_rise + tuning.dip_drop * maxf(1.0 + before / tuning.dip_ramp_length, 0.0)


## World height of the ground at this spot.
func ground_height(distance: float, offset: float) -> float:
	return position_at(distance).y + profile_height(offset)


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
	var to_world_space: Transform3D = _path.global_transform
	for i: int in count:
		var distance: float = minf(float(i) * FRAME_STEP, length)
		var before: Vector3 = curve.sample_baked(maxf(distance - 0.05, 0.0), true)
		var after: Vector3 = curve.sample_baked(minf(distance + 0.05, length), true)
		var tangent: Vector3 = (to_world_space.basis * (after - before)).normalized()
		_positions[i] = to_world_space * curve.sample_baked(distance, true)
		_positions[i].y += bed_offset(distance)
		_tangents[i] = tangent
		# Looking downstream, the curb is on the right and the road on the left.
		_road_dirs[i] = Vector3.UP.cross(tangent).normalized()


func _build_mesh() -> void:
	var curb_top: float = tuning.curb_height
	var pan_edge: float = profile_height(tuning.pan_width)
	var road_edge: float = profile_height(tuning.road_width)
	var far_walk: float = road_edge + tuning.curb_height
	# The street's cross-section, from the back of the near sidewalk to the
	# back of the far one, as (offset from curb, height) pairs.
	var section: Array[Vector2] = [
		Vector2(-tuning.sidewalk_width, curb_top),
		Vector2(-0.16, curb_top),
		Vector2(0.0, curb_top),
		Vector2(0.0, maxf(tuning.drain_height, tuning.curb_fillet_height)),
		Vector2(0.0, tuning.curb_fillet_height),
		Vector2(tuning.channel_offset, 0.0),
		Vector2(tuning.pan_width, pan_edge),
		Vector2(tuning.road_width, road_edge),
		Vector2(tuning.road_width, far_walk),
		Vector2(tuning.road_width + tuning.sidewalk_width, far_walk),
	]
	var strip_colors: Array[Color] = [
		sidewalk_color, curb_color, curb_color, curb_color, gutter_color, gutter_color,
		road_color, curb_color, sidewalk_color,
	]
	# The strip of curb face that turns into the dark mouth of the storm drain.
	var drain_strip: int = 3

	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces: PackedVector3Array = PackedVector3Array()
	var to_local_space: Transform3D = global_transform.affine_inverse()
	var joints: PackedFloat32Array = _slab_joints()
	var driveway_from: float = tuning.dip_distance - tuning.driveway_width
	for slab: int in joints.size() - 1:
		var start: float = joints[slab]
		var end: float = joints[slab + 1]
		var shade: float = 1.0 + (slab_contrast if slab % 2 == 0 else -slab_contrast)
		var middle: float = (start + end) * 0.5
		var on_driveway: bool = middle > driveway_from and middle < tuning.dip_distance
		var at_drain: bool = middle > drain_start() and middle < drain_end()
		for strip: int in strip_colors.size():
			var near: Vector2 = section[strip]
			var far: Vector2 = section[strip + 1]
			var a: Vector3 = to_local_space * to_world(start, near.x, near.y)
			var b: Vector3 = to_local_space * to_world(start, far.x, far.y)
			var c: Vector3 = to_local_space * to_world(end, far.x, far.y)
			var d: Vector3 = to_local_space * to_world(end, near.x, near.y)
			var color: Color = strip_colors[strip] * shade
			if on_driveway and strip < 2:
				color = driveway_color * shade
			if at_drain and strip == drain_strip:
				color = drain_color
			_add_triangle(surface, a, c, d, color)
			_add_triangle(surface, a, b, c, color)
			faces.append_array(PackedVector3Array([a, c, d, a, b, c]))

	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	_collision.shape = shape

	_add_lawn(surface, to_local_space, -tuning.sidewalk_width, curb_top, -1.0)
	_add_lawn(surface, to_local_space, tuning.road_width + tuning.sidewalk_width, far_walk, 1.0)

	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	# Matte: no sky sheen, so the flat colours stay true.
	material.metallic_specular = 0.0
	surface.set_material(material)
	_mesh_instance.mesh = surface.commit()


## Distances where one slab of street ends and the next begins. Evenly spaced,
## plus joints at the top and foot of the driveway drop and around the storm
## drain, so those are built exactly where the flow field thinks they are.
func _slab_joints() -> PackedFloat32Array:
	var slabs: int = maxi(int(ceilf(length / tuning.street_segment_length)), 1)
	var joints: Array[float] = []
	for slab: int in slabs + 1:
		joints.append(length * float(slab) / float(slabs))
	for extra: float in [
		tuning.dip_distance, tuning.dip_distance + tuning.dip_ramp_length,
		drain_start(), drain_end(), drain_end() + 0.3,
	]:
		if extra > 0.0 and extra < length:
			joints.append(extra)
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


## A lumpy, faceted lawn running along the back of a sidewalk. Scenery only.
## [param side] is -1 behind the near sidewalk and 1 behind the far one.
func _add_lawn(
	surface: SurfaceTool, to_local_space: Transform3D, edge: float, edge_height: float, side: float
) -> void:
	if lawn_width <= 0.0:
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
			var out: float = lawn_width * pow(float(column) / float(columns), 1.5)
			var height: float = edge_height
			if column > 0:
				along += random.randf_range(-0.6, 0.6)
				out += random.randf_range(-0.2, 0.2) * lawn_width / float(columns)
				height += out * 0.06 + random.randf_range(-1.0, 1.0) * lawn_bumpiness
			line.append(to_local_space * to_world(clampf(along, 0.0, length), edge + side * out, height))
		grid.append(line)
	for row: int in rows:
		for column: int in columns:
			var a: Vector3 = grid[row][column]
			var b: Vector3 = grid[row][column + 1]
			var c: Vector3 = grid[row + 1][column + 1]
			var d: Vector3 = grid[row + 1][column]
			var first: Color = lawn_color * random.randf_range(0.88, 1.1)
			var second: Color = lawn_color * random.randf_range(0.88, 1.1)
			if side < 0.0:
				_add_triangle(surface, a, d, c, first)
				_add_triangle(surface, a, c, b, second)
			else:
				_add_triangle(surface, a, c, d, first)
				_add_triangle(surface, a, b, c, second)
