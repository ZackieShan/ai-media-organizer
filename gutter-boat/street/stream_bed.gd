class_name StreamBed
extends LaidBed
## The bed and banks of a stream that only runs when it rains: pebbles
## along the bottom, soft banks up to the grass, bars of stones with a gap
## in them and a pool below each, and rocks everywhere.
##
## The rocks are real models. The water sees each as a dome of the same
## size, and boats hit the shape of the model itself.

## Size of the facets the ground is drawn and hit with, near the water.
const FACET: Vector2 = Vector2(0.06, 0.045)
## No rocks this near the launch or the end.
const CLEAR_ENDS: float = 1.3
## Water can go round the outside of the last rock in midstream before the next one is allowed.
const MIDSTREAM_GAP: float = 0.9
## Where the middle of the building mat lies, out from the edge of the water.
const MAT_OFFSET: float = -0.5


## One rock: where it is, which model, and how it lies.
class BedRock:
	var at: Vector2 = Vector2.ZERO
	## Half its width, and how high it stands out of the ground.
	var radius: float = 0.1
	var high: float = 0.06
	var kind: StringName = &""
	var turn: float = 0.0
	var size: float = 1.0
	var sunk: float = 0.0


var rocks: Array[BedRock] = []

var _tuning: Tuning
var _street: Street
var _length: float = 0.0
var _noise: FastNoiseLite = FastNoiseLite.new()
## The rocks near each half metre of stream, so that only those are asked about.
var _near: Dictionary[int, Array] = {}


## The stream's smooth shape: how high the ground is above the deepest line, this far out.
static func profile(tuning: Tuning, offset: float) -> float:
	var foot: float = tuning.curb_fillet_height
	if offset < 0.0:
		return foot + (tuning.curb_height - foot) * _climb(-offset / tuning.bank_run)
	if offset < tuning.channel_offset:
		var up: float = 1.0 - offset / tuning.channel_offset
		return foot * up * up
	if offset < tuning.pan_width:
		var up: float = (offset - tuning.channel_offset) / (tuning.pan_width - tuning.channel_offset)
		return foot * up * up
	return foot + (tuning.far_bank_height - foot) * _climb((offset - tuning.pan_width) / tuning.bank_run)


static func _climb(along: float) -> float:
	var left: float = 1.0 - clampf(along, 0.0, 1.0)
	return 1.0 - left * left


func _init(tuning: Tuning, street: Street) -> void:
	_tuning = tuning
	_street = street
	_length = street.length
	_noise.seed = tuning.stream_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.fractal_octaves = 3
	_scatter()


func height(distance: float, offset: float) -> float:
	var ground_here: float = ground(distance, offset)
	var top: float = ground_here
	for rock: BedRock in _near.get(int(distance * 2.0), []):
		var away: float = rock.at.distance_squared_to(Vector2(distance, offset)) / (rock.radius * rock.radius)
		if away < 1.0:
			# Steep at the sides and rounded on top, standing on the ground at its middle.
			top = maxf(top, ground_here + rock.high * sqrt(1.0 - away))
	return top


## The same without the rocks.
func ground(distance: float, offset: float) -> float:
	var channel: float = _tuning.channel_offset
	# How far out of the bed and onto the banks this is.
	var out: float = maxf(-offset, offset - _tuning.pan_width)
	var on_bank: float = smoothstep(-0.15, _tuning.bank_run, out)
	var rise: float = _noise.get_noise_2d(distance * 1.6, offset * 1.9) * _tuning.bed_lumps * (1.0 - on_bank) * 1.6
	rise += _noise.get_noise_2d(distance * 0.7 + 50.0, offset * 0.7) * _tuning.bank_lumps * on_bank * smoothstep(-0.1, 0.35, out)
	if on_bank < 1.0:
		for sill: float in _tuning.pool_distances:
			var along: float = distance - sill
			if along < -0.4 or along > _tuning.pool_length + 0.2:
				continue
			# The bar: a low ridge with a gap where the deepest line goes through.
			var off: float = absf(offset - channel)
			var bar: float = exp(-pow(along / 0.13, 2.0)) * smoothstep(_tuning.sill_gap * 0.3, _tuning.sill_gap * 0.75, off)
			rise += _tuning.sill_height * bar * (1.0 - on_bank)
			# The pool: scooped out below it, deepest near its head.
			var down: float = clampf((along - 0.08) / _tuning.pool_length, 0.0, 1.0)
			var scoop: float = sin(PI * pow(down, 0.6))
			rise -= _tuning.pool_depth * scoop * (1.0 - smoothstep(0.12, channel + 0.05, off))
	# Smooth at the very top and at the end, where other things are built onto it.
	var calm: float = smoothstep(0.0, 0.6, distance) * (1.0 - smoothstep(_street.drain_start() - 0.7, _street.drain_start() - 0.1, distance))
	rise *= lerpf(on_bank * 0.6, 1.0, calm)
	# A level place trodden into the bank, for the mat the boats are built on.
	var trodden: float = _trodden(distance, offset)
	if trodden > 0.0:
		var level: float = _street.position_at(_tuning.launch_distance).y + profile(_tuning, MAT_OFFSET)
		rise = lerpf(rise, level - _street.position_at(distance).y - profile(_tuning, offset), trodden)
	return rise


## 1 on the level place the building mat lies on, down to 0 a little way off.
func _trodden(distance: float, offset: float) -> float:
	return 1.0 - smoothstep(0.05, 0.28, from_mat(distance, offset))


## How far this spot is from the edge of the building mat. Nothing on the mat itself.
func from_mat(distance: float, offset: float) -> float:
	var out: Vector2 = Vector2(
		absf(distance - _tuning.launch_distance) - _tuning.bench_length * 0.5,
		absf(offset - MAT_OFFSET) - _tuning.bench_width * 0.5)
	return out.max(Vector2.ZERO).length()


## World position on the ground at any spot, well back from the banks included.
func spot(distance: float, offset: float) -> Vector3:
	var at: float = clampf(distance, 0.0, _length)
	var out: float = maxf(-_tuning.sidewalk_width - offset, offset - _tuning.road_width - _tuning.sidewalk_width)
	var back: float = _street.lawn_rise(out, -1.0 if offset < 0.0 else 1.0) if out > 0.0 else 0.0
	back *= 1.0 - _trodden(at, offset)
	return _street.to_world(at, offset, profile(_tuning, offset) + ground(at, offset) + back) + _street.tangent_at(at) * (distance - at)


func build(street: Street, parent: Node3D) -> PackedVector3Array:
	var offsets: PackedFloat32Array = _across()
	var wide: int = offsets.size()
	var long: int = int(ceilf(_length / FACET.x)) + 1
	var points: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var places: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	points.resize(long * wide)
	normals.resize(long * wide)
	places.resize(long * wide)
	colors.resize(long * wide)
	var inward: Transform3D = parent.global_transform.affine_inverse()
	for column: int in long:
		var distance: float = minf(float(column) * FACET.x, _length)
		for row: int in wide:
			var at: int = column * wide + row
			points[at] = inward * spot(distance, offsets[row])
			places[at] = Vector2(distance, offsets[row])
			# Red is how far up the bank this is: 0 on the pebbles, 1 on the grass.
			var out: float = maxf(-offsets[row], offsets[row] - _tuning.pan_width)
			colors[at] = Color(smoothstep(-0.12, 0.3, out), 0.0, 0.0)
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
			# Only the ground a boat could get to has to be solid.
			var solid: bool = offsets[row] > -1.2 and offsets[row] < _tuning.road_width + 0.6
			for corner: int in [a, a + wide + 1, a + wide, a, a + 1, a + wide + 1]:
				corners.append(corner)
				if solid:
					faces.append(points[corner])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = places
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = corners
	var land: ArrayMesh = ArrayMesh.new()
	land.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	land.surface_set_material(0, look())
	var shown: MeshInstance3D = MeshInstance3D.new()
	shown.name = "StreamBed"
	shown.mesh = land
	parent.add_child(shown)
	_set_rocks(street, parent)
	return faces


## Where the rows of the ground are, out from the near bank's foot: close
## together by the water and further apart up the banks and beyond.
func _across() -> PackedFloat32Array:
	var rows: Array[float] = []
	var at: float = -0.1
	while at < _tuning.pan_width + 0.1:
		rows.append(at)
		at += FACET.y
	var step: float = FACET.y
	while at < _tuning.road_width + _tuning.sidewalk_width + _tuning.lawn_width:
		rows.append(at)
		step = minf(step * 1.12, 1.2)
		at += step
	rows.append(_tuning.road_width + _tuning.sidewalk_width + _tuning.lawn_width)
	at = -0.1
	step = FACET.y
	while at > -_tuning.sidewalk_width - _tuning.lawn_width:
		step = minf(step * 1.12, 1.2)
		at -= step
		rows.append(at)
	rows.sort()
	return PackedFloat32Array(rows)


## Deals out the rocks: some out in the water with room to pass between
## them, most of them along its edges, and a heap at each end of every bar.
func _scatter() -> void:
	if _tuning.stream_rocks.is_empty():
		return
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = _tuning.stream_seed * 31 + 7
	var from: float = _tuning.launch_distance + CLEAR_ENDS
	var to: float = _street.drain_start() - CLEAR_ENDS * 0.5
	for sill: float in _tuning.pool_distances:
		for side: float in [-1.0, 1.0]:
			for stone: int in 3:
				var off: float = _tuning.sill_gap * 0.5 + 0.09 + 0.16 * float(stone) + random.randf_range(0.0, 0.05)
				_add_rock(random, Vector2(sill + random.randf_range(-0.07, 0.07), _tuning.channel_offset + side * off), random.randf_range(0.08, 0.13))
	var last: float = -10.0
	var midstream: int = 0
	for index: int in int((to - from) * _tuning.rocks_per_metre):
		var distance: float = random.randf_range(0.2, _length - 0.4)
		var radius: float = lerpf(_tuning.rock_smallest, _tuning.rock_biggest, pow(random.randf(), 2.2))
		# Along the edges: anywhere from the shallows to the top of the bank.
		var out: float = random.randf_range(-0.02, _tuning.bank_run * 0.9)
		var offset: float = -out if random.randf() < 0.5 else _tuning.pan_width + out
		_add_rock(random, Vector2(distance, offset), radius)
	# The ones in midstream are dealt in order, a stride apart, on alternate sides.
	last = from
	while last < to and _tuning.rocks_midstream > 0.0:
		last += MIDSTREAM_GAP * random.randf_range(0.8, 1.6)
		if random.randf() > _tuning.rocks_midstream * 2.0:
			continue
		var clear: bool = last < to
		for sill: float in _tuning.pool_distances:
			clear = clear and (last < sill - 1.3 or last > sill + 0.8)
		for branch: float in [_tuning.branch_distance, _tuning.leaf_dam_distance]:
			clear = clear and absf(last - branch) > 0.8
		if not clear:
			continue
		midstream += 1
		var side: float = 1.0 if midstream % 2 == 0 else -1.0
		_add_rock(random, Vector2(last, _tuning.channel_offset + side * random.randf_range(0.1, 0.26)), random.randf_range(0.06, 0.11))


func _add_rock(random: RandomNumberGenerator, at: Vector2, radius: float) -> void:
	# Nothing in front of the launch or the way out.
	var by_water: bool = absf(at.y - _tuning.channel_offset) < 0.55
	if by_water and (at.x < _tuning.launch_distance + CLEAR_ENDS * 0.6 or at.x > _street.drain_start() - 0.5):
		return
	if from_mat(at.x, at.y) < radius + 0.04:
		return
	var rock: BedRock = BedRock.new()
	rock.at = at
	rock.kind = _tuning.stream_rocks[random.randi() % _tuning.stream_rocks.size()]
	rock.turn = random.randf() * TAU
	var box: Vector3 = Props.mesh(rock.kind).get_aabb().size
	rock.size = radius * 4.0 / (box.x + box.z)
	rock.radius = radius
	rock.sunk = box.y * rock.size * random.randf_range(0.18, 0.38)
	rock.high = box.y * rock.size - rock.sunk
	rocks.append(rock)
	for slot: int in range(int((at.x - radius) * 2.0) - 1, int((at.x + radius) * 2.0) + 2):
		if not _near.has(slot):
			_near[slot] = []
		_near[slot].append(rock)


func _set_rocks(street: Street, parent: Node3D) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Rocks"
	street.add_child(body)
	var places: Dictionary[StringName, Array] = {}
	var hulls: Dictionary[StringName, PackedVector3Array] = {}
	for rock: BedRock in rocks:
		var foot: Vector3 = spot(rock.at.x, rock.at.y) + Vector3.DOWN * rock.sunk
		var stand: Transform3D = Transform3D(Basis(Vector3.UP, rock.turn) * Basis(Vector3.RIGHT, 0.12 * sin(rock.turn * 5.0)), foot)
		if not places.has(rock.kind):
			places[rock.kind] = []
			hulls[rock.kind] = (Props.mesh(rock.kind).create_convex_shape(true, true) as ConvexPolygonShape3D).points
		places[rock.kind].append(Transform3D(stand.basis.scaled_local(Vector3.ONE * rock.size), foot))
		if rock.at.y < -0.7 or rock.at.y > _tuning.road_width:
			continue
		var points: PackedVector3Array = PackedVector3Array()
		for point: Vector3 in hulls[rock.kind]:
			points.append(point * rock.size)
		var hull: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		hull.points = points
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = hull
		body.add_child(collision)
		collision.global_transform = stand
	for kind: StringName in places:
		var many: MultiMesh = MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = Props.mesh(kind)
		many.instance_count = places[kind].size()
		for index: int in places[kind].size():
			many.set_instance_transform(index, places[kind][index])
		var shown: MultiMeshInstance3D = MultiMeshInstance3D.new()
		shown.multimesh = many
		parent.add_child(shown)
		shown.global_transform = Transform3D.IDENTITY


func look() -> ShaderMaterial:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = preload("res://street/stream_bed.gdshader")
	Textures.give(look, "floor", _tuning.stream_floor)
	Textures.give(look, "bank", _tuning.stream_bank)
	look.set_shader_parameter(&"floor_color", _tuning.stream_floor_color)
	look.set_shader_parameter(&"bank_color", _tuning.stream_bank_color)
	return look
