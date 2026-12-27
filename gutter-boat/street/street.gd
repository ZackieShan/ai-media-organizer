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
## Size of the small facets the ground is cut into round the pothole.
const PIT_GRAIN: float = 0.022
## How far out the pothole changes the ground, in half lengths and half
## widths: the hole, the bites out of its edge and the rim heaped round it.
const PIT_REACH: float = 1.45
## The picture of the pothole that the surface is drawn from: this many
## dots along it and across it.
const PIT_MAP: Vector2i = Vector2i(320, 136)
## How far that picture reaches, in half lengths and half widths. The
## cracking round a pothole goes further out than the hole does.
const PIT_MAP_REACH: float = 1.9

## The lawns climb gently away from the street: this much for each metre back.

@export var tuning: Tuning
@export var sidewalk_color: Color = Color(0.8, 0.78, 0.73)
@export var curb_color: Color = Color(0.83, 0.81, 0.76)
@export var gutter_color: Color = Color(0.64, 0.62, 0.6)
@export var road_color: Color = Color(0.23, 0.22, 0.28)
@export var lawn_color: Color = Color(0.37, 0.68, 0.24)
@export var driveway_color: Color = Color(0.6, 0.58, 0.63)
@export var drain_color: Color = Color(0.04, 0.03, 0.06)
## How shiny the wet street is. Lower is shinier.
@export_range(0.05, 1.0, 0.01) var wet_roughness: float = 0.36
## How lumpy the lawns are.
@export_range(0.0, 1.0, 0.01, "suffix:m") var lawn_bumpiness: float = 0.22
## How much alternate slabs differ in shade, so movement reads without textures.
@export_range(0.0, 0.3, 0.01) var slab_contrast: float = 0.035

## Length of the gutter in metres.
var length: float = 0.0
## Visible road past the drain. Does not extend the course or its water grid.
const ROAD_BEYOND: float = 110.0
const EXTRA_SLABS: int = 22
## False on a street with no pothole: the ground is then left whole.
var pothole: bool = true

## What the pothole's shape was last worked out for.
var _pit_key: Vector4 = Vector4(-1.0, -1.0, -1.0, -1.0)
## The waves in its outline: how big and where each starts.
var _pit_waves: PackedFloat32Array = PackedFloat32Array()
## The bites out of its edge: where each is (x, y) and how big (z), in half lengths and half widths.
var _pit_bites: Array[Vector3] = []
var _pit_noise: FastNoiseLite = FastNoiseLite.new()

var _positions: PackedVector3Array = PackedVector3Array()
var _tangents: PackedVector3Array = PackedVector3Array()
var _road_dirs: PackedVector3Array = PackedVector3Array()
var _slopes: PackedFloat32Array = PackedFloat32Array()
## How steeply the whole block falls, end to end.
var mean_slope: float = 0.02
## The road's stones, on a street that is paved with them. Null on tar.
var stones: LaidBed = null

@onready var _path: Path3D = $GutterPath
@onready var _mesh_instance: MeshInstance3D = $Mesh
@onready var _collision: CollisionShape3D = $Body/Collision


func _ready() -> void:
	_bake_frames()
	_measure_slope()
	if tuning.stream_bed:
		stones = StreamBed.new(tuning, self)
	elif tuning.paving_stones:
		stones = PavingStones.new(tuning, length, drain_start())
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
	var point := position_at(distance) + road_dir_at(distance) * offset + Vector3.UP * height
	if distance > length and not tuning.stream_bed:
		point += tangent_at(length) * (distance - length)
	return point


## Height of the ground above the gutter's deepest line, at this offset from the curb.
func profile_height(offset: float) -> float:
	if tuning.stream_bed:
		return StreamBed.profile(tuning, offset)
	if offset < 0.0:
		# The sidewalk tips gently toward the street, so it sheds water.
		return tuning.curb_height - offset * tuning.sidewalk_slope
	if offset < tuning.channel_offset:
		return tuning.curb_fillet_height * (1.0 - offset / tuning.channel_offset)
	if offset < tuning.pan_width:
		return (offset - tuning.channel_offset) * tuning.pan_slope
	# The road climbs to a crown down its middle and falls away to the far curb.
	var from_edge: float = minf(offset, tuning.road_width - offset + tuning.pan_width)
	return (
		(tuning.pan_width - tuning.channel_offset) * tuning.pan_slope
		+ maxf(from_edge - tuning.pan_width, 0.0) * tuning.road_slope
	)


## Height of the top of the far curb or the far bank, above the gutter's deepest line.
func far_height() -> float:
	return profile_height(tuning.road_width) + (0.0 if tuning.stream_bed else tuning.curb_height)


## The holes in the street that something is built down inside: each is how
## far along and out from the curb it starts, and how long and wide it is.
func openings() -> Array[Rect2]:
	var holes: Array[Rect2] = []
	if tuning.stream_bed:
		return holes
	var from: float = tuning.channel_offset - tuning.folded_half
	for distance: float in tuning.folded_distances:
		holes.append(Rect2(distance - tuning.folded_long * 0.5, from, tuning.folded_long, tuning.folded_half * 2.0))
	if tuning.ending == "grate":
		holes.append(Rect2(drain_start(), from, tuning.drain_length, tuning.folded_half * 2.0))
	return holes


## Distance along the gutter where the storm drain opening begins.
func drain_start() -> float:
	return length - tuning.drain_end_margin - tuning.drain_length


## Distance along the gutter where the storm drain opening ends.
func drain_end() -> float:
	return length - tuning.drain_end_margin


## Keep the hydraulic boundary out of the pavement on through streets.
func drain_barrier(distance: float) -> float:
	return tuning.drain_end_rise * smoothstep(drain_end(), drain_end() + 0.3, distance)


## How far the gutter bed is raised above the smooth curve at this distance.
## This is the driveway dip, a gentle hump that ends in a short, sharp drop,
## and the rise that closes off a stream beyond its pipe.
func bed_offset(distance: float) -> float:
	var end_rise: float = drain_barrier(distance) if tuning.stream_bed else 0.0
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
## this spot: the hole itself, steep at its broken lip and flatter across
## its lumpy floor. Just outside the lip the answer is below zero, where
## broken bits are heaped into a low rim, highest on the downstream side.
## Zero everywhere else. The water, the things that bump into the ground
## and what is drawn all ask this.
func pit_depth(distance: float, offset: float) -> float:
	if not pothole:
		return 0.0
	var along: float = (distance - tuning.pothole_distance) / (tuning.pothole_length * 0.5)
	if absf(along) >= PIT_REACH:
		return 0.0
	var across: float = (offset - tuning.pothole_offset) / (tuning.pothole_width * 0.5)
	if absf(across) >= PIT_REACH:
		return 0.0
	var from_edge: float = pit_from_edge(distance, offset)
	# The curb and the foot of it are not broken.
	var clear: float = smoothstep(0.015, 0.06, offset)
	if from_edge < 1.0:
		# Down the wall: steepest at the lip, easing onto the floor.
		var down: float = clampf((1.0 - from_edge) / maxf(tuning.pothole_wall, 0.02), 0.0, 1.0)
		var bowl: float = 1.0 - pow(1.0 - down, 2.4)
		# The floor is rubble, not a dish.
		var lumps: float = 0.5 + 0.5 * _pit_noise.get_noise_2d(distance * 11.0 + 40.0, offset * 11.0)
		return tuning.pothole_depth * bowl * (1.0 - tuning.pothole_rubble * lumps * down) * clear
	var out: float = (from_edge - 1.0) / maxf(tuning.pothole_lip_width, 0.02)
	if out >= 1.0 or tuning.pothole_lip <= 0.0:
		return 0.0
	# The heap is highest a little way out and thins to nothing.
	var heap: float = sqrt(out) * pow(1.0 - out, 1.5) * 3.08
	# Wheels and water both push what breaks off downstream.
	var downstream: float = smoothstep(-0.5, 0.6, along / maxf(Vector2(along, across).length(), 0.001))
	var side: float = lerpf(tuning.pothole_lip_upstream, 1.0, downstream)
	# It is crumbs, with gaps the water finds.
	var crumbs: float = clampf(0.55 + 1.5 * _pit_noise.get_noise_2d(distance * 23.0, offset * 23.0 + 90.0), 0.0, 1.3)
	return -tuning.pothole_lip * heap * side * crumbs * clear


## How far a spot is from the middle of the pothole, where 1 is its
## broken edge. The edge is a ragged round with bites out of it, a
## different one for each pothole.
func pit_from_edge(distance: float, offset: float, chipped: bool = true) -> float:
	_shape_pit()
	var along: float = (distance - tuning.pothole_distance) / (tuning.pothole_length * 0.5)
	var across: float = (offset - tuning.pothole_offset) / (tuning.pothole_width * 0.5)
	var angle: float = atan2(across, along)
	var edge: float = 1.0
	for wave: int in _pit_waves.size() / 2:
		edge -= _pit_waves[wave * 2] * (0.5 + 0.5 * sin(angle * float(wave + 2) + _pit_waves[wave * 2 + 1]))
	var from_edge: float = sqrt(along * along + across * across) / edge
	for bite: Vector3 in _pit_bites:
		var from_bite: float = Vector2(along - bite.x, across - bite.y).length() / bite.z
		# Whichever is nearer, run together where they meet.
		var blend: float = maxf(0.25 - absf(from_edge - from_bite), 0.0) / 0.25
		from_edge = minf(from_edge, from_bite) - blend * blend * 0.0625
	if chipped:
		# The edge itself is chipped, a few centimetres at a time.
		from_edge += tuning.pothole_roughness * 0.3 * _pit_noise.get_noise_2d(distance * 14.0, offset * 14.0)
	return from_edge


## The pothole's depth over a patch of ground this big, for water that is
## worked out in cells: the mean of a few spots, so that a round hole does
## not come out as a stack of blocks.
func pit_depth_over(distance: float, offset: float, long: float, wide: float) -> float:
	if not pothole or absf(distance - tuning.pothole_distance) >= tuning.pothole_length * 0.5 * PIT_REACH + long:
		return 0.0
	var sum: float = 0.0
	for step: Vector2 in [Vector2(-0.25, -0.25), Vector2(0.25, -0.25), Vector2(-0.25, 0.25), Vector2(0.25, 0.25)]:
		sum += pit_depth(distance + step.x * long, offset + step.y * wide)
	return sum * 0.25


## Works out this pothole's own shape, once, from where it is and the seed in the tuning.
func _shape_pit() -> void:
	var key: Vector4 = Vector4(
		tuning.pothole_distance, tuning.pothole_offset, float(tuning.pothole_seed), tuning.pothole_roughness
	)
	if key == _pit_key:
		return
	_pit_key = key
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(Vector3i(tuning.pothole_seed, roundi(tuning.pothole_distance * 10.0), roundi(tuning.pothole_offset * 100.0)))
	# Five waves round the outline, the slow ones the biggest. Together
	# they pull the edge in by as much as the roughness.
	_pit_waves.clear()
	var weights: Array[float] = [0.34, 0.26, 0.18, 0.13, 0.09]
	for weight: float in weights:
		_pit_waves.append(tuning.pothole_roughness * weight * random.randf_range(0.6, 1.4))
		_pit_waves.append(random.randf_range(0.0, TAU))
	# Two or three bites where another piece has broken away.
	_pit_bites.clear()
	for bite: int in random.randi_range(2, 3):
		var angle: float = random.randf_range(0.0, TAU)
		var size: float = random.randf_range(0.26, 0.4)
		var out: float = random.randf_range(0.5, 0.62)
		_pit_bites.append(Vector3(cos(angle) * out, sin(angle) * out, size))
	_pit_noise.seed = random.randi()
	_pit_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_pit_noise.frequency = 1.0
	_pit_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_pit_noise.fractal_octaves = 2


## The picture of the pothole the surface shader reads: in each dot, how
## far the ground is sunk in metres (red), how broken up the surface is
## from 0 to 1 (green: 1 in the hole, fading out through the cracked
## ground round it), and how far the spot is from the middle of the hole
## where 1 is its edge (blue).
func _pit_picture() -> ImageTexture:
	var dots: PackedFloat32Array = PackedFloat32Array()
	dots.resize(PIT_MAP.x * PIT_MAP.y * 4)
	var long: float = tuning.pothole_length * PIT_MAP_REACH
	var wide: float = tuning.pothole_width * PIT_MAP_REACH
	for row: int in PIT_MAP.y:
		var offset: float = tuning.pothole_offset + ((float(row) + 0.5) / float(PIT_MAP.y) - 0.5) * wide
		for column: int in PIT_MAP.x:
			var distance: float = tuning.pothole_distance + ((float(column) + 0.5) / float(PIT_MAP.x) - 0.5) * long
			var from_edge: float = pit_from_edge(distance, offset, false)
			var dot: int = (row * PIT_MAP.x + column) * 4
			dots[dot] = pit_depth(distance, offset)
			dots[dot + 1] = (1.0 - smoothstep(1.0, 1.75, from_edge)) * smoothstep(0.015, 0.06, offset)
			dots[dot + 2] = from_edge
			dots[dot + 3] = 1.0
	var picture: Image = Image.create_from_data(PIT_MAP.x, PIT_MAP.y, false, Image.FORMAT_RGBAF, dots.to_byte_array())
	# Half floats: every renderer can blend between their dots.
	picture.convert(Image.FORMAT_RGBAH)
	return ImageTexture.create_from_image(picture)


## World height of the ground at this spot.
func ground_height(distance: float, offset: float) -> float:
	var stone: float = stones.height(distance, offset) if stones != null else 0.0
	return position_at(distance).y + profile_height(offset) - pit_depth(distance, offset) + stone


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
	var far_walk: float = far_height()
	var holes: Array[Rect2] = openings()

	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces: PackedVector3Array = PackedVector3Array()
	var to_local_space: Transform3D = global_transform.affine_inverse()
	var joints: PackedFloat32Array = _slab_joints()
	if not tuning.stream_bed:
		for slab: int in EXTRA_SLABS:
			joints.append(length + ROAD_BEYOND * float(slab + 1) / float(EXTRA_SLABS))
	var driveway_from: float = tuning.dip_distance - tuning.driveway_width
	var pit_reach: float = tuning.pothole_length * 0.5 * PIT_REACH + PIT_GRAIN * 2.0 if pothole else -1.0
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
		var along_start: Vector3 = to_local_space.basis * tangent_at(start)
		var along_end: Vector3 = to_local_space.basis * tangent_at(end)
		var up: Vector3 = to_local_space.basis * Vector3.UP
		var in_pit: bool = absf(middle - tuning.pothole_distance) < pit_reach
		for strip: int in section.size() - 1:
			var near: Vector2 = section[strip]
			var far: Vector2 = section[strip + 1]
			var sunk: Array[float] = [
				pit_depth(start, near.x), pit_depth(start, far.x),
				pit_depth(end, far.x), pit_depth(end, near.x),
			]
			# A stream is a mesh of its own, banks and all.
			if tuning.stream_bed:
				continue
			# A road of stones is a mesh of its own, laid between the curbs.
			if middle < length and stones != null and near.x > -0.0005 and far.x < tuning.road_width + 0.0005 and not is_equal_approx(near.x, far.x):
				continue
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
				if at_drain and in_mouth and tuning.ending == "curb":
					color = drain_color / shade
					open_mouth = true
			elif across < tuning.pan_width:
				color = gutter_color
			elif across > tuning.road_width + 0.01:
				color = sidewalk_color
			elif is_equal_approx(near.x, far.x):
				color = curb_color
			color *= shade
			for hole: Rect2 in holes:
				if hole.has_point(Vector2(middle, across)):
					open_mouth = true
			# Where each corner is from the middle of the pothole, for the shader that draws it.
			var places: Array[Vector2] = [
				Vector2(start - tuning.pothole_distance, near.x - tuning.pothole_offset),
				Vector2(start - tuning.pothole_distance, far.x - tuning.pothole_offset),
				Vector2(end - tuning.pothole_distance, far.x - tuning.pothole_offset),
				Vector2(end - tuning.pothole_distance, near.x - tuning.pothole_offset),
			]
			if not open_mouth:
				var na: Vector3 = across_start * slopes[strip].x + up * slopes[strip].y
				var nb: Vector3 = across_start * slopes[strip + 1].x + up * slopes[strip + 1].y
				var nc: Vector3 = across_end * slopes[strip + 1].x + up * slopes[strip + 1].y
				var nd: Vector3 = across_end * slopes[strip].x + up * slopes[strip].y
				if in_pit and not is_equal_approx(near.x, far.x):
					# The ground leans the way the hole does, corner by corner.
					na += _pit_lean(start, near.x, along_start, across_start)
					nb += _pit_lean(start, far.x, along_start, across_start)
					nc += _pit_lean(end, far.x, along_end, across_end)
					nd += _pit_lean(end, near.x, along_end, across_end)
				_add_smooth_triangle(surface, [a, c, d], [na, nc, nd], color, [places[0], places[2], places[3]])
				_add_smooth_triangle(surface, [a, b, c], [na, nb, nc], color, [places[0], places[1], places[2]])
			if middle < length:
				faces.append_array(PackedVector3Array([a, c, d, a, b, c]))

	if stones != null:
		faces.append_array(stones.build(self, _mesh_instance))
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	_collision.shape = shape

	if tuning.stream_bed:
		return
	_add_lawn(surface, to_local_space, -tuning.sidewalk_width, profile_height(-tuning.sidewalk_width), -1.0)
	_add_lawn(surface, to_local_space, tuning.road_width + tuning.sidewalk_width, far_walk, 1.0)

	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = preload("res://street/street_surface.gdshader")
	for map: String in ["tar_map", "tar_normal", "tar_arm", "stone_map", "stone_normal", "stone_arm", "lawn_map"]:
		material.set_shader_parameter(map, Textures.map((STREET_PHOTOGRAPHS[map] as String).replace("granular_concrete", tuning.curb_stone)))
	material.set_shader_parameter(&"tar_worn", tuning.road_worn)
	if pothole:
		material.set_shader_parameter(&"pit_map", _pit_picture())
		material.set_shader_parameter(&"pit_size", Vector2(tuning.pothole_length, tuning.pothole_width) * PIT_MAP_REACH)
		material.set_shader_parameter(&"pit_deep", tuning.pothole_depth)
		material.set_shader_parameter(&"pit_layer", tuning.pothole_layer)
	surface.set_material(material)
	_mesh_instance.mesh = surface.commit()


## The street's cross-section as (offset from curb, height) pairs. The fine
## version adds a row of points across the pothole.
func _section(fine: bool) -> Array[Vector2]:
	var curb_top: float = tuning.curb_height
	var road_edge: float = profile_height(tuning.road_width)
	var far_walk: float = far_height()
	var section: Array[Vector2] = [
		Vector2(-tuning.sidewalk_width, profile_height(-tuning.sidewalk_width)),
		Vector2(-0.16, profile_height(-0.16)),
		Vector2(0.0, curb_top),
		Vector2(0.0, clampf(tuning.drain_height, tuning.curb_fillet_height, curb_top)),
		Vector2(0.0, tuning.curb_fillet_height),
	]
	var inner: Array[float] = [tuning.channel_offset, tuning.pan_width, (tuning.road_width + tuning.pan_width) * 0.5]
	if not openings().is_empty():
		inner.append(tuning.channel_offset - tuning.folded_half)
		inner.append(tuning.channel_offset + tuning.folded_half)
	if fine:
		var from: float = maxf(tuning.pothole_offset - tuning.pothole_width * 0.5 * PIT_REACH, 0.02)
		var to: float = tuning.pothole_offset + tuning.pothole_width * 0.5 * PIT_REACH
		var steps: int = maxi(int(ceilf((to - from) / PIT_GRAIN)), 1)
		for step: int in steps + 1:
			inner.append(lerpf(from, to, float(step) / float(steps)))
		inner.sort()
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
	for hole: Rect2 in openings():
		extras.append(hole.position.x)
		extras.append(hole.end.x)
	for extra: float in extras:
		if extra > 0.0 and extra < length:
			joints.append(extra)
	# Fine slices through the pothole. It is longer than it is wide, so
	# they can be a little further apart than the points across it.
	var slice_length: float = PIT_GRAIN * 1.35
	var pit_from: float = tuning.pothole_distance - tuning.pothole_length * 0.5 * PIT_REACH
	var pit_to: float = tuning.pothole_distance + tuning.pothole_length * 0.5 * PIT_REACH
	if pothole:
		var pit_slices: int = int(ceilf((pit_to - pit_from) / slice_length))
		for slice: int in pit_slices + 1:
			var at: float = pit_from + float(slice) * slice_length
			if at > 0.0 and at < length:
				joints.append(at)
	joints.sort()
	var result: PackedFloat32Array = PackedFloat32Array()
	for joint: float in joints:
		# Skip joints that would make a sliver of a slab.
		var sliver: float = slice_length * 0.6 if pothole and joint > pit_from and joint <= pit_to + 0.001 else 0.04
		if result.is_empty() or joint - result[result.size() - 1] > sliver:
			result.append(joint)
	result[result.size() - 1] = length
	return result


## Adds one smooth-shaded triangle, each corner with its own normal.
## [param places] says where each corner is from the middle of the pothole,
## in metres along and across. Left out, the corner is nowhere near it.
func _add_smooth_triangle(
	surface: SurfaceTool, points: Array[Vector3], normals: Array[Vector3], color: Color, places: Array[Vector2] = []
) -> void:
	color.a = 1.0
	for corner: int in 3:
		surface.set_color(color)
		surface.set_normal(normals[corner].normalized())
		surface.set_uv(places[corner] if not places.is_empty() else Vector2(1000.0, 1000.0))
		surface.add_vertex(points[corner])


## How the pothole leans the ground at a spot: what to add to a normal that points up.
func _pit_lean(distance: float, offset: float, along: Vector3, across: Vector3) -> Vector3:
	var reach: float = 0.007
	var down_along: float = (pit_depth(distance + reach, offset) - pit_depth(distance - reach, offset)) / (reach * 2.0)
	var down_across: float = (pit_depth(distance, offset + reach) - pit_depth(distance, offset - reach)) / (reach * 2.0)
	return along * down_along + across * down_across


## A lumpy lawn running along the back of a sidewalk. Scenery only.
## How much higher the lawn is, give or take its bumps, this far back from
## the sidewalk.
func lawn_rise(out: float, side: float = -1.0) -> float:
	return minf(out, _lawn_level_from()) * (tuning.lawn_slope_near if side < 0.0 else tuning.lawn_slope_far)


## How far back from the sidewalk the lawn stops climbing and lies level
## for the houses to stand on.
func _lawn_level_from() -> float:
	return maxf(tuning.house_setback - 0.5, 0.0) if tuning.setting == "houses" else INF


## [param side] is -1 behind the near sidewalk and 1 behind the far one.
func _add_lawn(
	surface: SurfaceTool, to_local_space: Transform3D, edge: float, edge_height: float, side: float
) -> void:
	if tuning.lawn_width <= 0.0:
		return
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 7 if side < 0.0 else 11
	var street_rows: int = maxi(int(length / 2.0), 1)
	var rows: int = street_rows + EXTRA_SLABS
	var lumpy: int = 4
	# Behind houses the ground carries on level, under them and between them.
	var has_yard: bool = tuning.setting == "houses" and tuning.yard_depth > 0.0
	var columns: int = lumpy + (1 if has_yard else 0)
	var paving: Array[Vector2] = HouseRow.level_spots(tuning, length, side)
	var grid: Array[PackedVector3Array] = []
	for row: int in rows + 1:
		var line: PackedVector3Array = PackedVector3Array()
		for column: int in columns + 1:
			var along: float = length * float(row) / float(street_rows)
			if row > street_rows:
				along = length + ROAD_BEYOND * float(row - street_rows) / float(EXTRA_SLABS)
			var out: float = tuning.lawn_width * pow(float(column) / float(lumpy), 1.5)
			var height: float = edge_height
			if column > lumpy:
				out = tuning.lawn_width + tuning.yard_depth
				height += lawn_rise(out, side)
			elif column > 0:
				along += random.randf_range(-0.6, 0.6)
				out += random.randf_range(-0.2, 0.2) * tuning.lawn_width / float(lumpy)
				var bump: float = random.randf_range(-1.0, 1.0) * lawn_bumpiness
				# Smooth where a walk or a driveway crosses, and where the houses stand.
				for strip: Vector2 in paving:
					bump *= smoothstep(1.4, 3.2, absf(along - strip.x) - strip.y * 0.5)
				if has_yard:
					bump *= 1.0 - smoothstep(_lawn_level_from() - 2.5, _lawn_level_from() - 0.5, out)
				height += lawn_rise(out, side) + bump
			line.append(to_local_space * to_world(clampf(along, 0.0, length + ROAD_BEYOND), edge + side * out, height))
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
