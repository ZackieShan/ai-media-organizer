class_name PavingStones
extends RefCounted
## A road of big, uneven stones, the way the Romans laid one: each stone its
## own shape and its own height, domed with wear, with open joints between
## them and two ruts worn along it by cartwheels.
##
## The water, the things that hit the ground and the picture all come from
## the same table of stones, so a stone that looks proud is one the water
## has to go round.

## How far a stone's middle can be from the middle of its square of the
## table, as a share of the square.
const WANDER: float = 0.3
## Size of the facets the road is drawn and hit with: along, and across.
const FACET: Vector2 = Vector2(0.05, 0.04)

var _tuning: Tuning
var _long: int = 0
var _wide: int = 0
var _length: float = 0.0
## Where the drain is: the stones lie flat in front of its mouth.
var _drain_from: float = 0.0
## Four floats a stone: its middle along and across (in squares), its height in metres, its shade.
var _stones: PackedFloat32Array = PackedFloat32Array()


func _init(tuning: Tuning, length: float, drain_from: float) -> void:
	_tuning = tuning
	_length = length
	_drain_from = drain_from
	# A ring of spare squares all round, so that every spot has neighbours.
	_long = int(ceilf(length / tuning.stone_size)) + 4
	_wide = int(ceilf(tuning.road_width / tuning.stone_size)) + 4
	_stones.resize(_long * _wide * 4)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 79
	for row: int in _wide:
		for column: int in _long:
			var at: int = (row * _long + column) * 4
			# Laid in courses, every other one half a stone along.
			var shift: float = 0.25 if row % 2 == 0 else -0.25
			_stones[at] = float(column) + 0.5 + shift + random.randf_range(-WANDER, WANDER) * 0.7
			_stones[at + 1] = float(row) + 0.5 + random.randf_range(-WANDER, WANDER)
			_stones[at + 2] = random.randf_range(-1.0, 1.0) * tuning.stone_uneven
			_stones[at + 3] = random.randf()


## How much higher or lower than the street's smooth shape the ground is
## here. Never much above it: the joints and ruts are cut down into it.
func height(distance: float, offset: float) -> float:
	if offset <= 0.0 or offset >= _tuning.road_width:
		return 0.0
	var size: float = _tuning.stone_size
	var x: float = distance / size + 2.0
	var y: float = offset / size + 2.0
	var column: int = clampi(int(x), 1, _long - 2)
	var row: int = clampi(int(y), 1, _wide - 2)
	var nearest: float = 1e9
	var second: float = 1e9
	var here: int = 0
	var there: int = 0
	for r: int in range(row - 1, row + 2):
		for c: int in range(column - 1, column + 2):
			var at: int = (r * _long + c) * 4
			var dx: float = _stones[at] - x
			var dy: float = _stones[at + 1] - y
			var away: float = dx * dx + dy * dy
			if away < nearest:
				second = nearest
				there = here
				nearest = away
				here = at
			elif away < second:
				second = away
				there = at
	# How far it is to the middle of the joint between this stone and the next one.
	var gx: float = _stones[here] - _stones[there]
	var gy: float = _stones[here + 1] - _stones[there + 1]
	var edge: float = (second - nearest) * 0.5 / maxf(sqrt(gx * gx + gy * gy), 0.001) * size
	var half: float = _tuning.stone_joint * 0.5
	var top: float = smoothstep(half * 0.4, half + _tuning.stone_round, edge)
	var rise: float = lerpf(-_tuning.stone_joint_depth, _stones[here + 2], top)
	rise -= rut(distance, offset) * _tuning.rut_depth
	# Flat along the foot of the curbs, and in front of the drain.
	rise *= smoothstep(0.0, 0.05, offset) * smoothstep(0.0, 0.05, _tuning.road_width - offset)
	return rise * (1.0 - smoothstep(_drain_from - 0.6, _drain_from - 0.1, distance))


## How deep in a wheel rut this spot is, from 0 to 1.
func rut(distance: float, offset: float) -> float:
	if _tuning.rut_depth <= 0.0:
		return 0.0
	# Carts do not steer straight, and some places are worn deeper than others.
	var wander: float = 0.05 * sin(distance * 0.55) + 0.025 * sin(distance * 1.7 + 1.0)
	var off: float = minf(absf(offset - _tuning.rut_offset - wander), absf(offset - _tuning.rut_offset - _tuning.rut_gauge - wander))
	var worn: float = 0.75 + 0.25 * sin(distance * 0.9 + 2.0)
	return worn * (1.0 - smoothstep(_tuning.rut_width * 0.25, _tuning.rut_width * 0.5 + 0.02, off))


## Draws the road and gives back its triangles for things to hit, in [param parent]'s own space.
func build(street: Street, parent: Node3D) -> PackedVector3Array:
	var long: int = int(ceilf(_length / FACET.x)) + 1
	var wide: int = int(ceilf(_tuning.road_width / FACET.y)) + 1
	var points: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var places: PackedVector2Array = PackedVector2Array()
	points.resize(long * wide)
	normals.resize(long * wide)
	places.resize(long * wide)
	var inward: Transform3D = parent.global_transform.affine_inverse()
	var offsets: PackedFloat32Array = PackedFloat32Array()
	var profile: PackedFloat32Array = PackedFloat32Array()
	for row: int in wide:
		offsets.append(minf(float(row) * FACET.y, _tuning.road_width))
		profile.append(street.profile_height(offsets[row]))
	for column: int in long:
		var distance: float = minf(float(column) * FACET.x, _length)
		var from: Vector3 = inward * street.position_at(distance)
		var across: Vector3 = inward.basis * street.road_dir_at(distance)
		for row: int in wide:
			var at: int = column * wide + row
			points[at] = from + across * offsets[row] + Vector3.UP * (profile[row] + height(distance, offsets[row]))
			places[at] = Vector2(distance, offsets[row])
	for column: int in long:
		for row: int in wide:
			var down: Vector3 = points[mini(column + 1, long - 1) * wide + row] - points[maxi(column - 1, 0) * wide + row]
			var out: Vector3 = points[column * wide + mini(row + 1, wide - 1)] - points[column * wide + maxi(row - 1, 0)]
			var up: Vector3 = down.cross(out).normalized()
			normals[column * wide + row] = up if up.y > 0.0 else -up
	var corners: PackedInt32Array = PackedInt32Array()
	var faces: PackedVector3Array = PackedVector3Array()
	for column: int in long - 1:
		for row: int in wide - 1:
			var a: int = column * wide + row
			# The same way round as the street's own triangles.
			for corner: int in [a, a + wide + 1, a + wide, a, a + 1, a + wide + 1]:
				corners.append(corner)
				faces.append(points[corner])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = places
	arrays[Mesh.ARRAY_INDEX] = corners
	var road: ArrayMesh = ArrayMesh.new()
	road.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	road.surface_set_material(0, _look())
	var shown: MeshInstance3D = MeshInstance3D.new()
	shown.name = "PavingStones"
	shown.mesh = road
	parent.add_child(shown)
	return faces


func _look() -> ShaderMaterial:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = preload("res://street/paving_stones.gdshader")
	var table: Image = Image.create_from_data(_long, _wide, false, Image.FORMAT_RGBAF, _stones.to_byte_array())
	look.set_shader_parameter(&"stones", ImageTexture.create_from_image(table))
	look.set_shader_parameter(&"stone_size", _tuning.stone_size)
	look.set_shader_parameter(&"joint", _tuning.stone_joint)
	look.set_shader_parameter(&"stone_color", _tuning.stone_color)
	look.set_shader_parameter(&"rut_offset", _tuning.rut_offset)
	look.set_shader_parameter(&"rut_gauge", _tuning.rut_gauge)
	look.set_shader_parameter(&"rut_width", _tuning.rut_width if _tuning.rut_depth > 0.0 else 0.0)
	for map: String in ["diff", "nor", "arm"]:
		look.set_shader_parameter("grain_" + map, Textures.map("granular_concrete/" + map))
	return look
