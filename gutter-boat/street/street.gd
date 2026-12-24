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
@export var sidewalk_color: Color = Color(0.55, 0.54, 0.51)
@export var curb_color: Color = Color(0.63, 0.62, 0.59)
@export var gutter_color: Color = Color(0.45, 0.45, 0.46)
@export var road_color: Color = Color(0.23, 0.24, 0.27)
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
		_tangents[i] = tangent
		_road_dirs[i] = tangent.cross(Vector3.UP).normalized()


func _build_mesh() -> void:
	var curb_top: float = tuning.curb_height
	var pan_edge: float = profile_height(tuning.pan_width)
	var road_edge: float = profile_height(tuning.road_width)
	# The street's cross-section, from the back of the sidewalk to the far
	# edge of the road, as (offset from curb, height) pairs.
	var section: Array[Vector2] = [
		Vector2(-tuning.sidewalk_width, curb_top),
		Vector2(-0.16, curb_top),
		Vector2(0.0, curb_top),
		Vector2(0.0, tuning.curb_fillet_height),
		Vector2(tuning.channel_offset, 0.0),
		Vector2(tuning.pan_width, pan_edge),
		Vector2(tuning.road_width, road_edge),
	]
	var strip_colors: Array[Color] = [
		sidewalk_color, curb_color, curb_color, gutter_color, gutter_color, road_color,
	]

	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces: PackedVector3Array = PackedVector3Array()
	var to_local_space: Transform3D = global_transform.affine_inverse()
	var slabs: int = maxi(int(ceilf(length / tuning.street_segment_length)), 1)
	for slab: int in slabs:
		var start: float = length * float(slab) / float(slabs)
		var end: float = length * float(slab + 1) / float(slabs)
		var shade: float = 1.0 + (slab_contrast if slab % 2 == 0 else -slab_contrast)
		for strip: int in strip_colors.size():
			var near: Vector2 = section[strip]
			var far: Vector2 = section[strip + 1]
			var a: Vector3 = to_local_space * to_world(start, near.x, near.y)
			var b: Vector3 = to_local_space * to_world(start, far.x, far.y)
			var c: Vector3 = to_local_space * to_world(end, far.x, far.y)
			var d: Vector3 = to_local_space * to_world(end, near.x, near.y)
			var color: Color = strip_colors[strip] * shade
			color.a = 1.0
			# Two flat triangles per strip, each with its own normal.
			for triangle: Array in [[a, d, c], [a, c, b]]:
				var p0: Vector3 = triangle[0]
				var p1: Vector3 = triangle[1]
				var p2: Vector3 = triangle[2]
				var normal: Vector3 = (p2 - p0).cross(p1 - p0).normalized()
				for point: Vector3 in [p0, p1, p2]:
					surface.set_color(color)
					surface.set_normal(normal)
					surface.add_vertex(point)
					faces.append(point)

	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	surface.set_material(material)
	_mesh_instance.mesh = surface.commit()

	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	_collision.shape = shape
