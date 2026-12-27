extends Node
## Pictures that hang in the dream: backlit advertising posters between the mall's shop fronts, and the papers
## pinned to the cork board in the office. The pictures are in assets/art/ (see tools/make_art.py). None has words.

const DIR := "res://assets/art/"
# the piers between shop openings: x along the concourse, which side (+1 north shops, -1 south), picture
const POSTERS := [
	[-37.25, 1, "poster_perfume"], [-28.5, 1, "poster_family"], [-19.75, 1, "poster_drink"],
	[-37.25, -1, "poster_watch"], [-28.5, -1, "poster_wave"], [-19.75, -1, "poster_sneaker"],
	[19.75, 1, "poster_wave"], [19.75, -1, "poster_family"],
]
# the cork board: across (0 left to 1 right), up (0 to 1), picture, width (m), tilt (rad)
const PINS := [
	[0.13, 0.74, "pin_wave", 0.27, 0.03], [0.38, 0.72, "pin_family", 0.20, -0.04], [0.62, 0.75, "pin_mall", 0.27, 0.02], [0.85, 0.72, "pin_stars", 0.20, -0.02],
	[0.12, 0.26, "pin_door", 0.20, -0.03], [0.37, 0.27, "pin_trolley", 0.27, 0.04], [0.63, 0.25, "pin_photo", 0.25, -0.05], [0.84, 0.27, "pin_plan", 0.26, 0.02],
]

var game


func _tex(name: String) -> Texture2D:
	return load(DIR + name + ".jpg") if ResourceLoader.exists(DIR + name + ".jpg") else null


func _quad(w: float, h: float, m: Material, layers: int) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.layers = layers
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mi


func build() -> void:
	var zones: Dictionary = game.world.zones
	# ---- the mall: light boxes
	for p in POSTERS:
		var t := _tex(p[2])
		var z = zones.get("cw" if p[0] < 0.0 else "ce")
		if t == null or z == null:
			continue
		var side: float = p[1]
		var holder := Node3D.new()
		holder.position = Vector3(p[0], 1.9, -side * (5.0 - 0.19))
		holder.rotation.y = 0.0 if side > 0.0 else PI
		z.group.add_child(holder)
		var frame := StandardMaterial3D.new()
		frame.albedo_color = Color(0.05, 0.05, 0.055)
		frame.metallic = 0.6
		frame.roughness = 0.4
		holder.add_child(_quad(1.14, 1.50, frame, World.L_FX))
		var m := StandardMaterial3D.new()                 # lit from behind
		m.albedo_color = Color.BLACK
		m.emission_enabled = true
		m.emission_texture = t
		m.emission = Color.BLACK
		m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		m.emission_energy_multiplier = 1.15
		m.roughness = 0.25
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var pic := _quad(1.05, 1.40, m, World.L_FX)
		pic.position.z = 0.006
		holder.add_child(pic)
	# ---- the office: the cork board on the east wall
	var room = zones.get("office")
	if room != null:
		var board := Node3D.new()
		# the board's middle (see build_office in blender/zones_c.py): on the wall at x 6.13, y 0.8 to 2.1, 1.0 to 1.9 up
		board.position = Vector3(300.0 + 6.105, 1.45, 305.0 - 1.45)
		board.rotation.y = -PI / 2.0
		room.group.add_child(board)
		var i := 0
		for p in PINS:
			var t := _tex(p[2])
			if t == null:
				continue
			var m := StandardMaterial3D.new()
			m.albedo_texture = t
			m.roughness = 0.92
			m.metallic_specular = 0.2
			var w: float = p[3]
			var mi := _quad(w, w * t.get_height() / t.get_width(), m, World.L_DYN)
			mi.position = Vector3((p[0] - 0.5) * 1.3, (p[1] - 0.5) * 0.9, 0.002 + 0.0006 * i)
			mi.rotation.z = p[4]
			board.add_child(mi)
			var pin := MeshInstance3D.new()             # a drawing pin
			var s := SphereMesh.new()
			s.radius = 0.006
			s.height = 0.008
			pin.mesh = s
			var pm := StandardMaterial3D.new()
			pm.albedo_color = [Color(0.75, 0.1, 0.1), Color(0.1, 0.25, 0.7), Color(0.85, 0.7, 0.1), Color(0.1, 0.5, 0.2)][i % 4]
			pm.roughness = 0.3
			pin.material_override = pm
			pin.layers = World.L_DYN
			pin.position = Vector3(0.0, w * t.get_height() / t.get_width() * 0.5 - 0.015, 0.004)
			mi.add_child(pin)
			i += 1
