class_name Sway
extends RefCounted
## Makes growing things move in the wind: the leaves and boughs of the
## trees, the hedge, the grass and the flowers. Each gets a material whose
## vertex shader (scenery/sway.gdshaderinc) leans and shivers it, and
## [method blow] hands every one of them the wind that is blowing in the
## street right now, so they all move to the same gusts as the boats, the
## rain and the leaves on the water.

enum Plant { TREE, HEDGE, GRASS, FLOWER }

const ONE_SIDED: Shader = preload("res://scenery/foliage.gdshader")
const TWO_SIDED: Shader = preload("res://scenery/foliage_two_sided.gdshader")
const PICTURED: Shader = preload("res://scenery/foliage_pictured.gdshader")
const CUT: Shader = preload("res://scenery/foliage_cut.gdshader")
const LEAFY: Shader = preload("res://scenery/foliage_clump.gdshader")
const SPRIG: Texture2D = preload("res://art/textures/leaf_clump.png")
const PLANT: StringName = &"sway_plant"

## Every material that sways, held loosely so that a street that has been
## taken down lets go of its own.
static var _moving: Array[WeakRef] = []
static var _clock: float = 0.0
static var _beat: float = 0.0


## A material that looks like [param from] and moves as a [param plant]
## [param height] metres tall does. Anything but a plain material comes
## back as it was.
static func swaying(from: Material, plant: Plant, height: float) -> Material:
	var plain: StandardMaterial3D = from as StandardMaterial3D
	if plain == null:
		return from
	var made: ShaderMaterial = ShaderMaterial.new()
	made.resource_name = plain.resource_name
	if plain.resource_name == "sprigs":
		made.shader = LEAFY
		made.set_shader_parameter(&"sprig", SPRIG)
		made.set_shader_parameter(&"tint", plain.albedo_color)
		join(made, plant, height)
		return made
	if plain.albedo_texture != null:
		made.shader = PICTURED if plain.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED else CUT
		made.set_shader_parameter(&"picture", plain.albedo_texture)
		made.set_shader_parameter(&"bumps", plain.normal_texture)
		made.set_shader_parameter(&"tint", plain.albedo_color)
		made.set_shader_parameter(&"painted", 1.0 if plain.vertex_color_use_as_albedo else 0.0)
		join(made, plant, height)
		return made
	made.shader = TWO_SIDED if plain.cull_mode == BaseMaterial3D.CULL_DISABLED else ONE_SIDED
	made.set_shader_parameter(&"tint", plain.albedo_color)
	made.set_shader_parameter(&"roughness", plain.roughness)
	made.set_shader_parameter(&"painted", 1.0 if plain.vertex_color_use_as_albedo else 0.0)
	made.set_shader_parameter(&"painted_for_screen", 1.0 if plain.vertex_color_is_srgb else 0.0)
	join(made, plant, height)
	return made


## Has a material that already includes the sway (a tree's bark) move as a plant does.
static func join(material: ShaderMaterial, plant: Plant, height: float) -> void:
	material.set_meta(PLANT, plant)
	material.set_shader_parameter(&"sway_height", maxf(height, 0.01))
	# A hedge is long: the wind runs along it. The rest move as one.
	material.set_shader_parameter(&"sway_wide", 1.0 if plant == Plant.HEDGE else 0.0)
	_moving.append(weakref(material))


## Gives every one of [param of]'s plain surfaces the sway of a plant. Call it on a mesh of your own.
static func dress(of: Mesh, plant: Plant) -> void:
	var height: float = of.get_aabb().end.y
	for index: int in of.get_surface_count():
		of.surface_set_material(index, swaying(of.surface_get_material(index), plant, height))


## Tells everything that sways what the wind is doing: the wind that blows
## all the time, the gust passing (its wind at the peak, the middle of its
## front and how long it is from front to back; a zero peak for none), and
## how hard it is blowing where the camera looks, which sets how fast the
## leaves shiver.
static func blow(tuning: Tuning, steady: Vector3, peak: Vector3, front: Vector3, spread: float, here: float, delta: float) -> void:
	_clock += delta
	_beat += delta * (tuning.sway_shiver_rate + here * tuning.sway_shiver_quicken)
	for index: int in range(_moving.size() - 1, -1, -1):
		var material: ShaderMaterial = _moving[index].get_ref() as ShaderMaterial
		if material == null:
			_moving.remove_at(index)
			continue
		material.set_shader_parameter(&"sway_steady", steady)
		material.set_shader_parameter(&"sway_peak", peak)
		material.set_shader_parameter(&"sway_front", front)
		material.set_shader_parameter(&"sway_spread", spread)
		material.set_shader_parameter(&"sway_clock", _clock)
		material.set_shader_parameter(&"sway_beat", _beat)
		var lean: float = 0.0
		var rate: float = 1.0
		var shiver: float = 0.0
		match material.get_meta(PLANT, Plant.TREE) as Plant:
			Plant.TREE:
				lean = tuning.sway_tree_lean
				rate = tuning.sway_tree_rate
				shiver = tuning.sway_tree_shiver
			Plant.HEDGE:
				lean = tuning.sway_hedge_lean
				rate = tuning.sway_hedge_rate
				shiver = tuning.sway_hedge_shiver
			Plant.GRASS:
				lean = tuning.sway_grass_lean
				rate = tuning.sway_grass_rate
				shiver = tuning.sway_grass_shiver
			Plant.FLOWER:
				lean = tuning.sway_flower_lean
				rate = tuning.sway_flower_rate
				shiver = tuning.sway_flower_shiver
		material.set_shader_parameter(&"sway_lean", lean)
		material.set_shader_parameter(&"sway_rate", rate)
		material.set_shader_parameter(&"sway_shiver", shiver)


## How many materials are swaying, for the checks.
static func count() -> int:
	return _moving.size()
