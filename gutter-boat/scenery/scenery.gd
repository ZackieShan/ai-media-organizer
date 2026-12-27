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
## The narrowest road that gets a line down its middle, and how far the paint stands above the tar.
const ROAD_LINE_FROM: float = 5.0
const ROAD_LINE_PROUD: float = 0.004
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
		"city":
			_build_city()
		"country":
			_build_country()
		"mountain":
			_build_mountain()
		"roman":
			_build_roman()
		"backyard":
			_build_houses()
			for side: float in [-1.0, 1.0]:
				_build_garden_fence(side, 3.0)
		"woods", "desert":
			pass
		_:
			_build_houses()
	if tuning.stream_bed:
		Wilds.new(self, street, tuning).build()
	else:
		_build_flowers()
	_build_yard_things()
	_build_backdrop()
	_build_road_line()
	_build_dry_day()
	if tuning.far_traffic and tuning.car_gap_max > 0.0 and tuning.road_width >= ROAD_LINE_FROM and Props.has_generated(&"car_body"):
		var traffic: FarTraffic = FarTraffic.new()
		traffic.street = street
		traffic.tuning = tuning
		add_child(traffic)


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
	while distance < street.length + (0.0 if tuning.stream_bed else 45.0):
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
		if not tuning.lamps_lit or distance - tuning.lamp_spacing > street.length:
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
	var far_height: float = street.far_height()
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


## A board fence along the bottom of the gardens, this far back.
func _build_garden_fence(side: float, back: float) -> void:
	var edge: float = -tuning.sidewalk_width - back if side < 0.0 else tuning.road_width + tuning.sidewalk_width + back
	var height: float = (tuning.curb_height if side < 0.0 else street.far_height()) + street.lawn_rise(back, side) - 0.12
	var along: float = -6.0
	while along < street.length + 6.0:
		_stand_along(&"board_fence", along, 2.0, edge, height, side)
		along += 2.0


## Trees on the front lawns, and a basketball hoop by a driveway.
func _build_yard_things() -> void:
	if tuning.setting != "houses":
		return
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = 77
	if tuning.yard_trees:
		var kinds: Array[StringName] = [&"tree_a", &"tree_b", &"tree_c"]
		for side: float in [-1.0, 1.0]:
			var paved: Array[Vector2] = HouseRow.level_spots(tuning, street.length, side)
			var along: float = dice.randf_range(-3.0, 3.0)
			while along < street.length + 4.0:
				var clear: bool = true
				for strip: Vector2 in paved:
					clear = clear and absf(along - strip.x) > strip.y * 0.5 + 0.7
				if clear:
					_stand(kinds[dice.randi() % 3], along, side, dice.randf_range(1.5, 2.8), dice.randf_range(0.62, 0.95), dice.randf() * TAU, 0.2)
					along += tuning.tree_spacing * dice.randf_range(0.8, 1.4)
				else:
					along += 0.6
	if tuning.yard_hoop and Props.has_generated(&"basketball_hoop"):
		_stand(&"basketball_hoop", street.length * 0.36, 1.0, 0.7)


## Weeds that have come up along the joint between the gutter and the road, in runs with gaps between.
func _build_joint_weeds() -> void:
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = 19
	var kinds: Array[StringName] = [&"weed_a", &"weed_b", &"grass_tuft", &"dandelion"]
	var places: Dictionary[StringName, Array] = {}
	for kind: StringName in kinds:
		places[kind] = []
	var middle: float = 0.0
	for weed: int in tuning.joint_weeds:
		if weed % 9 == 0:
			middle = dice.randf_range(0.0, street.length)
		var distance: float = clampf(middle + dice.randfn(0.0, 0.32), 0.0, street.length)
		# Most in the road's joint. Some along the lawn's edge.
		var by_lawn: bool = weed % 5 == 0
		var offset: float = -0.01 if by_lawn else tuning.pan_width + dice.randfn(0.0, 0.012)
		var roll: float = dice.randf()
		var kind: StringName = kinds[0 if roll < 0.32 else (1 if roll < 0.6 else (2 if roll < 0.93 else 3))]
		var size: float = dice.randf_range(0.22, 0.6) if kind != &"grass_tuft" else dice.randf_range(0.25, 0.7)
		places[kind].append(Transform3D(
			Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3.ONE * size),
			street.to_world(distance, offset, street.profile_height(offset) - 0.004),
		))
	for kind: StringName in kinds:
		var stood: Array[Transform3D] = []
		stood.assign(places[kind])
		_stand_many(kind, stood)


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


## The dashed line down the middle of a road wide enough for two cars:
## strips of worn paint lying a hair above the tar.
func _build_road_line() -> void:
	if tuning.stream_bed or not tuning.road_line or tuning.road_width < ROAD_LINE_FROM:
		return
	var middle: float = (tuning.road_width + tuning.pan_width) * 0.5
	var height: float = street.profile_height(middle) + ROAD_LINE_PROUD
	var half: float = tuning.road_line_width * 0.5
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at: float = tuning.road_line_gap * 0.5
	while at + tuning.road_line_dash < street.length + Street.ROAD_BEYOND:
		# In short pieces, so that a dash bends with the road.
		var pieces: int = maxi(int(ceilf(tuning.road_line_dash / 0.5)), 1)
		for piece: int in pieces:
			var from: float = at + tuning.road_line_dash * float(piece) / float(pieces)
			var to: float = at + tuning.road_line_dash * float(piece + 1) / float(pieces)
			var corners: Array[Vector3] = [
				street.to_world(from, middle - half, height), street.to_world(to, middle - half, height),
				street.to_world(to, middle + half, height), street.to_world(from, middle + half, height),
			]
			for corner: int in [0, 2, 1, 0, 3, 2]:
				surface.set_normal(Vector3.UP)
				surface.add_vertex(to_local(corners[corner]))
		at += tuning.road_line_dash + tuning.road_line_gap
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.albedo_color = tuning.road_line_color
	paint.albedo_texture = Textures.map("granular_concrete/diff")
	paint.uv1_triplanar = true
	paint.uv1_world_triplanar = true
	paint.roughness = 0.8
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var line: MeshInstance3D = MeshInstance3D.new()
	line.mesh = surface.commit()
	line.material_override = paint
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)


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
		var paint: Material = Props.car_paint(&"car_body", WASHED_CAR_COLOR)
		car.set_surface_override_material(0, paint if paint != null else Props.tinted(&"car_body", WASHED_CAR_COLOR))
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
	var far_height: float = street.far_height()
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
	var far_height: float = street.far_height()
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


## Stands one thing beside the street and gives it back. `back` is how far
## behind the sidewalk its middle is, on the near side (-1) or the far side
## (1). Facing the road when `turn` is NAN (a model's front is its +Z),
## otherwise turned that far round, in radians.
func _stand(prop: StringName, distance: float, side: float, back: float, size: float = 1.0, turn: float = NAN, sink: float = 0.0) -> MeshInstance3D:
	var edge: float = -tuning.sidewalk_width if side < 0.0 else tuning.road_width + tuning.sidewalk_width
	var lawn: float = tuning.curb_height if side < 0.0 else street.far_height()
	var at: float = clampf(distance, 0.0, street.length)
	var rise: float = street.lawn_rise(maxf(back, 0.0), side) if back > 0.0 else 0.0
	var ground: Vector3 = _beside(distance, edge + side * back, lawn + rise - sink)
	var turned: Basis
	if is_nan(turn):
		var along: Vector3 = street.tangent_at(at) * -side
		turned = Basis(along, Vector3.UP, street.road_dir_at(at) * -side).orthonormalized()
	else:
		turned = Basis(Vector3.UP, turn)
	var made: MeshInstance3D = Props.instance(prop)
	add_child(made)
	made.global_transform = Transform3D(turned.scaled_local(Vector3.ONE * size), ground)
	return made


## Many of one model, drawn together.
func _stand_many(prop: StringName, places: Array[Transform3D]) -> void:
	if places.is_empty():
		return
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = Props.mesh(prop)
	many.instance_count = places.size()
	for index: int in places.size():
		many.set_instance_transform(index, places[index])
	var shown: MultiMeshInstance3D = MultiMeshInstance3D.new()
	shown.multimesh = many
	add_child(shown)
	shown.global_transform = Transform3D.IDENTITY


## Where a thing scattered on the lawn stands: turned any way round, and sunk a little.
func _strewn(distance: float, side: float, back: float, size: float, sink: float) -> Transform3D:
	var edge: float = -tuning.sidewalk_width if side < 0.0 else tuning.road_width + tuning.sidewalk_width
	var lawn: float = tuning.curb_height if side < 0.0 else street.far_height()
	var turned: Basis = Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * size)
	return Transform3D(turned, _beside(distance, edge + side * back, lawn + street.lawn_rise(back, side) - sink))


## A length of fence or rail after length, all the way down one side.
func _run_along(prop: StringName, side: float, back: float, sink: float = 0.0) -> void:
	var piece: float = maxf(Props.mesh(prop).get_aabb().size.x, 0.5)
	var edge: float = (-tuning.sidewalk_width if side < 0.0 else tuning.road_width + tuning.sidewalk_width) + side * back
	var lawn: float = tuning.curb_height if side < 0.0 else street.far_height()
	var along: float = -6.0
	while along < street.length + 6.0:
		var from: Vector3 = _beside(along, edge, lawn + street.lawn_rise(back, side) - sink)
		var to: Vector3 = _beside(along + piece, edge, lawn + street.lawn_rise(back, side) - sink)
		var run: Vector3 = (to - from).normalized()
		var made: MeshInstance3D = Props.instance(prop)
		add_child(made)
		# The model lies along its X with its middle at its pivot.
		made.global_transform = Transform3D(Basis(run, Vector3.UP, run.cross(Vector3.UP).normalized()), (from + to) * 0.5)
		along += piece


## A city street: brick buildings shoulder to shoulder at the back of the
## sidewalk, cars parked along the far curb, and parking meters.
func _build_city() -> void:
	var kinds: Array[StringName] = [&"city_a", &"city_b", &"city_c"]
	for side: float in [-1.0, 1.0]:
		var last: StringName = &""
		var along: float = -10.0
		while along < street.length + 10.0:
			var kind: StringName = kinds[_random.randi() % kinds.size()]
			if kind == last:
				kind = kinds[(kinds.find(kind) + 1) % kinds.size()]
			last = kind
			var box: Vector3 = Props.mesh(kind).get_aabb().size
			_stand(kind, along + box.x * 0.5, side, box.z * 0.5 - 0.7, 1.0, NAN, 0.1)
			# Now and then a gap between two buildings.
			along += box.x + (1.4 if _random.randf() < 0.2 else 0.02)
	# Parked cars, nose uphill, the way the far lane goes.
	var paints: Dictionary[Color, Material] = {}
	var slot: float = 3.0
	var parked_at: float = tuning.road_width - Car.WIDTH * 0.5 - 0.25
	while slot < street.length - 3.0:
		if _random.randf() < tuning.parked_share and Props.has_generated(&"car_body"):
			var color: Color = Car.COLORS[_random.randi() % Car.COLORS.size()]
			if not paints.has(color):
				var paint: Material = Props.car_paint(&"car_body", color)
				paints[color] = paint if paint != null else Props.tinted(&"car_body", color)
			var car: MeshInstance3D = Props.instance(&"car_body")
			car.set_surface_override_material(0, paints[color])
			add_child(car)
			var forward: Vector3 = -street.tangent_at(slot)
			var right: Vector3 = forward.cross(Vector3.UP).normalized()
			car.global_transform = Transform3D(
				Basis(right, right.cross(forward), -forward), street.to_world(slot, parked_at, street.profile_height(parked_at))
			)
			if Props.has_generated(&"parking_meter"):
				_stand(&"parking_meter", slot - 1.6, 1.0, -tuning.sidewalk_width + 0.45)
		slot += Car.LENGTH + _random.randf_range(1.2, 2.4)
	# Meters along the near curb too, though nobody parks in the water.
	var meter: float = 5.0
	while meter < street.length and Props.has_generated(&"parking_meter"):
		_stand(&"parking_meter", meter, -1.0, -tuning.sidewalk_width + 0.45)
		meter += 7.5


## A country lane: a rail fence down each side, trees, hay bales in the
## field, a mailbox or two, and a barn.
func _build_country() -> void:
	for side: float in [-1.0, 1.0]:
		_run_along(&"farm_fence", side, 1.4, 0.05)
		var trees: Dictionary[StringName, Array] = {&"tree_a": [], &"tree_b": [], &"tree_c": []}
		var along: float = _random.randf_range(-4.0, 6.0)
		while along < street.length + 6.0:
			var kind: StringName = [&"tree_a", &"tree_b", &"tree_c"][_random.randi() % 3]
			trees[kind].append(_strewn(along, side, _random.randf_range(3.5, tuning.lawn_width - 2.0), _random.randf_range(0.9, 1.4), 0.2))
			along += tuning.tree_spacing * _random.randf_range(1.2, 2.6)
		for kind: StringName in trees:
			var places: Array[Transform3D] = []
			places.assign(trees[kind])
			_stand_many(kind, places)
	var bales: Array[Transform3D] = []
	for bale: int in int(street.length * 0.1 * tuning.strewn_per_ten):
		bales.append(_strewn(_random.randf_range(0.0, street.length), 1.0, _random.randf_range(4.0, tuning.lawn_width - 1.0), _random.randf_range(0.9, 1.1), 0.05))
	_stand_many(&"hay_bale", bales)
	_stand(&"barn", street.length * 0.42, -1.0, 13.0, 1.0, NAN, 0.15)
	for share: float in [0.2, 0.7]:
		_stand(&"mailbox", street.length * share, -1.0, 0.6, 0.62)


## An old Roman town: shops and houses at the back of a narrow walk, a
## temple, narrow trees in the gaps, jars by the doors, and a street fountain
## running over where the curb pipe is.
func _build_roman() -> void:
	var kinds: Array[StringName] = [&"roman_shop", &"roman_house"]
	var temple_at: float = street.length * 0.4
	for side: float in [-1.0, 1.0]:
		var next: int = 0 if side < 0.0 else 1
		var along: float = -9.0
		while along < street.length + 9.0:
			var kind: StringName = kinds[next % kinds.size()]
			if side > 0.0 and along < temple_at and along + 8.0 > temple_at:
				kind = &"roman_temple"
			else:
				next += 1
			var box: Vector3 = Props.mesh(kind).get_aabb().size
			_stand(kind, along + box.x * 0.5, side, box.z * 0.5 - 0.45, 1.0, NAN, 0.08)
			for jar: int in _random.randi_range(0, 3):
				_stand(&"amphora", along + 0.5 + 0.5 * float(jar), side, -0.75, _random.randf_range(0.8, 1.05), _random.randf() * TAU)
			along += box.x + 0.05
			if _random.randf() < 0.45:
				# A pine drawn in tight stands in for a cypress.
				var cypress: MeshInstance3D = _stand(&"pine_tree", along + 0.9, side, 1.6, _random.randf_range(0.75, 1.0), _random.randf() * TAU, 0.9)
				cypress.scale *= Vector3(0.5, 1.0, 0.5)
				along += 1.8
	_stand(&"roman_fountain", tuning.pipe_distance, -1.0, -tuning.sidewalk_width + 0.62, 1.0, NAN, 0.02)


## A mountain road: pines close on both sides, boulders, a guard rail on
## the far side where the ground falls away, and one log cabin.
func _build_mountain() -> void:
	_run_along(&"guard_rail", 1.0, 0.35)
	var pines: Array[Transform3D] = []
	var boulders: Array[Transform3D] = []
	var cabin_at: float = street.length * 0.55
	for side: float in [-1.0, 1.0]:
		for row: Vector2 in [Vector2(2.2, 5.0), Vector2(6.0, 10.0), Vector2(10.0, tuning.lawn_width)]:
			var along: float = _random.randf_range(-6.0, 0.0)
			while along < street.length + 6.0:
				var back: float = _random.randf_range(row.x, maxf(row.y, row.x + 0.5))
				# A clearing for the cabin.
				if not (side < 0.0 and absf(along - cabin_at) < 6.5 and back < 14.0):
					pines.append(_strewn(along, side, back, _random.randf_range(0.75, 1.35), 0.25))
				along += tuning.tree_spacing * _random.randf_range(0.45, 1.0)
		for rock: int in int(street.length * 0.1 * tuning.strewn_per_ten):
			boulders.append(_strewn(_random.randf_range(0.0, street.length), side, _random.randf_range(0.9, 7.0), _random.randf_range(0.5, 1.6), 0.18))
	_stand_many(&"pine_tree", pines)
	_stand_many(&"boulder", boulders)
	# Dug into the slope, so that its porch is at the ground and its back wall is in the hill.
	var depth: float = Props.mesh(&"log_cabin").get_aabb().size.z
	_stand(&"log_cabin", cabin_at, -1.0, 7.5, 1.0, NAN, 0.15 + maxf(tuning.lawn_slope_near, 0.0) * depth * 0.5)


## A park: trees on wide lawns, some of them leaning out over the gutter,
## a clipped hedge along the back, and a bench every so often.
func _build_park() -> void:
	var far_height: float = street.far_height()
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
## grass where the mower does not reach.
func _build_flowers() -> void:
	var petal_colors: Array[Color] = [
		Color(0.92, 0.9, 0.84), Color(0.9, 0.7, 0.12), Color(0.85, 0.35, 0.5),
		Color(0.75, 0.16, 0.12), Color(0.5, 0.38, 0.75),
	]
	if tuning.joint_weeds > 0:
		_build_joint_weeds()
	var far_height: float = street.far_height()
	# Nothing grows through a driveway.
	var paved: Dictionary[float, Array] = {}
	for side: float in [-1.0, 1.0]:
		paved[side] = HouseRow.paving(tuning, street.length, side) if HouseRow.has_walks(tuning) else []
	if tuning.flower_count > 0:
		for kind: StringName in [&"daisy", &"tulip"]:
			# A copy of the model whose petals take each flower's own colour.
			var bloom: Mesh = Props.crowd(kind, "petal")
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
				if _is_paved(paved[-1.0 if near_side else 1.0], distance):
					turn = turn.scaled(Vector3.ONE * 0.001)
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
			if _is_paved(paved[1.0 if tuft % 4 == 0 else -1.0], distance):
				turn = turn.scaled(Vector3.ONE * 0.001)
			tufts.set_instance_transform(tuft, Transform3D(turn, street.to_world(distance, offset, ground)))
		_show_patch(tufts)


func _is_paved(strips: Array, distance: float) -> bool:
	for strip: Vector2 in strips:
		if absf(distance - strip.x) < strip.y * 0.5 + 0.04:
			return true
	return false


func _show_patch(patch: MultiMesh) -> void:
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = patch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	instance.global_transform = Transform3D.IDENTITY
