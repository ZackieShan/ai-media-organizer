class_name Textures
extends RefCounted
## The photographed surfaces in art/textures, fetched by name. Each is a
## folder of three pictures that repeat without a join: "diff" is the
## colour, "nor" the bumps, and "arm" has how shaded the hollows are in its
## red, how rough the surface is in its green and how much it is metal in
## its blue. All are from Poly Haven and in the public domain (see
## art/textures/LICENCE.md).

const FOLDER: String = "res://art/textures/"


## One picture: [param of] is the folder and the kind, "asphalt_floor/diff".
static func map(of: String) -> Texture2D:
	var parts: PackedStringArray = of.split("/")
	return load("%s%s/%s_%s.jpg" % [FOLDER, parts[0], parts[0], parts[1]]) as Texture2D


## Puts the three pictures of [param surface] on a shader material, under
## the names [param prefix]_map, [param prefix]_normal and [param prefix]_arm.
static func give(material: ShaderMaterial, prefix: String, surface: String) -> void:
	material.set_shader_parameter(prefix + "_map", map(surface + "/diff"))
	material.set_shader_parameter(prefix + "_normal", map(surface + "/nor"))
	material.set_shader_parameter(prefix + "_arm", map(surface + "/arm"))
