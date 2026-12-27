class_name Scenery
extends Node3D
## What stands around the gutter. Which it is depends on the street's
## setting (see Tuning.setting): a row of painted houses behind lawns, a
## back alley shut in by walls and fences, or a park of trees and hedges.
## Flowers and long grass grow along whatever lawn there is, and
## streetlamps stand where the street has them. The lamps are off by day.
## The models come from Blender (see Props). Nothing here touches the
## water or the boats.

## Where the lantern's glass is on the generated lamp post, as shares of the arm's reach and the post's height.
const LANTERN: Vector2 = Vector2(0.97, 0.953)
## How far a generated house's wash of colour is thinned toward white (1 is no wash at all).
const HOUSE_WASH: float = 0.5
## How much brighter a bin's colour is laid over the generated bin than it would be painted.
const BIN_TINT: float = 1.4
## How many times the far-off picture goes round the street, how many flat pieces each is bent into,
## and how far below the street's lowest point its foot is.
const BACKDROP_PICTURES: int = 6
const BACKDROP_PIECES: int = 8
const BACKDROP_SUNK: float = 3.0
const WASHED_CAR_COLOR: Color = Color(0.25, 0.6, 0.85)
## How far a front walk stands above the lawn, and how far its sides go down into it.
const PAVING_PROUD: float = 0.035
const PAVING_SKIRT: float = 0.3
## How far in under the front of a house its paving carries on.
const PAVING_UNDER: float = 2.5
## How brightly a generated house's lit windows shine.
const WINDOW_GLOW: float = 1.6
const BIN_COLORS: Array[Color] = [
	Color(0.16, 0.3, 0.2), Color(0.1, 0.1, 0.11), Color(0.14, 0.24, 0.42), Color(0.36, 0.24, 0.16),
]

@export var tuning: Tuning
@export var street: Street

var _lamps: Array[SpotLight3D] = []
var _bulbs: Array[StandardMaterial3D] = []
var _flicker: float = 1.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_random.seed = 21
	_build_lamps()
	match tuning.setting:
		"alley":
			_build_alley()
			_build_houses()
		"park":
			_build_park()
		_:
			_build_houses()
	_build_flowers()
	_build_backdrop()
	_build_dry_day()


func _process(delta: float) -> void:
	if _lamps.is_empty() or tuning.lamp_flicker <= 0.0 or not tuning.lamps_lit:
		return
	# One lamp has a bad bulb. It dips now and then and comes back.
	if _random.randf() < tuning.lamp_flicker * delta:
		_flicker = _random.randf_range(0.15, 0.5)
	_flicker = minf(_flicker + delta * 3.0, 1.0)
	var index: int = mini(1, _lamps.size() - 1)
	_lamps[index].light_energy = tuning.lamp_energy * _flicker
	_bulbs[index].emission_energy_multiplier = 3.0 * _flicker


func _build_lamps() -> void:
	if tuning.lamp_spacing <= 0.0:
		return
	var distance: float = tuning.lamp_first_distance
	while distance < street.length:
		var foot: Vector3 = street.to_world(distance, -1.2, tuning.curb_height)
		var across: Vector3 = street.road_dir_at(distance)
		var along: Vector3 = street.tangent_at(distance)
		var lamp: Node3D = Node3D.new()
		add_child(lamp)
		lamp.global_transform = Transform3D(Basis(across, Vector3.UP, -along), foot)

		# A steel post with a swept arm and a lantern, modelled in Blender 6 m
		# tall with a 2.2 m arm, and stretched to the height and reach asked for.
		var post: MeshInstance3D = Props.instance(&"lamp_post")
		post.scale = Vector3(tuning.lamp_arm / 2.2, tuning.lamp_height / 6.0, 1.0)
		var bulb: StandardMaterial3D = Props.material(&"lamp_post", "lens")
		bulb.albedo_color = tuning.lamp_color if tuning.lamps_lit else Color(0.85, 0.86, 0.8)
		bulb.emission_enabled = tuning.lamps_lit
		bulb.emission = tuning.lamp_color
		bulb.emission_energy_multiplier = 3.0
		Props.paint(post, "lens", bulb)
		lamp.add_child(post)
		if Props.has_generated(&"lamp_post"):
			# A generated post has no lens to light, so a bulb is hung under its lantern.
			var glass: SphereMesh = SphereMesh.new()
			glass.radius = 0.13
			glass.height = 0.09
			glass.material = bulb
			var shown: MeshInstance3D = MeshInstance3D.new()
			shown.mesh = glass
			shown.position = Vector3(tuning.lamp_arm * LANTERN.x, tuning.lamp_height * LANTERN.y, 0.0)
			shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lamp.add_child(shown)
		distance += tuning.lamp_spacing
		if not tuning.lamps_lit:
			continue

		var light: SpotLight3D = SpotLight3D.new()
		light.light_color = tuning.lamp_color
		light.light_energy = tuning.lamp_energy
		light.spot_range = tuning.lamp_height * 2.2
		light.spot_angle = tuning.lamp_cone
		light.spot_angle_attenuation = 0.6
		light.spot_attenuation = 0.8
		light.shadow_enabled = true
		light.position = Vector3(tuning.lamp_arm, tuning.lamp_height - 0.12, 0.0)
		light.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		lamp.add_child(light)
		_lamps.append(light)
		_bulbs.append(bulb)


## A row of houses behind each sidewalk. There are three, modelled in
## Blender: a bungalow with a porch, a tall one with its gable to the
## street, and one with a dormer and a garage. Each gets its own paint, and
## some have a lamp on inside against the gloom.
func _build_houses() -> void:
	var paints: Dictionary[String, Material] = {}
	var washes: Dictionary[String, StandardMaterial3D] = {}
	var dark: StandardMaterial3D = Props.material(&"house_a", "glass")
	dark.albedo_color = tuning.window_color
	var lit: StandardMaterial3D = Props.material(&"house_a", "glass_lit")
	lit.albedo_color = tuning.window_lit_color
	lit.emission = tuning.window_lit_color
	var near_edge: float = -tuning.sidewalk_width - tuning.house_setback
	var far_edge: float = tuning.road_width + tuning.sidewalk_width + tuning.house_setback
	var far_height: float = street.profile_height(tuning.road_width) + tuning.curb_height
	# The lawn is level where the houses stand, and they stand on it, not in it.
	var up: float = street.lawn_rise(tuning.house_setback) - 0.05
	for planned: HouseRow.House in HouseRow.plan(tuning, street.length):
		var side: float = planned.side
		var edge: float = near_edge if side < 0.0 else far_edge
		var lawn: float = tuning.curb_height if side < 0.0 else far_height
		var at: float = clampf(planned.middle, 0.0, street.length)
		var ground: Vector3 = street.to_world(at, edge + side * planned.back, lawn + up)
		ground -= street.tangent_at(at) * (at - planned.middle)
		# The front door looks at the street, whichever side it is on.
		var along: Vector3 = street.tangent_at(at) * -side
		var front: Vector3 = street.road_dir_at(at) * -side
		var house: MeshInstance3D = Props.instance(planned.kind)
		var key: String = "%s %s %s" % [planned.kind, planned.color.to_html(), planned.is_lit]
		if Props.has_generated(planned.kind):
			# Its paint is in its picture: a wash of the colour over it tells one from the next,
			# and its lit windows (the glow map made when it was fitted) are on or off.
			if not washes.has(key):
				var thin: Color = planned.color.lerp(Color.WHITE, HOUSE_WASH)
				# Only its hue: as bright as white, so the wash does not darken the house.
				var wash: StandardMaterial3D = Props.tinted(planned.kind, Color(thin.r / thin.v, thin.g / thin.v, thin.b / thin.v))
				wash.emission_enabled = wash.emission_enabled and planned.is_lit
				wash.emission_energy_multiplier = WINDOW_GLOW
				washes[key] = wash
			house.set_surface_override_material(0, washes[key])
		else:
			var paint: String = "%s %s" % [planned.kind, planned.color.to_html()]
			if not paints.has(paint):
				paints[paint] = Props.painted(planned.kind, "paint", planned.color)
			Props.paint(house, "paint", paints[paint])
			Props.paint(house, "glass", dark)
			Props.paint(house, "glass_lit", lit if planned.is_lit else dark)
		add_child(house)
		house.global_transform = Transform3D(Basis(along, Vector3.UP, front).orthonormalized().scaled_local(Vector3.ONE * planned.size), ground)
	_build_paving()


## The far-off trees and roofs: a picture on a wall standing in a ring round
## the whole street, fading out upward into the sky. The picture is laid
## forward and then backward in turn, so it meets itself without a seam.
func _build_backdrop() -> void:
	var file: String = "res://art/backdrops/%s.jpg" % tuning.backdrop
	if tuning.backdrop.is_empty() or not ResourceLoader.exists(file):
		return
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = preload("res://scenery/backdrop.gdshader")
	look.set_shader_parameter("picture", load(file))
	look.set_shader_parameter("tint", tuning.backdrop_tint)
	look.set_shader_parameter("fade_from", tuning.backdrop_fade_from)
	look.set_shader_parameter("fade_to", tuning.backdrop_fade_to)
	var top: Vector3 = street.to_world(0.0, tuning.road_width * 0.5, 0.0)
	var bottom: Vector3 = street.to_world(street.length, tuning.road_width * 0.5, 0.0)
	var middle: Vector3 = (top + bottom) * 0.5
	# Its foot is below the lowest ground there is, so that it never shows.
	var foot: float = minf(top.y, bottom.y) - BACKDROP_SUNK
	var radius: float = tuning.backdrop_distance + street.length * 0.5
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pieces: int = BACKDROP_PICTURES * BACKDROP_PIECES
	for piece: int in pieces:
		var corners: Array[Vector3] = []
		var across: Array[float] = []
		for edge: int in [piece, piece + 1]:
			var angle: float = TAU * float(edge) / float(pieces)
			corners.append(Vector3(middle.x + cos(angle) * radius, foot, middle.z + sin(angle) * radius))
			# Forward through one picture, backward through the next.
			var along: float = fposmod(float(edge) / float(BACKDROP_PIECES), 2.0)
			across.append(along if along <= 1.0 else 2.0 - along)
		var up: Vector3 = Vector3.UP * tuning.backdrop_height
		var points: Array[Vector3] = [corners[0], corners[1], corners[1] + up, corners[0], corners[1] + up, corners[0] + up]
		var maps: Array[Vector2] = [Vector2(across[0], 1.0), Vector2(across[1], 1.0), Vector2(across[1], 0.0), Vector2(across[0], 1.0), Vector2(across[1], 0.0), Vector2(across[0], 0.0)]
		for corner: int in points.size():
			surface.set_uv(maps[corner])
			surface.add_vertex(to_local(points[corner]))
	var wall: MeshInstance3D = MeshInstance3D.new()
	wall.mesh = surface.commit()
	wall.material_override = look
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall.extra_cull_margin = radius
	add_child(wall)


## What a dry day's water comes from: a car being washed on a driveway
## where the hose is, and a pool being drained on the lawn where the curb
## pipe is. Scenery only. The hose and the pipe are the water.
func _build_dry_day() -> void:
	if not HouseRow.has_walks(tuning):
		return
	var back: float = -tuning.sidewalk_width
	if tuning.car_wash and Props.has_generated(&"car_body"):
		var at: float = clampf(HouseRow.car_wash_distance(tuning), 0.0, street.length)
		# Nose in toward the house, lying on the driveway's own slope. A car's front is its -Z.
		var out: float = 3.4
		var nose: Vector3 = street.to_world(at, back - out - 1.0, tuning.curb_height + street.lawn_rise(out + 1.0) + PAVING_PROUD)
		var tail: Vector3 = street.to_world(at, back - out + 1.0, tuning.curb_height + street.lawn_rise(out - 1.0) + PAVING_PROUD)
		var backward: Vector3 = (tail - nose).normalized()
		var right: Vector3 = Vector3.UP.cross(backward).normalized()
		var car: MeshInstance3D = Props.instance(&"car_body")
		car.set_surface_override_material(0, Props.tinted(&"car_body", WASHED_CAR_COLOR))
		add_child(car)
		car.global_transform = Transform3D(Basis(right, backward.cross(right), backward), (nose + tail) * 0.5)
		if Props.has_generated(&"wash_bucket"):
			var bucket: MeshInstance3D = Props.instance(&"wash_bucket")
			add_child(bucket)
			bucket.global_transform = Transform3D(
				Basis.IDENTITY, street.to_world(at - 1.25, back - 1.5, tuning.curb_height + street.lawn_rise(1.5) + PAVING_PROUD)
			)
	if tuning.pool and Props.has_generated(&"pool"):
		var at: float = clampf(tuning.pipe_distance, 0.0, street.length)
		var out: float = 3.3
		var pool: MeshInstance3D = Props.instance(&"pool")
		add_child(pool)
		pool.global_transform = Transform3D(
			Basis(Vector3.UP, 0.7), street.to_world(at, back - out, tuning.curb_height + street.lawn_rise(out) - 0.06)
		)


## A concrete walk from the sidewalk to each front door, and a driveway up
## to each garage. The street levels its lawn where they cross it.
func _build_paving() -> void:
	if not HouseRow.has_walks(tuning):
		return
	var concrete: StandardMaterial3D = StandardMaterial3D.new()
	concrete.albedo_texture = Textures.map("granular_concrete/diff")
	concrete.albedo_color = tuning.walk_color
	concrete.roughness = 0.9
	concrete.uv1_triplanar = true
	concrete.uv1_world_triplanar = true
	concrete.uv1_scale = Vector3.ONE * 0.6
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var far_height: float = street.profile_height(tuning.road_width) + tuning.curb_height
	for side: float in [-1.0, 1.0]:
		var edge: float = -tuning.sidewalk_width if side < 0.0 else tuning.road_width + tuning.sidewalk_width
		var lawn: float = tuning.curb_height if side < 0.0 else far_height
		for strip: Vector2 in HouseRow.paving(tuning, street.length, side):
			# From the back of the sidewalk to under the porch or up to the garage door, which is set
			# back from the porch, in short lengths that follow the lawn.
			var reach: float = tuning.house_setback + PAVING_UNDER
			var steps: int = maxi(int(ceilf(reach / 0.75)), 1)
			var before: Array[Vector3] = []
			for step: int in steps + 1:
				var out: float = reach * float(step) / float(steps)
				var now: Array[Vector3] = []
				for across: float in [-0.5, 0.5]:
					now.append(to_local(street.to_world(strip.x + across * strip.y, edge + side * out, lawn + street.lawn_rise(out) + PAVING_PROUD)))
				if step > 0:
					_add_slab(surface, before, now, side)
				before = now
	surface.generate_normals()
	var paved: MeshInstance3D = MeshInstance3D.new()
	paved.mesh = surface.commit()
	paved.material_override = concrete
	add_child(paved)


## One length of paving: its top, and a skirt down each side into the grass.
func _add_slab(surface: SurfaceTool, from: Array[Vector3], to: Array[Vector3], side: float) -> void:
	var down: Vector3 = Vector3.DOWN * PAVING_SKIRT
	var quads: Array[Array] = [
		[from[0], from[1], to[1], to[0]],
		[from[0] + down, from[0], to[0], to[0] + down],
		[from[1], from[1] + down, to[1] + down, to[1]],
	]
	for quad: Array in quads:
		# The two sides of the street are mirror images, so the winding flips with them.
		var order: PackedInt32Array = PackedInt32Array([0, 1, 2, 0, 2, 3] if side < 0.0 else [0, 2, 1, 0, 3, 2])
		for corner: int in order:
			surface.add_vertex(quad[corner])


## A back alley: brick walls and board fences hard up against the back of
## both sidewalks, and bins put out along them. The backs of the houses
## show over the top.
func _build_alley() -> void:
	var far_height: float = street.profile_height(tuning.road_width) + tuning.curb_height
	for side: float in [-1.0, 1.0]:
		var edge: float = -tuning.sidewalk_width - 0.12 if side < 0.0 else tuning.road_width + tuning.sidewalk_width + 0.12
		var height: float = street.profile_height(-tuning.sidewalk_width) if side < 0.0 else far_height
		var distance: float = _random.randf_range(-5.0, -3.0)
		while distance < street.length + 5.0:
			# A stretch of wall, then a stretch of fence, each a few lengths long.
			var brick: bool = _random.randf() < 0.55
			var piece: float = 4.0 if brick else 2.0
			for count: int in _random.randi_range(1, 2) if brick else _random.randi_range(2, 4):
				_stand_along(&"brick_wall" if brick else &"board_fence", distance, piece, edge, height, side)
				distance += piece
	# Bins, most of them against the near wall where the kid can see them.
	var paints: Dictionary[Color, StandardMaterial3D] = {}
	var tints: Dictionary[Color, StandardMaterial3D] = {}
	# Its own dice, so tipping a bin does not move anything else on the street.
	var tipped: RandomNumberGenerator = RandomNumberGenerator.new()
	tipped.seed = 5
	for bin: int in tuning.bin_count:
		var near: bool = _random.randf() < 0.7
		var offset: float = -tuning.sidewalk_width + 0.3 if near else tuning.road_width + tuning.sidewalk_width - 0.3
		var distance: float = _random.randf_range(1.0, street.length - 1.0)
		var facing: float = 1.0 if near else -1.0
		var color: Color = BIN_COLORS[_random.randi() % BIN_COLORS.size()]
		if not paints.has(color):
			paints[color] = Props.material(&"wheelie_bin", "paint")
			paints[color].albedo_color = color
		var made: MeshInstance3D = Props.instance(&"wheelie_bin")
		if Props.has_generated(&"wheelie_bin"):
			if not tints.has(color):
				# A pale grey bin in the picture, so the colour is laid over it brighter than paint would be.
				tints[color] = Props.tinted(&"wheelie_bin", Color(color.r * BIN_TINT, color.g * BIN_TINT, color.b * BIN_TINT))
			made.set_surface_override_material(0, tints[color])
		else:
			Props.paint(made, "paint", paints[color])
		add_child(made)
		var ground: float = street.profile_height(offset) if near else far_height
		var turned: Basis = Basis(
			street.tangent_at(distance) * facing, Vector3.UP, street.road_dir_at(distance) * facing
		).orthonormalized().rotated(Vector3.UP, _random.randf_range(-0.35, 0.35))
		made.global_transform = Transform3D(turned, street.to_world(distance, offset, ground))
		if tipped.randf() < tuning.bins_tipped:
			# Blown over onto its front, toward the gutter. It lies on the half of its depth that was its front.
			var depth: float = made.mesh.get_aabb().size.z
			made.global_transform = Transform3D(turned * Basis(Vector3.RIGHT, PI * 0.5), street.to_world(distance, offset + facing * 0.15, ground + depth * 0.5))


## Stands one length of wall or fence along the back of a sidewalk, from
## [param distance] on, following the street as it bends and falls.
func _stand_along(prop: StringName, distance: float, piece: float, edge: float, height: float, side: float) -> void:
	var from: Vector3 = _beside(distance, edge, height)
	var to: Vector3 = _beside(distance + piece, edge, height)
	# A fence shows the alley its back, rails and posts, whichever side it is on.
	var start: Vector3 = from if side < 0.0 else to
	var run: Vector3 = (to - from) / piece * (1.0 if side < 0.0 else -1.0)
	var made: MeshInstance3D = Props.instance(prop)
	add_child(made)
	made.global_transform = Transform3D(Basis(run, Vector3.UP, run.cross(Vector3.UP).normalized()), start)


## A spot beside the street, which may be a little before its top or past its bottom.
func _beside(distance: float, offset: float, height: float) -> Vector3:
	var at: float = clampf(distance, 0.0, street.length)
	return street.to_world(at, offset, height) + street.tangent_at(at) * (distance - at)


## A park: trees on wide lawns, some of them leaning out over the gutter,
## a clipped hedge along the back, and a bench every so often.
func _build_park() -> void:
	var far_height: float = street.profile_height(tuning.road_width) + tuning.curb_height
	var kinds: Array[StringName] = [&"tree_a", &"tree_b", &"tree_c"]
	var stands: Dictionary[StringName, Array] = {&"tree_a": [], &"tree_b": [], &"tree_c": []}
	for side: float in [-1.0, 1.0]:
		var edge: float = -tuning.sidewalk_width if side < 0.0 else tuning.road_width + tuning.sidewalk_width
		var lawn: float = tuning.curb_height if side < 0.0 else far_height
		# Two loose rows: one near the path, one well back.
		for row: Vector2 in [Vector2(1.6, 4.5), Vector2(6.5, tuning.lawn_width - 2.5)]:
			var distance: float = _random.randf_range(-4.0, 2.0)
			while distance < street.length + 6.0:
				var back: float = _random.randf_range(row.x, maxf(row.y, row.x + 0.5))
				var size: float = _random.randf_range(0.8, 1.25)
				var turned: Basis = Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * size)
				var kind: StringName = kinds[_random.randi() % kinds.size()]
				var ground: float = lawn + street.lawn_rise(back) - 0.2
				stands[kind].append(Transform3D(turned, _beside(distance, edge + side * back, ground)))
				distance += tuning.tree_spacing * _random.randf_range(0.6, 1.5)
		# The hedge along the back of the lawn, in three metre lengths.
		var behind: float = edge + side * (tuning.lawn_width - 1.0)
		var bank: float = lawn + street.lawn_rise(tuning.lawn_width - 1.0) - 0.15
		var along: float = -6.0
		while along < street.length + 6.0:
			var from: Vector3 = _beside(along, behind, bank)
			var run: Vector3 = (_beside(along + 3.0, behind, bank) - from) / 3.0
			var hedge: MeshInstance3D = Props.instance(&"hedge")
			add_child(hedge)
			hedge.global_transform = Transform3D(Basis(run, Vector3.UP, run.cross(Vector3.UP).normalized()), from)
			along += 3.0
	for kind: StringName in kinds:
		var trees: MultiMesh = MultiMesh.new()
		trees.transform_format = MultiMesh.TRANSFORM_3D
		trees.mesh = Props.mesh(kind)
		trees.instance_count = stands[kind].size()
		for index: int in stands[kind].size():
			trees.set_instance_transform(index, stands[kind][index])
		var shown: MultiMeshInstance3D = MultiMeshInstance3D.new()
		shown.multimesh = trees
		add_child(shown)
		shown.global_transform = Transform3D.IDENTITY
	# Benches at the back of the near sidewalk, looking at the road.
	var seat: float = tuning.bench_spacing * 0.5
	while seat < street.length - 2.0:
		var bench: MeshInstance3D = Props.instance(&"park_bench")
		add_child(bench)
		var turned: Basis = Basis(street.tangent_at(seat), Vector3.UP, street.road_dir_at(seat)).orthonormalized()
		bench.global_transform = Transform3D(turned, street.to_world(seat, -tuning.sidewalk_width - 0.5, tuning.curb_height - 0.03))
		seat += tuning.bench_spacing


## Daisies and tulips along the edge of each lawn, and tufts of longer
## grass where the mower does not reach, all modelled in Blender.
func _build_flowers() -> void:
	var petal_colors: Array[Color] = [
		Color(0.92, 0.9, 0.84), Color(0.9, 0.7, 0.12), Color(0.85, 0.35, 0.5),
		Color(0.75, 0.16, 0.12), Color(0.5, 0.38, 0.75),
	]
	var far_height: float = street.profile_height(tuning.road_width) + tuning.curb_height
	if tuning.flower_count > 0:
		for kind: StringName in [&"daisy", &"tulip"]:
			# A copy of the model whose petals take each flower's own colour.
			var bloom: Mesh = Props.mesh(kind).duplicate() as Mesh
			var petals: StandardMaterial3D = Props.material(kind, "petal")
			petals.albedo_color = Color.WHITE
			petals.vertex_color_use_as_albedo = true
			bloom.surface_set_material(Props.surface(bloom, "petal"), petals)
			# Stalk, leaves and petals nod in the wind.
			Sway.dress(bloom, Sway.Plant.FLOWER)
			var patch: MultiMesh = MultiMesh.new()
			patch.transform_format = MultiMesh.TRANSFORM_3D
			patch.use_colors = true
			patch.mesh = bloom
			patch.instance_count = tuning.flower_count
			for flower: int in tuning.flower_count:
				var near_side: bool = flower % 2 == 0
				var distance: float = _random.randf_range(0.5, street.length - 0.5)
				var back: float = _random.randf_range(0.1, 0.9)
				var offset: float = -tuning.sidewalk_width - back
				var ground: float = tuning.curb_height
				if not near_side:
					offset = tuning.road_width + tuning.sidewalk_width + back
					ground = far_height
				# The models stand 20 cm tall.
				var turn: Basis = Basis(Vector3.UP, _random.randf_range(0.0, TAU))
				turn = turn.scaled_local(Vector3.ONE * _random.randf_range(0.7, 1.5))
				patch.set_instance_transform(flower, Transform3D(turn, street.to_world(distance, offset, ground)))
				patch.set_instance_color(flower, petal_colors[_random.randi() % petal_colors.size()].srgb_to_linear())
			_show_patch(patch)
	if tuning.grass_tufts > 0:
		var tufts: MultiMesh = MultiMesh.new()
		tufts.transform_format = MultiMesh.TRANSFORM_3D
		tufts.mesh = Props.mesh(&"grass_tuft")
		tufts.instance_count = tuning.grass_tufts
		for tuft: int in tuning.grass_tufts:
			# Thickest along the edge of the sidewalk, thinning out up the lawn.
			var distance: float = _random.randf_range(0.0, street.length)
			var back: float = 0.02 + 1.6 * pow(_random.randf(), 2.2)
			var offset: float = -tuning.sidewalk_width - back
			var ground: float = tuning.curb_height
			if tuft % 4 == 0:
				offset = tuning.road_width + tuning.sidewalk_width + back
				ground = far_height
			var turn: Basis = Basis(Vector3.UP, _random.randf_range(0.0, TAU))
			turn = turn.scaled_local(Vector3.ONE * _random.randf_range(0.8, 1.9))
			tufts.set_instance_transform(tuft, Transform3D(turn, street.to_world(distance, offset, ground)))
		_show_patch(tufts)


func _show_patch(patch: MultiMesh) -> void:
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = patch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	instance.global_transform = Transform3D.IDENTITY
