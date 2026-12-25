class_name Scenery
extends Node3D
## The neighbourhood around the gutter: painted houses, flowers and long
## grass along the lawns, and streetlamps. The lamps are off by day. The
## models come from Blender (see Props). Nothing here touches the water
## or the boats.

@export var tuning: Tuning
@export var street: Street

var _lamps: Array[SpotLight3D] = []
var _bulbs: Array[StandardMaterial3D] = []
var _flicker: float = 1.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_random.seed = 21
	_build_lamps()
	_build_houses()
	_build_flowers()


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
	var kinds: Array[StringName] = [&"house_a", &"house_b", &"house_c"]
	var widths: Array[float] = [7.7, 6.7, 8.6]
	var paints: Dictionary[Color, StandardMaterial3D] = {}
	var dark: StandardMaterial3D = Props.material(&"house_a", "glass")
	dark.albedo_color = tuning.window_color
	var lit: StandardMaterial3D = Props.material(&"house_a", "glass_lit")
	lit.albedo_color = tuning.window_lit_color
	lit.emission = tuning.window_lit_color
	var near_edge: float = -tuning.sidewalk_width - tuning.house_setback
	var far_edge: float = tuning.road_width + tuning.sidewalk_width + tuning.house_setback
	var far_height: float = street.profile_height(tuning.road_width) + tuning.curb_height
	for side: float in [-1.0, 1.0]:
		var distance: float = _random.randf_range(-2.0, 1.0)
		while distance < street.length + 6.0:
			var kind: int = _random.randi() % kinds.size()
			var edge: float = near_edge if side < 0.0 else far_edge
			var lawn: float = tuning.curb_height if side < 0.0 else far_height
			var middle: float = distance + widths[kind] * 0.5
			var at: float = clampf(middle, 0.0, street.length)
			var ground: Vector3 = street.to_world(at, edge + side * 3.0, lawn - 0.05)
			ground -= street.tangent_at(at) * (at - middle)
			# The front door looks at the street, whichever side it is on.
			var along: Vector3 = street.tangent_at(at) * -side
			var front: Vector3 = street.road_dir_at(at) * -side
			var house: MeshInstance3D = Props.instance(kinds[kind])
			var color: Color = tuning.house_colors[_random.randi() % tuning.house_colors.size()]
			if not paints.has(color):
				paints[color] = Props.material(kinds[kind], "paint")
				paints[color].albedo_color = color
			Props.paint(house, "paint", paints[color])
			Props.paint(house, "glass", dark)
			Props.paint(house, "glass_lit", lit if _random.randf() < tuning.window_lit_share else dark)
			add_child(house)
			var size: float = _random.randf_range(0.92, 1.08)
			house.global_transform = Transform3D(Basis(along, Vector3.UP, front).orthonormalized().scaled_local(Vector3.ONE * size), ground)
			distance += widths[kind] * size + _random.randf_range(1.5, 4.0)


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
