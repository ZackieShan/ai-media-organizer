class_name PhotoSurface
extends RefCounted
## Dresses the surfaces of the models made in Blender in photographs: bark
## on the trees, tiles on the roofs, painted boards on the houses and the
## fence. The model keeps its own colour and takes the photograph's detail
## (see photo_surface.gdshaderinc). Which photograph goes on which surface
## is the table below.

const ONE_SIDED: Shader = preload("res://scenery/photo_surface.gdshader")
const TWO_SIDED: Shader = preload("res://scenery/photo_surface_two_sided.gdshader")

## What each surface is dressed in. The key is the start of the model's
## name, a slash, and the surface's name. The longest key that fits wins.
## "photo" is a folder in art/textures, "size" how many metres one copy of
## it covers across and up, "mean" how bright the photograph is on the
## whole, "hollow" how dark its picture of the hollows is on the whole,
## "relief" how deep its bumps look, "hue" how much of its own colour
## shows, "depth" how strongly it shows at all, "rounded" whether the thing
## is round and "on_its_side" whether the photograph is turned a quarter
## turn. "on_model" measures the photograph out on the model and not in
## the world, and "shift" slides it, in metres across and up.
##
## The houses' front and back walls have boards modelled on them, 0.16 m
## apart. The photograph has nine boards to a copy, so a copy 1.44 m high
## and slid to suit puts the gaps it shows under the modelled laps.
const DRESS: Dictionary[String, Dictionary] = {
	"tree/bark": {
		"photo": "bark_brown_02", "size": Vector2(0.8, 1.1), "mean": 0.101, "hollow": 0.59, "relief": 1.6, "hue": 0.45, "rounded": true,
	},
	"house/roof": {"photo": "grey_roof_01", "size": Vector2(3.2, 3.2), "mean": 0.101, "hollow": 0.9, "relief": 1.2, "hue": 0.5},
	"house/paint": {
		"photo": "brown_planks_05", "size": Vector2(1.44, 1.44), "mean": 0.304, "hollow": 0.54, "relief": 0.1, "hue": 0.15,
		"on_model": true, "shift": Vector2(0.0, 0.115),
	},
	"house_c/paint": {
		"photo": "brown_planks_05", "size": Vector2(1.44, 1.44), "mean": 0.304, "hollow": 0.54, "relief": 0.1, "hue": 0.15,
		"on_model": true, "shift": Vector2(0.0, 0.015),
	},
	"house/stone": {"photo": "concrete_wall_007", "size": Vector2(1.2, 1.2), "mean": 0.226, "hollow": 0.96, "relief": 0.8, "hue": 0.4},
	"board_fence/wood": {
		"photo": "brown_planks_05", "size": Vector2(1.1, 1.1), "mean": 0.304, "hollow": 0.54, "relief": 0.7, "hue": 0.3,
		"depth": 0.8, "on_its_side": true,
	},
	"brick_wall/brick": {
		"photo": "granular_concrete", "size": Vector2(0.45, 0.45), "mean": 0.136, "hollow": 0.56, "relief": 0.6, "hue": 0.2, "depth": 0.7,
	},
}


## The photographed material for one surface of a model, made from the
## material it was given in Blender, or null if that surface is not dressed.
static func dressed(prop: StringName, from: Material) -> ShaderMaterial:
	var plain: StandardMaterial3D = from as StandardMaterial3D
	if plain == null:
		return null
	var how: Dictionary = {}
	var fits: int = 0
	for key: String in DRESS:
		var parts: PackedStringArray = key.split("/")
		if String(prop).begins_with(parts[0]) and plain.resource_name == parts[1] and key.length() > fits:
			how = DRESS[key]
			fits = key.length()
	if how.is_empty():
		return null
	var made: ShaderMaterial = ShaderMaterial.new()
	made.resource_name = plain.resource_name
	made.shader = TWO_SIDED if plain.cull_mode == BaseMaterial3D.CULL_DISABLED else ONE_SIDED
	made.set_shader_parameter("tint", plain.albedo_color)
	made.set_shader_parameter("roughness", plain.roughness)
	Textures.give(made, "grain", how["photo"])
	made.set_shader_parameter("grain_size", how["size"])
	made.set_shader_parameter("grain_shift", how.get("shift", Vector2.ZERO))
	made.set_shader_parameter("on_model", 1.0 if how.get("on_model", false) else 0.0)
	made.set_shader_parameter("grain_mean", how["mean"])
	made.set_shader_parameter("grain_hollow", how["hollow"])
	made.set_shader_parameter("grain_relief", how["relief"])
	made.set_shader_parameter("grain_hue", how["hue"])
	made.set_shader_parameter("grain_depth", how.get("depth", 1.0))
	made.set_shader_parameter("rounded", 1.0 if how.get("rounded", false) else 0.0)
	made.set_shader_parameter("on_its_side", 1.0 if how.get("on_its_side", false) else 0.0)
	return made
