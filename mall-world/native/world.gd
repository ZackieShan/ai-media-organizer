class_name World
extends Node3D
## The place itself: everything blender/build_mall.py made (assets/mall.glb, the light maps, world.json),
## put together and lit.
##
## Light comes from three places. What Cycles baked (direct and bounced light from every lamp) is the base:
## walls and floors take it through the engine's own lightmap path, props carry it in their vertex colours.
## On top of that the engine adds what a bake cannot hold: reflections (probes that fit each room, and
## screen-space ones), contact occlusion, haze lit by the lamps, glow, and real lamps and a real sun for
## the things that move.

const L_STATIC := 1          # lightmapped surfaces, lamps, glass: drawn into the reflection probes
const L_PROPS := 2           # props with baked vertex light: drawn into the probes
const L_DYN := 4             # people, doors, whatever moves: lit by lamps and probes
const L_SUN := 8             # out of doors: the sun lights these and they shade each other
const L_FX := 32             # signs, doorways: seen, but kept out of the reflection probes
const L_FACE := 64           # the two adults in the office: a light of their own
const L_MIRROR := 1 << 19    # no object: the mirror camera has it set, so shaders know not to draw below the water
const SEEN := 0xFFFFF & ~L_MIRROR

const EMIT_GAIN := { "light_panel": 0.42, "light_cool": 0.42, "light_green": 0.45, "light_warm": 0.45, "light_dim": 0.6, "light_strip": 0.5,
	"daylight": 0.3, "daylight_soft": 0.42, "heat_lamp": 0.3, "movie": 0.25, "board": 0.8, "exit_glow": 0.5, "vend_glow": 0.5, "hotel_top": 0.6,
	"trolley_window": 0.9 }

class Zone:
	var name := ""
	var def := {}
	var group: Node3D
	var meshes: Array[MeshInstance3D] = []
	var parts := {}
	var people := []
	var probe: ReflectionProbe
	var lamps: Node3D
	var models := {}                # photographed furniture standing in the zone: "name" or "name#2" -> Node3D
	var outdoors := false
	var dynamic := false

var data := {}
var lm_range := 4.0
var zones := {}
var extras := {}
var emit := {}                     # material name -> Array of ShaderMaterial
var emit_base := {}                # material -> its colour as built
var screens: Array[ShaderMaterial] = []
var signs := []
var probes := {}                   # probe name -> ReflectionProbe
var sun_dir := Vector3.UP
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var wave_mat: ShaderMaterial
var sky_pano: Texture2D
var sky_turn := 0.0
const SKY_SUN_U := 0.595          # where the sun is in assets/sky.hdr, as a fraction of the way across it
var ocean: ShaderMaterial
var waters: Array[ShaderMaterial] = []
var mirror_sheets: Array[MeshInstance3D] = []
var lights := {}
var room_mats: Array[ShaderMaterial] = []          # the lift's surfaces: they take the light of the room the lift is in

var _lightmap: RID
var _lightmap_inst: RID
var _lightmap_tex: Texture2DArray
var _shaders := {}
var _mats := {}
var _refresh: Array[ReflectionProbe] = []
var _flip := false

## Switches for testing without a graphics card (set before load_all): nolamps, noprobes, nofog, nossr, nossil, nossao, nodetail
static var lite := {}
const CLAY := Color(0.735, 0.735, 0.735)       # half-grey, as a display colour


# ------------------------------------------------------------------------------------------ loading
func load_all(on_progress: Callable) -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world.json"))
	lm_range = data.lmRange
	if FileAccess.file_exists("res://assets/lights.json"):
		lights = JSON.parse_string(FileAccess.get_file_as_string("res://assets/lights.json"))
	sun_dir = Vector3(data.sun[0], data.sun[1], data.sun[2]).normalized()
	sky_pano = load("res://assets/sky.hdr")
	sky_turn = (SKY_SUN_U - 0.5) * TAU - atan2(sun_dir.x, -sun_dir.z)
	var sea: Dictionary = data.shore.sea
	var fo: Dictionary = data.mall.fountain
	RenderingServer.global_shader_parameter_set("shore", Vector4(sea.z0, sea.level, sea.a, sea.b))
	RenderingServer.global_shader_parameter_set("pool", Vector4(fo.p[0], fo.p[2], fo.r, fo.y))
	RenderingServer.global_shader_parameter_set("mirror_y", -1000.0)

	# the model and the light maps load side by side
	var atlases: Array = data.atlases
	var paths := ["res://assets/mall.glb"]
	for a in atlases:
		paths.append("res://assets/lightmap_%s.webp" % a)
	for p in paths:
		ResourceLoader.load_threaded_request(p)
	var total := float(paths.size() + atlases.size() + 3)
	var done_n := 0
	while true:
		done_n = 0
		var frac := 0.0
		for p in paths:
			var pr := []
			var st := ResourceLoader.load_threaded_get_status(p, pr)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				done_n += 1
				frac += 1.0
			elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				frac += pr[0]
			else:
				push_error("could not load " + p)
				done_n += 1
		on_progress.call(frac / total)
		if done_n == paths.size():
			break
		await get_tree().process_frame

	# light maps: 8-bit sRGB pictures of light / lm_range -> one linear float texture array the engine can use as it is
	var images: Array[Image] = []
	images.resize(atlases.size())
	var tasks := []
	for i in atlases.size():
		var tex: Texture2D = ResourceLoader.load_threaded_get(paths[i + 1])
		var img := tex.get_image()
		images[i] = img
		tasks.append(WorkerThreadPool.add_task(_decode_lightmap.bind(img)))
	for i in tasks.size():
		while not WorkerThreadPool.is_task_completed(tasks[i]):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(tasks[i])
		on_progress.call((paths.size() + i + 1) / total)
	_lightmap_tex = Texture2DArray.new()
	_lightmap_tex.create_from_images(images)
	images.clear()
	_lightmap = RenderingServer.lightmap_create()
	RenderingServer.lightmap_set_textures(_lightmap, _lightmap_tex.get_rid(), false)
	# the baked light belongs to every room, wherever it is: without bounds the engine drops it when the origin is out of sight
	RenderingServer.lightmap_set_probe_bounds(_lightmap, AABB(Vector3(-4000, -400, -4000), Vector3(8000, 1200, 8000)))
	_lightmap_inst = RenderingServer.instance_create2(_lightmap, get_world_3d().scenario)
	RenderingServer.instance_set_ignore_culling(_lightmap_inst, true)
	RenderingServer.lightmaps_set_bicubic_filter(true)
	await get_tree().process_frame

	var scene: PackedScene = ResourceLoader.load_threaded_get(paths[0])
	var root := scene.instantiate()
	_build_sky()
	for zname in data.zones:
		_build_zone(zname, data.zones[zname], root, atlases)
	on_progress.call((total - 2.0) / total)
	await get_tree().process_frame
	# whatever is left are free-standing objects (doors, the lift's doors)
	for node in root.get_children():
		node.owner = null
		root.remove_child(node)
		extras[String(node.name)] = node
	root.free()
	if not lite.has("noprobes"):
		_build_probes()
	if not lite.has("nolamps"):
		_build_lamps()
	on_progress.call(1.0)


func _decode_lightmap(img: Image) -> void:
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBAH)
	img.srgb_to_linear()
	img.adjust_bcs(lm_range, 1.0, 1.0)


func _exit_tree() -> void:
	if _lightmap_inst.is_valid():
		RenderingServer.free_rid(_lightmap_inst)
	if _lightmap.is_valid():
		RenderingServer.free_rid(_lightmap)


# -------------------------------------------------------------------------------------------- zones
func _build_zone(zname: String, def: Dictionary, root: Node, atlases: Array) -> void:
	var z := Zone.new()
	z.name = zname
	z.def = def
	z.group = Node3D.new()
	z.group.name = zname
	z.outdoors = def.cluster == "shore"
	z.dynamic = zname == "lift"          # the lift travels: its bake holds its own lamp, and the room it is in adds to that
	add_child(z.group)
	var slice := atlases.find(def.atlas)
	# --lite=only_upper (or only_mall+lift): a test run short of memory builds just those parts of the dream
	var skip := false
	for key in lite:
		if String(key).begins_with("only_"):
			skip = not (String(def.cluster) in String(key).substr(5).split("+"))
	for part in def.parts:
		var node := root.get_node_or_null("%s__%s" % [zname, part]) as MeshInstance3D
		if node == null:
			push_warning("missing %s %s" % [zname, part])
			continue
		node.owner = null
		root.remove_child(node)
		if skip:
			node.free()
			continue
		z.group.add_child(node)
		z.parts[part] = node
		z.meshes.append(node)
		_dress(node, part, z, slice)
	if not skip:
		_place_models(z, def.get("models", []))
	z.group.visible = false
	zones[zname] = z


## Photographed furniture (Poly Haven; see blender/lib.py scan_model). The bake has it as plain shapes, so the room is
## shaded by it; here it stands with its own textures, lit as the people are, by the room's lamps and its probe.
func _place_models(z: Zone, list: Array) -> void:
	for md in list:
		var path := "res://assets/models/%s/%s.gltf" % [md.n, md.n]
		if not ResourceLoader.exists(path):
			push_warning("missing model %s" % md.n)
			continue
		var inst: Node3D = (load(path) as PackedScene).instantiate()
		inst.position = Vector3(md.p[0], md.p[1], md.p[2])
		inst.basis = Basis(Vector3.UP, md.yaw) * Basis(Vector3.RIGHT, md.get("rx", 0.0)) * Basis.from_scale(Vector3.ONE * float(md.get("s", 1.0)))
		for c in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			mi.layers = L_DYN | L_PROPS
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		z.group.add_child(inst)
		var key: String = md.n
		var k := 2
		while z.models.has(key):
			key = "%s#%d" % [md.n, k]
			k += 1
		z.models[key] = inst


## Give a mesh from the build its materials, layers and light.
func _dress(node: MeshInstance3D, part: String, z: Zone, slice: int) -> void:
	var mesh := node.mesh
	var lightmapped := part == "baked"
	for i in mesh.get_surface_count():
		var src := mesh.surface_get_material(i) as BaseMaterial3D
		if src == null:
			continue
		node.set_surface_override_material(i, _convert(src, part, z))
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC if lightmapped else GeometryInstance3D.GI_MODE_DISABLED
	if lightmapped:
		RenderingServer.instance_geometry_set_lightmap(node.get_instance(), _lightmap_inst, Rect2(0, 0, 1, 1), slice)
	match part:
		"baked":
			node.layers = L_STATIC
		"props", "object":
			node.layers = L_PROPS | L_SUN if z.outdoors else L_PROPS
		"emit":
			node.layers = L_STATIC | L_SUN if z.outdoors else L_STATIC
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"glass":
			node.layers = L_STATIC | L_SUN if z.outdoors else L_STATIC
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in mesh.get_surface_count():
				var m := node.get_surface_override_material(i) as ShaderMaterial
				if m != null and m.get_meta("mirror", false):
					mirror_sheets.append(node)
		"gates":
			node.layers = L_DYN
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_:
			node.layers = L_STATIC | L_SUN
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in mesh.get_surface_count():
				var m := node.get_surface_override_material(i) as ShaderMaterial
				if m != null and m.get_meta("mirror", false):
					mirror_sheets.append(node)


func _surface_shader(defs: Array) -> Shader:
	defs.sort()
	var key := ",".join(defs)
	if not _shaders.has(key):
		var sh := Shader.new()
		var code := "shader_type spatial;\n#define CLIP\n"
		for d in defs:
			code += "#define %s\n" % d
		sh.code = code + "#include \"res://native/shaders/surface.gdshaderinc\"\n"
		_shaders[key] = sh
	return _shaders[key]


## What kind of stuff a flat-coloured material is, by its name: [albedo, roughness, bump (m), grain (1/m)] and how it lets light through.
static func surface_of(mat_name: String) -> Dictionary:
	var n := mat_name.to_lower()
	var rx := func(words: Array) -> bool:
		for w in words:
			if n.contains(w):
				return true
		return false
	if n.contains("flag"):
		return { "detail": Vector4(0.10, 0.06, 0.0010, 70), "trans": Vector3(0.75, 0.75, 0.75), "wave": true }
	if n == "glass_dark":
		return { "roughness": 0.3 }          # smoked glass: a glow of the room in it, not a picture of it
	if rx.call(["plant", "leaf", "leaves", "frond", "palm", "foliage", "yucca", "fern"]):
		return { "detail": Vector4(0.30, 0.22, 0.0015, 16), "trans": Vector3(0.30, 0.50, 0.10) }
	if rx.call(["chrome", "metal", "pole", "brass", "steel", "alumin", "iron", "copper"]) or n.ends_with("coaster"):
		return { "detail": Vector4(0.05, 0.20, 0.0004, 9) }
	if rx.call(["rust", "grime", "stain"]):
		return { "detail": Vector4(0.42, 0.32, 0.0025, 7) }
	if rx.call(["porcelain", "ceramic", "enamel"]):
		return { "detail": Vector4(0.06, 0.10, 0.0003, 6) }
	if rx.call(["cloth", "fabric", "seat_red", "seat_blue", "curtain", "cushion", "towel", "felt", "cardigan", "mop"]):
		return { "detail": Vector4(0.14, 0.08, 0.0012, 60), "trans": Vector3(0.10, 0.10, 0.10) }
	if n.contains("paper"):
		return { "detail": Vector4(0.08, 0.05, 0.0004, 30), "trans": Vector3(0.30, 0.30, 0.27) }
	if rx.call(["soil", "bark", "asphalt", "rubber"]):
		return { "detail": Vector4(0.38, 0.2, 0.004, 22) }
	return { "detail": Vector4(0.07, 0.10, 0.0005, 5.5) }


var _tex_table = null

## Surfaces whose textures were made after the build (assets/tex/, see tools/make_tex.py) get them here, by material
## name: the same repeat on the surface, a finer picture, with relief and roughness.
func _retextured(src: BaseMaterial3D) -> BaseMaterial3D:
	if _tex_table == null:
		_tex_table = {}
		if not lite.has("oldtex") and FileAccess.file_exists("res://assets/tex/tex.json"):
			_tex_table = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tex/tex.json"))
	var t = _tex_table.get(src.resource_name)
	if t == null or not ResourceLoader.exists("res://assets/tex/" + t.c):
		return src
	var m := src.duplicate() as BaseMaterial3D
	m.albedo_color = Color.WHITE
	m.albedo_texture = load("res://assets/tex/" + t.c)
	m.roughness = 1.0
	m.roughness_texture = load("res://assets/tex/" + t.orm)
	m.normal_enabled = true
	m.normal_texture = load("res://assets/tex/" + t.n)
	m.normal_scale = 1.0
	return m


## A lit surface: the build's material, with this game's light on it. mode: "lightmap", "vertex", "sun" (vertex + sun), "live".
func surface_material(src: BaseMaterial3D, mode: String, opts := {}) -> ShaderMaterial:
	var mname := src.resource_name
	var key := "%s|%s|%s" % [mode, mname, opts]
	if _mats.has(key):
		return _mats[key]
	src = _retextured(src)
	var defs := []
	match mode:
		"lightmap": defs.append("LIGHTMAPPED")
		"vertex": defs.append("VLIGHT")
		"sun":
			defs.append("VLIGHT")
			defs.append("SUNLIT")
	var o := {}
	if src.albedo_texture != null:
		o = { "macro": 0.11 }
	else:
		o = surface_of(mname)
	o.merge(opts, true)
	if lite.has("clay") and not o.get("scissor", false) and mname != "test_mirror":
		# everything one grey: what is left is the light, to check the lamps against the bake
		var clay := StandardMaterial3D.new()
		clay.resource_name = mname
		clay.albedo_color = CLAY
		clay.roughness = 1.0
		src = clay
		o = { "room": o.get("room", false) }
	var m := ShaderMaterial.new()
	m.resource_name = mname
	if o.get("room", false):
		room_mats.append(m)
	if src.albedo_texture != null:
		defs.append("ALBEDO_TEX")
	if src.roughness_texture != null or src.metallic_texture != null:
		defs.append("ORM_TEX")
	if src.normal_enabled and src.normal_texture != null:
		defs.append("NORMAL_TEX")
	if o.has("detail") and not lite.has("nodetail"): defs.append("DETAIL")
	if o.get("macro", 0.0) > 0.0: defs.append("MACRO")
	if o.has("trans"): defs.append("TRANS")
	if o.get("wave", false): defs.append("WAVE")
	if o.get("pool", false): defs.append("POOL")
	if o.get("shore", false): defs.append("SHORE")
	if o.get("scissor", false): defs.append("SCISSOR")
	m.shader = _surface_shader(defs)
	m.set_shader_parameter("albedo", o.get("color", src.albedo_color))
	m.set_shader_parameter("metallic", o.get("metallic", src.metallic))
	m.set_shader_parameter("roughness", o.get("roughness", src.roughness))
	m.set_shader_parameter("lm_scale", lm_range)
	m.set_shader_parameter("spec_occ", o.get("spec_occ", 1.4))
	m.set_shader_parameter("rim", o.get("rim", 0.0))
	if o.has("detail"): m.set_shader_parameter("detail", o.detail)
	if o.has("macro"): m.set_shader_parameter("macro", o.macro)
	if o.has("trans"): m.set_shader_parameter("trans", o.trans)
	if src.albedo_texture != null: m.set_shader_parameter("tex_albedo", src.albedo_texture)
	if defs.has("ORM_TEX"): m.set_shader_parameter("tex_orm", src.roughness_texture if src.roughness_texture != null else src.metallic_texture)
	if defs.has("NORMAL_TEX"):
		m.set_shader_parameter("tex_normal", src.normal_texture)
		m.set_shader_parameter("normal_scale", src.normal_scale)
	_mats[key] = m
	return m


func _convert(src: BaseMaterial3D, part: String, z: Zone) -> Material:
	var mname := src.resource_name
	var pool := z.name == "court"
	if part == "baked" or part == "props" or part == "object":
		if part == "baked":
			return surface_material(src, "lightmap", { "pool": pool, "room": z.dynamic })
		var o := { "pool": pool, "room": z.dynamic }
		var s := surface_of(mname) if src.albedo_texture == null else {}
		o["rim"] = 0.0 if s.get("wave", false) else 0.16
		return surface_material(src, "sun" if z.outdoors else "vertex", o)
	if part == "emit":
		return emit_material(src)
	if part == "glass":
		if mname.begins_with("water"):
			return _water_material("pool", mname == "water")
		return _glass_material()
	if part == "gates":
		# security grilles: real metal, cut out by the picture's alpha, catching the lamps
		return surface_material(src, "live", { "scissor": true, "color": Color(0.30, 0.31, 0.33), "metallic": 0.85, "roughness": 0.5 })
	# the far things and the sea
	if mname == "ocean":
		ocean = _water_material("ocean", true)
		return ocean
	if mname == "sand":
		return surface_material(src, "live", { "shore": true, "macro": 0.16, "detail": Vector4(0.05, 0.0, 0.0035, 7), "roughness": 1.0 })
	if mname == "wave":
		return _wave_material()
	var key := "far|" + mname
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.resource_name = mname
		m.shader = load("res://native/shaders/far.gdshader")
		var c := src.albedo_color.srgb_to_linear()
		m.set_shader_parameter("color", Vector3(c.r, c.g, c.b) * (1.15 if mname == "sand" else 1.9))
		if src.albedo_texture != null:
			m.set_shader_parameter("use_tex", true)
			m.set_shader_parameter("tex", src.albedo_texture)
		if src.emission_enabled and src.emission_texture != null:
			m.set_shader_parameter("use_glow", true)
			m.set_shader_parameter("tex_glow", src.emission_texture)
			m.set_shader_parameter("glow", 2.2)
		_mats[key] = m
	return _mats[key]


func emit_material(src: BaseMaterial3D) -> ShaderMaterial:
	var mname := src.resource_name
	var key := "emit|" + mname
	if _mats.has(key):
		return _mats[key]
	var gain: float = EMIT_GAIN.get(mname, 0.35 if mname.begins_with("neon") else (0.3 if mname.begins_with("screen") else 0.4))
	var m := ShaderMaterial.new()
	m.resource_name = mname
	m.shader = load("res://native/shaders/emit.gdshader")
	var e := (src.emission if src.emission_enabled else src.albedo_color).srgb_to_linear()
	var c := Vector3(e.r, e.g, e.b) * (src.emission_energy_multiplier if src.emission_enabled else 1.0) * gain
	m.set_shader_parameter("color", c)
	if src.emission_texture != null:
		m.set_shader_parameter("use_tex", true)
		m.set_shader_parameter("tex", src.emission_texture)
	emit_base[m] = c
	if not emit.has(mname):
		emit[mname] = []
	emit[mname].append(m)
	if mname.begins_with("screen_"):
		screens.append(m)
	_mats[key] = m
	return m


func _glass_material() -> ShaderMaterial:
	if not _mats.has("glass"):
		var m := ShaderMaterial.new()
		m.shader = load("res://native/shaders/glass.gdshader")
		m.render_priority = 5
		_mats["glass"] = m
	return _mats["glass"]


func _water_material(kind: String, live: bool) -> ShaderMaterial:
	var key := "water|%s|%s" % [kind, live]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.resource_name = kind
	m.shader = load("res://native/shaders/water.gdshader")
	var is_ocean := kind == "ocean"
	m.set_shader_parameter("kind", 0.0 if is_ocean else 1.0)
	m.set_shader_parameter("water_n", load("res://assets/water_n.png"))
	m.set_shader_parameter("live", live)
	m.set_shader_parameter("sun_dir", sun_dir)
	m.set_shader_parameter("sun_color", Vector3(1.0, 0.90, 0.74) * 7.0 if is_ocean else Vector3.ZERO)
	m.set_shader_parameter("deep", Vector3(0.012, 0.065, 0.085) if is_ocean else Vector3(0.02, 0.07, 0.07))
	m.set_shader_parameter("shallow", Vector3(0.10, 0.34, 0.33) if is_ocean else Vector3(0.06, 0.16, 0.15))
	m.set_shader_parameter("amb", Vector3(0.72, 0.84, 1.0) * 0.9 * PI * 1.6 if is_ocean else Vector3(1.7, 1.5, 1.2))
	m.set_shader_parameter("fallback", Vector3(0.62, 0.74, 0.86) if is_ocean else Vector3(0.55, 0.50, 0.42))
	m.render_priority = 4 if is_ocean else 5
	m.set_meta("mirror", live)
	waters.append(m)
	_mats[key] = m
	return m


func _wave_material() -> ShaderMaterial:
	if wave_mat == null:
		wave_mat = ShaderMaterial.new()
		wave_mat.resource_name = "wave"
		wave_mat.shader = load("res://native/shaders/wave.gdshader")
		wave_mat.set_shader_parameter("water_n", load("res://assets/water_n.png"))
		wave_mat.set_shader_parameter("water_f", load("res://assets/water_f.png"))
		wave_mat.set_shader_parameter("pano", sky_pano)
		wave_mat.set_shader_parameter("sky_turn", sky_turn)
		wave_mat.set_shader_parameter("sun_dir", sun_dir)
		wave_mat.set_shader_parameter("prof_len", float(data.zones.sea.get("waveLen", 640.0)))
		wave_mat.render_priority = -8
	return wave_mat


## How bright the sky is, for the sky itself and for what mirrors it.
func set_sky_gain(g: float) -> void:
	sky_mat.set_shader_parameter("gain", g)
	if wave_mat != null:
		wave_mat.set_shader_parameter("sky_gain", g * 1.28)


## Give a free-standing object (a door, the lift's doors) the light of the place it is put in.
func adopt(node: Node3D, zone_name: String) -> Node3D:
	var z: Zone = zones.get(zone_name)
	var list: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		list.append(node)
	for c in node.find_children("*", "MeshInstance3D", true, false):
		list.append(c)
	for mi in list:
		var mesh := mi.mesh
		var has_light: bool = (mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR) != 0
		for i in mesh.get_surface_count():
			var src := mesh.surface_get_material(i) as BaseMaterial3D
			if src == null:
				continue
			if src.emission_enabled and src.emission_texture == null and src.albedo_texture == null:
				mi.set_surface_override_material(i, emit_material(src))
			elif has_light:
				mi.set_surface_override_material(i, surface_material(src, "vertex", { "rim": 0.16, "room": z != null and z.dynamic }))
			else:
				mi.set_surface_override_material(i, surface_material(src, "live", { "rim": 0.12 }))
		mi.layers = L_DYN
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return node


## The light of the room the lift stands in (as irradiance, in the bake's units).
func set_room_light(c: Vector3) -> void:
	for m in room_mats:
		m.set_shader_parameter("room_light", c)


func show_zone(zname: String, on: bool) -> void:
	if zones.has(zname):
		var z: Zone = zones[zname]
		if on and not z.group.visible and z.probe != null:
			refresh_probe(z.probe)
		z.group.visible = on


func show_zones(names: Array) -> void:
	for zname in zones:
		show_zone(zname, names.has(zname))


# -------------------------------------------------------------------------------------------- cells
## A zone that repeats: the hall that does not end, the toilets. The build holds one cell of it; this makes copies
## that are laid out round the player. All the copies share the cell's baked light.
class Cells:
	var zone: Zone
	var holders: Array[Node3D] = []
	var lamp_sets: Array[Node3D] = []
	var probe_at := Vector3.ZERO


func make_cells(zname: String, count: int, lamp_count: int, span: Vector3) -> Cells:
	var z: Zone = zones[zname]
	var cells := Cells.new()
	cells.zone = z
	var slice: int = (data.atlases as Array).find(z.def.atlas)
	for k in count:
		var h := Node3D.new()
		h.name = "cell%d" % k
		z.group.add_child(h)
		for mi in z.meshes:
			var c := mi
			if k == 0:
				z.group.remove_child(mi)
			else:
				c = mi.duplicate() as MeshInstance3D
			h.add_child(c)
			if mi.gi_mode == GeometryInstance3D.GI_MODE_STATIC:
				RenderingServer.instance_geometry_set_lightmap(c.get_instance(), _lightmap_inst, Rect2(0, 0, 1, 1), slice)
		h.visible = false
		cells.holders.append(h)
	if z.lamps != null and lights.has(zname):
		cells.lamp_sets.append(z.lamps)
		for k in range(1, lamp_count):
			var set_k := make_lamps(lights[zname])
			z.group.add_child(set_k)
			cells.lamp_sets.append(set_k)
	if z.probe != null:
		# one probe for the lot, as long as everything that is laid out
		cells.probe_at = z.probe.position
		z.probe.size += span
		z.probe.max_distance = z.probe.size.length() + 10.0
	return cells


## spots: where each copy goes, [[x, z], ...]; near: the few spots close enough to need their lamps; at: the spot the player is in.
func place_cells(cells: Cells, spots: Array, near: Array, at: Vector2) -> void:
	for k in cells.holders.size():
		var h := cells.holders[k]
		h.visible = k < spots.size() and spots[k] != null
		if h.visible:
			h.position = Vector3(spots[k][0], 0.0, spots[k][1])
	for k in cells.lamp_sets.size():
		var l := cells.lamp_sets[k]
		l.visible = k < near.size()
		if l.visible:
			l.position = Vector3(near[k][0], 0.0, near[k][1])
	var rp := cells.zone.probe
	if rp != null:
		var want := cells.probe_at + Vector3(at.x, 0.0, at.y)
		if not rp.position.is_equal_approx(want):
			rp.position = want
			refresh_probe(rp)


## A material for something made in code (escalator steps, coaster cars): lit by lamps, sun and probes like anything that moves.
func live_material(mname: String, color: Color, metal: float, rough: float, opts := {}) -> ShaderMaterial:
	var src := StandardMaterial3D.new()
	src.resource_name = mname
	src.albedo_color = color
	src.metallic = metal
	src.roughness = rough
	return surface_material(src, "live", opts)


# ------------------------------------------------------------------------------------------- probes
## One reflection probe for each room, the size of the room, so that what a floor mirrors lines up with the walls.
## Each also gives the things that move the room's own light as their ambient light.
func _build_probes() -> void:
	var info: Dictionary = data.probes.probes
	for zname in zones:
		var z: Zone = zones[zname]
		var pname: String = z.def.probe
		if z.outdoors or not info.has(pname):
			continue
		if probes.has(pname) and (z.def.kind != "static" or info[pname].has("box")):
			z.probe = probes[pname]
			continue
		if probes.has(pname) and not info[pname].has("box"):
			z.probe = probes[pname]
			continue
		var p: Dictionary = info[pname]
		var lo: Vector3
		var hi: Vector3
		if p.has("box"):
			lo = Vector3(p.box[0], p.box[1], p.box[2])
			hi = Vector3(p.box[3], p.box[4], p.box[5])
		else:
			var bb := zone_aabb(z)
			lo = bb.position
			hi = bb.end
		var pos := Vector3(p.pos[0], p.pos[1], p.pos[2])
		pos = pos.clamp(lo + Vector3(0.3, 0.3, 0.3), hi - Vector3(0.3, 0.3, 0.3))
		var rp := ReflectionProbe.new()
		rp.name = "probe_" + pname
		var c := (lo + hi) * 0.5
		rp.position = c
		rp.size = (hi - lo) + Vector3(0.3, 0.3, 0.3)       # a little past the walls, so what stands on the floor is well inside
		rp.origin_offset = pos - c
		rp.box_projection = true
		rp.interior = true
		rp.enable_shadows = false
		rp.cull_mask = L_STATIC | L_PROPS
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.max_distance = (hi - lo).length() + 20.0
		rp.blend_distance = 0.05                           # the room's light right up to its walls: nothing else lights what moves
		rp.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
		z.group.add_child(rp)
		z.probe = rp
		probes[pname] = rp


func zone_aabb(z: Zone) -> AABB:
	var bb := AABB()
	var first := true
	for part in ["baked", "props"]:
		if z.parts.has(part):
			var mi: MeshInstance3D = z.parts[part]
			var a := mi.transform * mi.get_aabb()
			bb = a if first else bb.merge(a)
			first = false
	return bb


## Ask for a probe to be drawn again (after its room has been shown, or moved).
func refresh_probe(rp: ReflectionProbe) -> void:
	if rp != null and not _refresh.has(rp):
		_refresh.append(rp)


func refresh_probes(names: Array) -> void:
	for zname in names:
		if zones.has(zname):
			refresh_probe((zones[zname] as Zone).probe)


func _process(_dt: float) -> void:
	if _refresh.is_empty():
		return
	# a probe set to draw once draws again when something about it changes
	_flip = not _flip
	for rp in _refresh:
		if is_instance_valid(rp):
			rp.max_distance += 0.01 if _flip else -0.01
	_refresh.clear()


# -------------------------------------------------------------------------------------------- lamps
## Real lamps where the build has light fixtures. The bake already lights the room with them; these are for
## what the bake cannot know about: people walking under them, and the haze in the air.
func _build_lamps() -> void:
	for zname in zones:
		var z: Zone = zones[zname]
		if not lights.has(zname) or z.outdoors:
			continue
		z.lamps = make_lamps(lights[zname], z.dynamic, zone_aabb(z).position.y)
		z.group.add_child(z.lamps)


func make_lamps(list: Array, cab := false, floor_y := 0.0) -> Node3D:
	var holder := Node3D.new()
	holder.name = "lamps"
	var seen := {}
	for f in list:
		var m: String = f.m
		var area: float = f.a
		var n := Vector3(f.n[0], f.n[1], f.n[2])
		var col := Color(f.c[0], f.c[1], f.c[2])
		var lo := Vector3(f.lo[0], f.lo[1], f.lo[2])
		var hi := Vector3(f.hi[0], f.hi[1], f.hi[2])
		var c := (lo + hi) * 0.5
		var light: Light3D = null
		if m.begins_with("light_") or m.begins_with("daylight") or m == "heat_lamp":
			var ext := hi - lo
			var size := Vector2(ext.x, ext.z) if absf(n.y) > 0.5 else (Vector2(ext.z, ext.y) if absf(n.x) > 0.5 else Vector2(ext.x, ext.y))
			if minf(ext.x, minf(ext.y, ext.z)) > 0.2 and ext.x >= 0.9:
				# a panel on a slope (the ceiling over the escalator): it faces down the incline, and is as long as its diagonal
				n = Vector3(0.0, -ext.z, -ext.y).normalized()
				size = Vector2(ext.x, Vector2(ext.y, ext.z).length())
				area = size.x * size.y
			if area < 0.1:
				continue
			var al := AreaLight3D.new()
			al.area_size = Vector2(maxf(size.x, 0.1), maxf(size.y, 0.1))
			# far enough to light the floor below it, however high the ceiling
			al.area_range = maxf(4.0 + sqrt(area) * 5.0, (c.y - floor_y) * 2.4 + sqrt(area) * 2.0) if not cab else 3.5
			al.position = c + n * 0.03
			# an area light shines along its own -z
			var up := Vector3.UP if absf(n.y) < 0.9 else Vector3.BACK
			al.basis = Basis.looking_at(n, up)
			al.light_energy = lamp_energy(m, f.s) * (0.5 if cab else 1.0)
			light = al
		elif m.begins_with("neon") or m.begins_with("screen") or m == "vend_glow" or m == "exit_glow" or m == "movie":
			# small coloured things: one soft lamp for each handful
			if area < 0.03:
				continue
			var cell := "%s|%d|%d" % [m.substr(0, 4), int(floor(c.x / 3.0)), int(floor(c.z / 3.0))]
			if seen.has(cell) and m != "movie":
				continue
			seen[cell] = true
			var ol := OmniLight3D.new()
			ol.position = c + n * 0.25
			ol.omni_range = 3.0 + sqrt(area) * 3.0
			ol.light_energy = 0.5 + sqrt(area) * 0.9
			ol.omni_attenuation = 1.4
			light = ol
		if light == null:
			continue
		light.light_color = col.linear_to_srgb()
		light.light_cull_mask = L_DYN
		light.light_specular = 0.6
		light.shadow_enabled = false
		light.light_bake_mode = Light3D.BAKE_DISABLED
		light.distance_fade_enabled = true
		light.distance_fade_begin = 38.0
		light.distance_fade_length = 8.0
		light.set_meta("fixture", m)
		holder.add_child(light)
	return holder


static func lamp_energy(m: String, strength: float) -> float:
	# measured against the bake with a grey card on the floor (--lite=clay): the room's probe gives what moves about
	# 40% of the light the bake puts on the floor, and the lamps are set to bring the rest
	return strength * (0.075 if m.begins_with("daylight") else 0.055)


# ---------------------------------------------------------------------------------------------- sky
func _build_sky() -> void:
	env = Environment.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://native/shaders/sky.gdshader")
	sky_mat.set_shader_parameter("sun_dir", sun_dir)
	sky_mat.set_shader_parameter("pano", sky_pano)
	sky_mat.set_shader_parameter("turn", sky_turn)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 16.0
	# reflections on the screen itself: the lamps in the polished floors
	env.ssr_enabled = not lite.has("nossr")
	env.ssr_max_steps = 96
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.3
	# contact occlusion, and a little of each bright surface's colour on its neighbours
	env.ssao_enabled = not lite.has("nossao")
	env.ssao_radius = 0.9
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.0
	env.ssil_enabled = not lite.has("nossil")
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.9
	env.glow_enabled = true
	# glow: only what is brighter than white spills, and it is added as light, before the tone curve
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 1.0
	env.glow_hdr_scale = 1.0
	env.glow_hdr_luminance_cap = 10.0
	env.glow_intensity = 0.25
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.set("glow_levels/1", 0.0)
	env.set("glow_levels/2", 0.5)
	env.set("glow_levels/3", 0.8)
	env.set("glow_levels/4", 0.6)
	env.set("glow_levels/5", 0.35)
	env.set("glow_levels/6", 0.15)
	env.set("glow_levels/7", 0.0)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 0.0
	env.fog_depth_curve = 0.8
	env.fog_density = 1.0
	env.fog_sun_scatter = 0.0
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
	env.volumetric_fog_enabled = not lite.has("nofog")
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_detail_spread = 1.6
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_temporal_reprojection_enabled = true
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.basis = Basis.looking_at(-sun_dir, Vector3.UP)
	sun.light_color = Color(1.0, 0.90, 0.74).linear_to_srgb()
	sun.light_energy = 7.0 / PI
	sun.light_angular_distance = 0.9
	sun.light_cull_mask = L_SUN
	sun.shadow_enabled = true
	sun.shadow_caster_mask = L_SUN | L_PROPS | L_DYN
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 220.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.light_bake_mode = Light3D.BAKE_DISABLED
	sun.light_volumetric_fog_energy = 0.6
	sun.visible = false
	add_child(sun)
