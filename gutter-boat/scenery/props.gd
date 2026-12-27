class_name Props
extends RefCounted
## The models made in Blender (art/blender/build_props.py, written out to
## art/models/props), fetched by name. Each is one mesh at real size. Its
## surfaces are named after their materials, so a script can repaint one,
## "paint" on a car or "petal" on a flower, without knowing the mesh.
## Bark, roofs and boarded walls are dressed in photographs as each model
## is first fetched (see PhotoSurface).

const FOLDER: String = "res://art/models/props/"
## Models made from a description by a model generator (see
## art/models/tripo/README.md), each fitted in Blender to the size, pivot
## and facing of the one it stands in for. Where there is one with a
## prop's name it is used in place of the Blender one.
const GENERATED: String = "res://art/models/tripo/"
## Plants, rocks and logs scanned from real ones (see art/models/wild/README.md).
const SCANNED: String = "res://art/models/wild/"
const SCANNED_LEAVES: Array[String] = ["fern_a", "fern_b", "weed_a", "weed_b", "nettle", "dandelion", "sprig", "bush_a", "bush_b"]

## False to show only the models built in Blender (Tuning.generated_models).
## Read as each model is first fetched, so set it before anything is drawn.
static var use_generated: bool = true

## The models that grow, and so move in the wind (see Sway).
const SWAYS: Dictionary[StringName, Sway.Plant] = {
	&"tree_a": Sway.Plant.TREE, &"tree_b": Sway.Plant.TREE, &"tree_c": Sway.Plant.TREE,
	&"hedge": Sway.Plant.HEDGE, &"grass_tuft": Sway.Plant.GRASS,
	&"fern_a": Sway.Plant.GRASS, &"fern_b": Sway.Plant.GRASS, &"sprig": Sway.Plant.GRASS,
	&"nettle": Sway.Plant.GRASS, &"bush_a": Sway.Plant.HEDGE, &"bush_b": Sway.Plant.HEDGE,
}

static var _meshes: Dictionary[StringName, Mesh] = {}


## The mesh of the prop called [param prop]. Shared: do not change it.
static func mesh(prop: StringName) -> Mesh:
	if not _meshes.has(prop):
		var scene: PackedScene = load(_path(prop)) as PackedScene
		var root: Node = scene.instantiate()
		var found: MeshInstance3D = _first_mesh(root)
		_meshes[prop] = found.mesh
		root.free()
		var shared: Mesh = _meshes[prop]
		for index: int in shared.get_surface_count():
			var dressed: ShaderMaterial = PhotoSurface.dressed(prop, shared.surface_get_material(index))
			if dressed != null:
				shared.surface_set_material(index, dressed)
			# Leaves cut out of a picture have hard edges, which are quicker to draw and sort than soft ones.
			var plain: StandardMaterial3D = shared.surface_get_material(index) as StandardMaterial3D
			if plain != null and plain.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and String(prop) in SCANNED_LEAVES:
				plain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				plain.alpha_scissor_threshold = 0.4
		# Trees, hedges and grass move in the wind: leaves, boughs and all.
		if SWAYS.has(prop):
			var plant: Sway.Plant = SWAYS[prop]
			var height: float = shared.get_aabb().end.y
			for index: int in shared.get_surface_count():
				var given: Material = shared.surface_get_material(index)
				if given is ShaderMaterial:
					Sway.join(given as ShaderMaterial, plant, height)
				else:
					shared.surface_set_material(index, Sway.swaying(given, plant, height))
	return _meshes[prop]


## True if there is a generated model called [param prop], and they are in use.
static func has_generated(prop: StringName) -> bool:
	return use_generated and ResourceLoader.exists(GENERATED + String(prop) + ".glb")


static func _path(prop: StringName) -> String:
	if ResourceLoader.exists(SCANNED + String(prop) + ".gltf"):
		return SCANNED + String(prop) + ".gltf"
	return (GENERATED if has_generated(prop) else FOLDER) + String(prop) + ".glb"


## A new node showing the prop called [param prop].
static func instance(prop: StringName) -> MeshInstance3D:
	var made: MeshInstance3D = MeshInstance3D.new()
	made.mesh = mesh(prop)
	return made


## Which surface of [param of] is made of the material called [param surface], or -1.
static func surface(of: Mesh, surface_name: String) -> int:
	for index: int in of.get_surface_count():
		var material: Material = of.surface_get_material(index)
		if material != null and material.resource_name == surface_name:
			return index
	return -1


## Shows [param material] on one named surface of this node only.
static func paint(on: MeshInstance3D, surface_name: String, material: Material) -> void:
	var index: int = surface(on.mesh, surface_name)
	if index >= 0:
		on.set_surface_override_material(index, material)


## A copy of the material a named surface was given in Blender, to recolour.
## For a surface dressed in a photograph, use [method painted].
static func material(prop: StringName, surface_name: String) -> StandardMaterial3D:
	var of: Mesh = mesh(prop)
	var index: int = surface(of, surface_name)
	if index < 0 or not of.surface_get_material(index) is StandardMaterial3D:
		return StandardMaterial3D.new()
	return of.surface_get_material(index).duplicate() as StandardMaterial3D


## A copy of a named surface's material in another colour, whether or not
## the surface is dressed in a photograph.
static func painted(prop: StringName, surface_name: String, color: Color) -> Material:
	var of: Mesh = mesh(prop)
	var index: int = surface(of, surface_name)
	if index < 0:
		return StandardMaterial3D.new()
	var copy: Material = of.surface_get_material(index).duplicate() as Material
	var photographed: ShaderMaterial = copy as ShaderMaterial
	if photographed != null:
		photographed.set_shader_parameter("tint", color)
	else:
		(copy as StandardMaterial3D).albedo_color = color
	return copy


## A copy of the mesh of [param prop] for a crowd of them (a MultiMesh) to
## share, whose surface called [param surface_name], or whose one picture,
## takes the colour each of the crowd is given.
static func crowd(prop: StringName, surface_name: String) -> Mesh:
	var made: Mesh = mesh(prop).duplicate() as Mesh
	var index: int = 0 if has_generated(prop) else maxi(surface(made, surface_name), 0)
	var look: StandardMaterial3D = made.surface_get_material(index) as StandardMaterial3D
	if look != null:
		look = look.duplicate() as StandardMaterial3D
		if look.albedo_texture == null:
			look.albedo_color = Color.WHITE
		look.vertex_color_use_as_albedo = true
		made.surface_set_material(index, look)
	return made


## A copy of a generated model's one material with its picture tinted
## [param color]. A generated model has its paint baked into its picture,
## so there is no "paint" surface to recolour: white or pale grey paint
## in the picture takes the tint, and black tyres and dark glass stay dark.
static func tinted(prop: StringName, color: Color) -> StandardMaterial3D:
	var copy: StandardMaterial3D = mesh(prop).surface_get_material(0).duplicate() as StandardMaterial3D
	copy.albedo_color = color
	return copy


## The paint of a one-piece generated car: its own picture with the
## bodywork in a colour of your choosing (the shader parameter "paint"),
## hubcaps and bumpers in bright metal, and the rest left alone. Null when
## the car has no paint map.
static func car_paint(prop: StringName, color: Color) -> ShaderMaterial:
	var map: String = "%s/%s_paint.png" % [GENERATED, prop]
	var from: StandardMaterial3D = mesh(prop).surface_get_material(0) as StandardMaterial3D
	if from == null or not ResourceLoader.exists(map):
		return null
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = preload("res://scenery/car_paint.gdshader")
	look.set_shader_parameter(&"picture", from.albedo_texture)
	look.set_shader_parameter(&"bumps", from.normal_texture)
	look.set_shader_parameter(&"rough_metal", from.roughness_texture)
	look.set_shader_parameter(&"parts", load(map))
	look.set_shader_parameter(&"paint", color)
	return look


static func _first_mesh(node: Node) -> MeshInstance3D:
	var here: MeshInstance3D = node as MeshInstance3D
	if here != null:
		return here
	for child: Node in node.get_children():
		var found: MeshInstance3D = _first_mesh(child)
		if found != null:
			return found
	return null
