extends Node
## The people in the mall. They look like people. They have no faces.
## Models and animation clips come from blender/people.py (assets/people/*.glb).
## The two adults in the office are the exception: they have faces (see spawn_scan).

const WHO := ["man_a", "man_b", "woman_a", "woman_b", "boy", "girl"]
# How each part of a person takes the light: [albedo, roughness, bump (m), grain (1/m)], rim, light let through, skin scatter
const PART := {
	"skin": { "detail": Vector4(0.10, 0.12, 0.0005, 85), "rim": 0.42, "trans": Vector3(0.50, 0.15, 0.09), "sss": 0.35 },
	"hair": { "detail": Vector4(0.30, 0.30, 0.0020, 75), "rim": 0.55 },
	"top": { "detail": Vector4(0.13, 0.08, 0.0010, 110), "rim": 0.5, "trans": Vector3(0.07, 0.07, 0.07) },
	"bottom": { "detail": Vector4(0.13, 0.08, 0.0010, 110), "rim": 0.45 },
	"shoes": { "detail": Vector4(0.10, 0.25, 0.0005, 40), "rim": 0.2 },
}
const CLIP_FOR := { "walk": "walk", "browse": "browse", "sit": "sit", "eat": "eat", "idle": "idle", "staff": "idle", "applaud": "sit", "drive": "drive" }

class Person:
	var def := {}
	var zone: World.Zone
	var root: Node3D
	var anim: AnimationPlayer
	var skel: Skeleton3D
	var mesh: MeshInstance3D
	var head := -1
	var neck := -1
	var info := {}
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var yaw := 0.0
	var k := ""
	var seg := 0
	var t := 0.0
	var speed := 1.0
	var frozen := false
	var look := 0
	var look_amt := 0.0
	var look_yaw := 0.0
	var look_pitch := 0.0
	var crawl := 0.0
	var crawl_shown := 0.0
	var bump := true
	var clip := ""
	var posted := false
	var prefix := ""
	var scan := false              # a whole scanned figure with its own skin, not one of the mall's people
	var ambient := false           # one of the crowd: never sees you, and is not there when you look back
	var seen := false
	var gone := false
	var gone_t := 0.0

var game
var loaded := false
var info := {}
var models := {}           # who -> { scene, info, mesh }
var list: Array[Person] = []
var _blob: Texture2D


func load_all() -> void:
	if not FileAccess.file_exists("res://assets/people/people.json"):
		return
	info = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/people.json"))
	var shader: Shader = load("res://native/shaders/people.gdshader")
	for who in WHO:
		var scene: PackedScene = load("res://assets/people/%s.glb" % who)
		if scene == null:
			continue
		var probe := scene.instantiate()
		var mi := probe.find_child("*_mesh", true, false) as MeshInstance3D
		if mi == null:
			mi = probe.find_children("*", "MeshInstance3D", true, false)[0]
		# a copy of the mesh that also carries each point's place on the body at rest (see the shader)
		var src := mi.mesh
		var mesh := ArrayMesh.new()
		var mats := []
		for i in src.get_surface_count():
			var arrays := src.surface_get_arrays(i)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var rest := PackedFloat32Array()
			rest.resize(verts.size() * 3)
			for v in verts.size():
				rest[v * 3] = verts[v].x
				rest[v * 3 + 1] = verts[v].y
				rest[v * 3 + 2] = verts[v].z
			arrays[Mesh.ARRAY_CUSTOM0] = rest
			# ... and which way it faces at rest (photographed cloth is laid on by that: see person_real.gdshader)
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var rest_n := PackedFloat32Array()
			rest_n.resize(verts.size() * 3)
			for v in verts.size():
				rest_n[v * 3] = norms[v].x
				rest_n[v * 3 + 1] = norms[v].y
				rest_n[v * 3 + 2] = norms[v].z
			arrays[Mesh.ARRAY_CUSTOM1] = rest_n
			arrays[Mesh.ARRAY_COLOR] = null
			arrays[Mesh.ARRAY_TANGENT] = null
			var flags: int = (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (src.surface_get_format(i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
			var sm := src.surface_get_material(i) as BaseMaterial3D
			var part: Dictionary = PART.get(sm.resource_name, PART.top)
			var m := ShaderMaterial.new()
			m.resource_name = sm.resource_name
			m.shader = shader
			m.set_shader_parameter("albedo", World.CLAY if World.lite.has("clay") else sm.albedo_color)
			m.set_shader_parameter("roughness", sm.roughness)
			m.set_shader_parameter("detail", Vector4(0, 0, 0, 1) if World.lite.has("clay") else part.detail)
			m.set_shader_parameter("rim", part.rim)
			m.set_shader_parameter("trans", part.get("trans", Vector3.ZERO))
			m.set_shader_parameter("sss", part.get("sss", 0.0))
			mesh.surface_set_material(i, m)
			mats.append(m)
		# clips that go round, go round
		var ap := probe.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var loops: Dictionary = info.get(who, {}).get("loops", {})
		for an in ap.get_animation_list():
			var a := ap.get_animation(an)
			a.loop_mode = Animation.LOOP_LINEAR if loops.get(String(an), an != "stand_up") else Animation.LOOP_NONE
		probe.free()
		models[who] = { "scene": scene, "info": info.get(who, {}), "mesh": mesh }
	loaded = not models.is_empty()
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.26), Color(0, 0, 0, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	_blob = gt


func spawn(def: Dictionary, zone: World.Zone, parent: Node3D = null) -> Person:
	if not loaded:
		return null
	var who: String = def.get("who", "man_a")
	if not World.lite.has("oldcrowd"):
		# the crowd as scanned figures in the clothes of 1990 (no faces), where their files are there
		var q := spawn_scan(who, def, zone, parent, true)
		if q != null:
			return q
	var model: Dictionary = models.get(who, models.values()[0])
	var p := Person.new()
	p.def = def
	p.zone = zone
	p.info = model.info
	p.root = Node3D.new()
	var body: Node3D = model.scene.instantiate()
	p.root.add_child(body)
	p.anim = body.find_child("AnimationPlayer", true, false)
	p.skel = body.find_child("Skeleton3D", true, false)
	p.mesh = p.skel.find_children("*", "MeshInstance3D", true, false)[0]
	p.mesh.mesh = model.mesh
	var outdoors := zone != null and zone.outdoors
	p.mesh.layers = World.L_DYN | World.L_SUN if outdoors else World.L_DYN
	p.mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	p.mesh.extra_cull_margin = 1.0
	p.head = p.skel.find_bone("head")
	p.neck = p.skel.find_bone("neck")
	p.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	p.anim.animation_finished.connect(_on_finished.bind(p))
	p.prefix = String(p.anim.get_node(p.anim.root_node).get_path_to(p.skel))
	p.yaw = def.get("yaw", 0.0)
	p.y = def.get("y", 0.0)
	p.k = def.get("k", "idle")
	p.speed = model.info.get("walkSpeed", 1.0)
	if not outdoors:
		# a soft dark patch under each of them, so they stand on the floor
		var d := Decal.new()
		d.texture_albedo = _blob
		d.size = Vector3(1.0, 0.6, 1.0)
		d.position = Vector3(0, 0.1, 0)
		d.cull_mask = World.L_STATIC
		d.upper_fade = 0.0
		d.lower_fade = 0.0
		d.distance_fade_enabled = true
		d.distance_fade_begin = 28.0
		d.distance_fade_length = 6.0
		p.root.add_child(d)
	if def.has("path"):
		p.x = def.path[0][0]
		p.z = def.path[0][1]
		p.seg = 0
		p.t = randf()
		_advance(p, 0.0)
	else:
		p.x = def.p[0]
		p.z = def.p[1]
	play(p, CLIP_FOR.get(p.k, "idle"), 0.0)
	p.anim.advance(randf() * 10.0)            # nobody is in step
	p.root.position = Vector3(p.x, p.y, p.z)
	p.root.rotation.y = p.yaw
	(parent if parent != null else zone.group).add_child(p.root)
	list.append(p)
	return p


## One of the two adults in the office: a whole figure with a face, generated by Tripo and prepared by
## blender/tripo_people.py (assets/people/tripo/<name>.glb, one clip). They keep their own skin and clothes.
var _scans := {}

# what the scanned figures have in place of the first crowd's clips
const SCAN_CLIP := { "idle": "stand", "browse": "stand", "staff": "stand", "eat": "sit", "drive": "sit", "applaud": "sit", "stand_up": "stand" }

func spawn_scan(name: String, def: Dictionary, zone: World.Zone, parent: Node3D = null, crowd := false) -> Person:
	var path := "res://assets/people/tripo/%s.glb" % name
	if not ResourceLoader.exists(path) or World.lite.has("no_" + name):       # --lite=no_teacher,... for test runs short of memory
		return null
	if _scans.is_empty() and FileAccess.file_exists("res://assets/people/tripo/people.json"):
		_scans = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/tripo/people.json"))
	var p := Person.new()
	p.scan = true
	p.def = def
	p.zone = zone
	p.info = _scans.get(name, {})
	if crowd != bool(p.info.get("crowd", false)):
		return null
	p.root = Node3D.new()
	var body: Node3D = (load(path) as PackedScene).instantiate()
	p.root.add_child(body)
	p.anim = body.find_child("AnimationPlayer", true, false)
	p.skel = body.find_child("Skeleton3D", true, false)
	p.mesh = p.skel.find_children("*", "MeshInstance3D", true, false)[0]
	var outdoors := zone != null and zone.outdoors
	p.mesh.layers = (World.L_DYN | World.L_SUN if outdoors else World.L_DYN) if crowd else World.L_DYN | World.L_FACE
	p.mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	p.mesh.extra_cull_margin = 1.0
	p.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for i in p.mesh.mesh.get_surface_count():
		var m := (p.mesh.mesh.surface_get_material(i) as BaseMaterial3D).duplicate() as BaseMaterial3D
		m.metallic = 0.0
		m.metallic_specular = 0.35
		m.normal_scale = 1.0
		m.rim_enabled = true                   # the soft edge skin and wool have under a lamp
		m.rim = 0.18
		m.rim_tint = 0.6
		if crowd and not outdoors:
			# a little of the light that comes back up off a pale floor, which the lamps overhead do not give
			m.emission_enabled = true
			m.emission_texture = m.albedo_texture
			m.emission = Color.WHITE
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			m.emission_energy_multiplier = 0.3
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if World.lite.has("clay"):
			m.albedo_texture = null
			m.albedo_color = World.CLAY
		p.mesh.set_surface_override_material(i, m)
	p.head = p.skel.find_bone("head") if p.skel.find_bone("head") >= 0 else p.skel.find_bone("Head")
	p.neck = p.skel.find_bone("neck") if p.skel.find_bone("neck") >= 0 else p.skel.find_bone("NeckTwist01")
	p.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	p.prefix = String(p.anim.get_node(p.anim.root_node).get_path_to(p.skel))
	p.yaw = def.get("yaw", 0.0)
	p.y = def.get("y", 0.0)
	for an in p.anim.get_animation_list():
		p.anim.get_animation(an).loop_mode = Animation.LOOP_LINEAR
	if crowd:
		p.k = def.get("k", "idle")
		p.speed = p.info.get("walkSpeed", 1.0)
		if not outdoors:
			p.root.add_child(_shadow_blob())
		if def.has("path"):
			p.x = def.path[0][0]
			p.z = def.path[0][1]
			p.seg = 0
			p.t = randf()
			_advance(p, 0.0)
		else:
			p.x = def.p[0]
			p.z = def.p[1]
		play(p, CLIP_FOR.get(p.k, "idle"), 0.0)
		p.anim.advance(randf() * 10.0)
	else:
		p.k = String(p.info.get("clip", "sit"))
		p.x = def.p[0]
		p.z = def.p[1]
		p.bump = false
		if p.anim.has_animation(p.k):
			p.anim.play(p.k, 0.0)
			p.clip = p.k
			p.anim.advance(randf() * 4.0)
	p.root.position = Vector3(p.x, p.y, p.z)
	p.root.rotation.y = p.yaw
	(parent if parent != null else zone.group).add_child(p.root)
	list.append(p)
	return p


## A soft dark patch under somebody indoors, so they stand on the floor.
func _shadow_blob() -> Decal:
	var d := Decal.new()
	d.texture_albedo = _blob
	d.size = Vector3(1.0, 0.6, 1.0)
	d.position = Vector3(0, 0.1, 0)
	d.cull_mask = World.L_STATIC
	d.upper_fade = 0.0
	d.lower_fade = 0.0
	d.distance_fade_enabled = true
	d.distance_fade_begin = 28.0
	d.distance_fade_length = 6.0
	return d


# Cloth and leather photographed by Poly Haven (CC0): [average colour of the photograph, repeats to the metre]
const FABRIC := {
	"wool_boucle": [Color(0.244, 0.206, 0.165), 2.9],
	"poly_wool_herringbone": [Color(0.194, 0.182, 0.167), 3.7],
	"cotton_jersey": [Color(0.54, 0.405, 0.337), 3.8],
	"brown_leather": [Color(0.083, 0.027, 0.006), 2.5],
}
var _real: Shader


## Dress one person as a real one (the two adults in the office). `look` gives, for each part of them
## (skin, hair, top, bottom, shoes): { "fabric": name, "tint": Color or null for the cloth's own colours, ... }.
func make_real(p: Person, look: Dictionary) -> void:
	if p == null or p.scan:
		return
	if _real == null:
		_real = load("res://native/shaders/person_real.gdshader")
	for i in p.mesh.mesh.get_surface_count():
		var old := p.mesh.mesh.surface_get_material(i) as ShaderMaterial
		var part: String = old.resource_name
		var want: Dictionary = look.get(part, look.get("top", {}))
		var m := ShaderMaterial.new()
		m.resource_name = part
		m.shader = _real
		var was: Color = old.get_shader_parameter("albedo")
		m.set_shader_parameter("kind", 1 if part == "skin" else (2 if part == "hair" else 0))
		m.set_shader_parameter("tint", want.get("tint", was))
		m.set_shader_parameter("rough", want.get("rough", 0.5 if part == "skin" else (0.45 if part == "hair" else 0.8)))
		m.set_shader_parameter("bump", want.get("bump", 1.0))
		m.set_shader_parameter("fuzz", want.get("fuzz", 0.0))
		m.set_shader_parameter("curl", want.get("curl", 0.0))
		if want.has("fabric"):
			var f: Array = FABRIC[want.fabric]
			var dir := "res://assets/people/fabric/%s_" % want.fabric
			m.set_shader_parameter("fab_albedo", load(dir + "diff.jpg"))
			m.set_shader_parameter("fab_normal", load(dir + "nor.jpg"))
			m.set_shader_parameter("fab_rough", load(dir + "rough.jpg"))
			m.set_shader_parameter("fab_mean", Vector3(f[0].r, f[0].g, f[0].b))
			m.set_shader_parameter("fab_scale", f[1] * want.get("scale", 1.0))
			if not want.has("tint") or want.tint == null:
				m.set_shader_parameter("tint", (f[0] as Color).linear_to_srgb())
		p.mesh.set_surface_override_material(i, m)
	# they throw real shadows
	p.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


# More people walking, on top of the ones the world file places: zone -> [who, floor, path]
const WALKERS := {
	"cw": [["girl", 0.0, [[-12.5, 4.1], [-44.5, 4.1]]], ["man_a", 0.0, [[-44.0, -4.2], [-13.0, -4.2]]], ["boy", 0.0, [[-40.0, 2.4], [-16.0, 2.4]]],
		["woman_b", 0.0, [[-15.0, -2.3], [-42.0, -2.3]]], ["boy", 5.2, [[-13.5, 4.0], [-43.5, 4.0]]]],
	"ce": [["man_a", 0.0, [[26.0, 3.5], [13.5, 3.5]]], ["girl", 0.0, [[13.0, -3.6], [26.0, -3.6]]]],
	"airport": [["man_a", 0.0, [[-294.5, 90.0], [-294.5, 132.0]]], ["woman_b", 0.0, [[-306.0, 131.0], [-306.0, 90.5]]]],
}
const CROWD := ["walk", "idle", "sit", "browse", "eat"]
const NOT_CROWD := ["breakroom", "trolley"]          # those have a part to play


func populate() -> void:
	if not loaded:
		return
	for zname in game.world.zones:
		var z: World.Zone = game.world.zones[zname]
		var defs: Array = z.def.get("people", []).duplicate()
		for wk in WALKERS.get(zname, []):
			defs.append({ "k": "walk", "who": wk[0], "y": wk[1], "path": wk[2] })
		for def in defs:
			var q: Person = null
			if def.get("k", "") == "staff":
				# the department store's employees have faces, and smile
				q = spawn_scan("clerk_f" if String(def.get("who", "")).begins_with("woman") else "clerk_m", def, z)
				if q != null:
					q.k = "staff"
			if q == null:
				q = spawn(def, z)
			if q != null:
				q.ambient = q.k in CROWD and not def.has("family") and not (zname in NOT_CROWD)
			z.people.append(q)


## Everybody is back where they belong (a new dream).
func reset_crowd() -> void:
	for p in list:
		p.seen = false
		p.gone = false


func play(p: Person, clip: String, blend := 0.3) -> void:
	if p.scan:
		if clip == "stand_up" and p.clip == "sit":
			# no clip of getting up: they are simply standing, a step in front of the chair
			var adv: float = p.info.get("standUpAdvance", 0.33)
			p.x += sin(p.yaw) * adv
			p.z += cos(p.yaw) * adv
			blend = 0.45
		clip = SCAN_CLIP.get(clip, clip)
		if not p.anim.has_animation(clip):
			return
	elif not p.anim.has_animation(clip):
		clip = "idle"
	if p.clip == clip:
		return
	p.anim.play(clip, blend)
	p.anim.speed_scale = 1.0
	p.clip = clip


func _on_finished(clip: StringName, p: Person) -> void:
	if clip != &"stand_up":
		return
	# standing up leaves the body a step in front of where it sat: carry the root there and go on standing
	var adv: float = p.info.get("standUpAdvance", 0.33)
	p.x += sin(p.yaw) * adv
	p.z += cos(p.yaw) * adv
	play(p, "idle", 0.0)


func _advance(p: Person, dist: float) -> void:
	var path: Array = p.def.path
	var n := path.size()
	var a: Array = path[p.seg]
	var b: Array = path[(p.seg + 1) % n]
	var seg_len := Vector2(b[0] - a[0], b[1] - a[1]).length()
	p.t += dist / maxf(0.01, seg_len)
	while p.t >= 1.0:
		p.t -= 1.0
		p.seg = (p.seg + 1) % n
		a = path[p.seg]
		b = path[(p.seg + 1) % n]
		seg_len = Vector2(b[0] - a[0], b[1] - a[1]).length()
	p.x = a[0] + (b[0] - a[0]) * p.t
	p.z = a[1] + (b[1] - a[1]) * p.t
	var want := atan2(b[0] - a[0], b[1] - a[1])
	p.yaw += angle_difference(p.yaw, want) * minf(1.0, dist * 4.0 + 0.02)


## Walk somebody to a point (the stage decides where); true when there.
func walk_to(p: Person, x: float, z: float, dt: float, speed := 1.5) -> bool:
	var dx := x - p.x
	var dz := z - p.z
	var d := sqrt(dx * dx + dz * dz)
	if d < 0.08:
		if p.clip == "walk":
			play(p, "idle")
		return true
	var st := minf(d, speed * dt)
	p.x += dx / d * st
	p.z += dz / d * st
	p.yaw += angle_difference(p.yaw, atan2(dx, dz)) * minf(1.0, dt * 8.0)
	if p.clip != "walk":
		play(p, "walk")
	p.anim.speed_scale = speed / p.speed
	return false


func face(p: Person, x: float, z: float, dt: float, rate := 4.0) -> void:
	p.yaw += angle_difference(p.yaw, atan2(x - p.x, z - p.z)) * minf(1.0, dt * rate)


func update(dt: float, _t: float, playing: bool) -> void:
	var cam: Camera3D = game.cam
	var pl = game.player
	var fx := -sin(pl.yaw)
	var fz := -cos(pl.yaw)
	for p in list:
		if p.zone != null and not p.zone.group.visible:
			continue
		p.root.position = Vector3(p.x, p.y, p.z)
		p.root.rotation.y = p.yaw
		var w := p.root.global_position
		var dx: float = w.x - pl.x
		var dz: float = w.z - pl.z
		var d2 := dx * dx + dz * dz
		if d2 > 70.0 * 70.0:
			p.root.visible = false
			continue
		if p.ambient and playing:
			# the crowd: once you have looked at one of them and turned away, they are not there when you look back
			var d := sqrt(d2)
			var facing: float = (dx * fx + dz * fz) / maxf(d, 0.001)
			if p.gone:
				p.gone_t -= dt
				if p.gone_t <= 0.0:
					if p.def.has("path"):              # a walker comes back somewhere else on their way
						p.seg = randi() % p.def.path.size()
						p.t = randf()
						_advance(p, 0.0)
						dx = p.x - pl.x
						dz = p.z - pl.z
						d = sqrt(dx * dx + dz * dz)
						facing = (dx * fx + dz * fz) / maxf(d, 0.001)
					if d > 9.0 and (facing < 0.1 or d > 45.0):
						p.gone = false
						p.seen = false
						p.root.position = Vector3(p.x, p.y, p.z)
			elif p.seen:
				if facing < 0.25:
					p.gone = true
					p.gone_t = randf_range(7.0, 16.0)
			elif facing > 0.6 and d < 26.0 and absf(w.y - pl.y) < 3.0:
				p.seen = true
			if p.gone:
				p.root.visible = false
				continue
		p.root.visible = true
		if not p.frozen:
			if p.k == "walk" and p.def.has("path"):
				_advance(p, p.speed * dt)
			p.anim.advance(dt)
		if not p.scan and p.crawl != p.crawl_shown:
			p.crawl_shown = p.crawl
			p.mesh.set_instance_shader_parameter("crawl", p.crawl)
		# the ones who do see you turn their heads
		var want := 1.0 if p.look > 0 else 0.0
		p.look_amt += (want - p.look_amt) * minf(1.0, dt * 3.0)
		if p.head >= 0 and p.look_amt > 0.01:
			var cp := cam.global_position
			var yaw := angle_difference(p.root.global_rotation.y, atan2(cp.x - w.x, cp.z - w.z))
			yaw = clampf(yaw, -1.25, 1.25) * p.look_amt
			var eyes: float = p.info.get("eyes", 1.55 * p.info.get("height", 1.7) / 1.7)
			if p.clip == "sit" and p.info.has("eyesSat"):
				eyes = p.info.eyesSat
			var pitch := clampf(atan2(cp.y - (w.y + eyes), sqrt(d2)), -0.4, 0.4) * p.look_amt
			p.look_yaw += (yaw - p.look_yaw) * minf(1.0, dt * 5.0)
			p.look_pitch += (pitch - p.look_pitch) * minf(1.0, dt * 5.0)
			for pair in [[p.neck, 0.4], [p.head, 0.6]]:
				var bone: int = pair[0]
				if bone < 0:
					continue
				var k: float = pair[1]
				var turn := Quaternion.from_euler(Vector3(-p.look_pitch * k, p.look_yaw * k, 0.0))
				if p.scan:
					# their bones lie any way round, so the turn is made in the body's space and carried into the bone's
					var par := p.skel.get_bone_parent(bone)
					var pg := p.skel.get_bone_global_pose(par).basis.get_rotation_quaternion() if par >= 0 else Quaternion.IDENTITY
					p.skel.set_bone_pose_rotation(bone, pg.inverse() * turn * pg * _clip_rotation(p, bone))
				else:
					p.skel.set_bone_pose_rotation(bone, _clip_rotation(p, bone) * turn)
		# they walk as if you were not there: you are the one who gets out of the way
		if playing and p.bump and d2 < 9.0 and absf(w.y - pl.y) < 1.0:
			game.dyn_colliders.append([w.x - 0.24, w.z - 0.24, w.x + 0.24, w.z + 0.24])


## What the clip that is playing wants a bone's turn to be, now (a pose we set ourselves must not build up frame on frame).
func _clip_rotation(p: Person, bone: int) -> Quaternion:
	var a := p.anim.get_animation(p.clip) if p.clip != "" else null
	if a != null:
		var tr := a.find_track(NodePath("%s:%s" % [p.prefix, p.skel.get_bone_name(bone)]), Animation.TYPE_ROTATION_3D)
		if tr >= 0:
			return a.rotation_track_interpolate(tr, fmod(p.anim.current_animation_position, maxf(a.length, 0.001)))
	return p.skel.get_bone_rest(bone).basis.get_rotation_quaternion()
