extends RefCounted
## The tests, at the end of the dream, in the office behind the lockers. Here the dream stops looking like a dream:
## a windowless room, late 1980s, photographed furniture, one tube and a desk lamp, two adults. Somebody has been
## waiting behind the desk. You sit down; they give you a paper cup of something pink that tastes of bubblegum, then
## headphones, then cards, then photographs, then a board of lights. All of it has been in the dream already: the cards are
## the symbols you were shown on the way (clues.gd), the photographs are what you looked at, the lights are the machine in
## the arcade. Nobody tells you how you did. The door you leave by does:
##
##   wait -> sit -> drink -> tones -> cards -> photos -> lights -> done -> leave
##   -> fail     the door opens onto the same office, and they begin again (loop)
##   -> pass     it opens onto the glass elevator, going down (stages.gd, ride)
##   -> refuse   you would not drink: it opens onto the corridor, and it is morning (stages.gd, school)

# In this room you are in third grade again: your eyes are 1.20 m from the floor standing, and 1.04 m sitting on a
# chair that is too big for you, at a desk whose top is level with your chest. The adults look down at you.
const STAND_LIFT := -0.42
const SEAT_LIFT := -0.58
const LOOK_DESK := Vector2(-0.17, -0.40)       # (you face -z across the desk)
const LOOK_FACE := Vector2(0.0, 0.15)
# the hearing test: [pitch in Hz, loudness]. The last two are not played at all.
const TONES := [[1000.0, 0.30], [500.0, 0.20], [2000.0, 0.13], [4000.0, 0.08], [1000.0, 0.045], [250.0, 0.035], [3000.0, 0.016], [0.0, 0.0], [0.0, 0.0]]
const CARDS := 8                               # seven from the deck; the eighth is blank
const ROUNDS := [3, 4, 5, 6, 7]                # the arcade machine's pattern, a little more of it each time
const PHOTOS := 5                              # the fifth has no right answer
const PASS := 0.70                             # of all the marks there are
const PINK := Color(1.0, 0.42, 0.72)

var g                                          # the game (main.gd)
var st                                         # the stages (stages.gd)
var kit: Node3D
var proctor
var observer
var lamp: SpotLight3D
var drink: MeshInstance3D
var phones: Node3D
var card: Node3D
var board: Node3D
var lamps: Array[StandardMaterial3D] = []
var icons: Array = []
var seat := Vector3.ZERO                       # where you sit
var top := Vector3.ZERO                        # the middle of your desk top
var door := Vector3.ZERO                       # just inside the office door
var room: World.Zone

var phase := ""
var t := 0.0
var step := 0
var sub := ""
var sub_t := 0.0
var gap := 0.0
var ear := 0
var target := 0
var seq: Array = []
var pos := 0
var lit := -1
var lit_t := 0.0
var look := LOOK_FACE
var score := {}
var ending := ""                               # how it is going to end, once they know
var no := 0                                    # how many times you have said no to the drink
var pairs: Array = []                          # the photographs: [[picture, picture, which was first], ...]
var face: MeshInstance3D                       # what is on the card, for when it is turned over
var auto := false                              # test runs: answers by itself
var auto_t := 0.0
var auto_how := ""


func _init(game, stages) -> void:
	g = game
	st = stages
	var s: Dictionary = st.data.office
	room = st.zone("office")
	seat = Vector3(s.seat[0], s.floor, s.seat[2])
	top = Vector3(s.top[0], s.top[1], s.top[2])
	door = Vector3(s.door[0], s.floor, s.door[2])
	for i in 5:
		icons.append(ImageTexture.create_from_image(symbol(i)))
	_build()
	g.ui.form_picked.connect(picked)


# ------------------------------------------------------------------------------------------ things
static func _mat(c: Color, rough := 0.7, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


static func _part(parent: Node3D, mesh: Mesh, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.layers = World.L_DYN
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


static func _cyl(r0: float, r1: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = h
	c.radial_segments = 20
	c.rings = 1
	return c


func _cup(parent: Node3D, at: Vector3, glow := 1.0) -> MeshInstance3D:
	_part(parent, _cyl(0.036, 0.027, 0.085), at + Vector3(0, 0.0425, 0), _mat(Color(0.93, 0.92, 0.88), 0.85, 0.12 * glow))
	return _part(parent, _cyl(0.0335, 0.0335, 0.004), at + Vector3(0, 0.084, 0), _mat(PINK, 0.25, 0.9 * glow))


func _build() -> void:
	kit = Node3D.new()
	kit.name = "tests"
	room.group.add_child(kit)
	# everything is laid out from the middle of the desk top, in the kit's own axes: far from you is -x, your right is -z
	kit.position = top
	kit.rotation.y = -PI / 2.0
	drink = _cup(kit, Vector3(-0.19, 0, -0.17), 0.25)         # (this room has real lamps: nothing needs to glow)
	# headphones, lying flat: a band and two ear cups
	phones = Node3D.new()
	phones.position = Vector3(-0.17, 0, 0.13)
	kit.add_child(phones)
	var dark := _mat(Color(0.07, 0.07, 0.08), 0.5)
	for i in 11:
		var a := PI * i / 10.0
		var seg := _part(phones, _box(0.03, 0.007, 0.016), Vector3(-sin(a) * 0.075, 0.012, cos(a) * 0.075), dark)
		seg.rotation.y = -a
	for zz in [-0.075, 0.075]:
		_part(phones, _cyl(0.04, 0.043, 0.032), Vector3(0.012, 0.016, zz), _mat(Color(0.16, 0.15, 0.14), 0.8))
		_part(phones, _cyl(0.03, 0.03, 0.004), Vector3(0.012, 0.034, zz), dark)
	# the pack the cards come from, and the one in play
	_part(kit, _box(0.066, 0.014, 0.09), Vector3(-0.25, 0.007, 0.0), _mat(Color(0.05, 0.08, 0.3), 0.4))
	card = Node3D.new()
	kit.add_child(card)
	_part(card, _box(0.063, 0.0012, 0.088), Vector3(0, 0.0007, 0), _mat(Color(0.05, 0.08, 0.3), 0.4))
	if ResourceLoader.exists("res://assets/art/card_back.jpg"):       # the printed back
		var back := QuadMesh.new()
		back.size = Vector2(0.063, 0.088)
		back.orientation = PlaneMesh.FACE_Y
		var bm := _mat(Color(0.5, 0.5, 0.56), 0.45)             # under the lamp: white would burn out
		bm.albedo_texture = load("res://assets/art/card_back.jpg")
		_part(card, back, Vector3(0, 0.00135, 0), bm)
	_part(card, _box(0.063, 0.0012, 0.088), Vector3(0, -0.0007, 0), _mat(Color(0.95, 0.94, 0.9), 0.6))
	var fq := QuadMesh.new()                       # the other side: ink, seen when they turn it over
	fq.size = Vector2(0.046, 0.046)
	face = _part(card, fq, Vector3(0, -0.00145, 0), null)
	face.rotation = Vector3(PI / 2.0, 0, 0) + Vector3(0, PI / 2.0, 0)
	face.layers = World.L_FX
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the board of lights
	board = Node3D.new()
	kit.add_child(board)
	_part(board, _box(0.21, 0.014, 0.21), Vector3(0, 0.007, 0), _mat(Color(0.2, 0.2, 0.19), 0.6))
	for i in 9:
		var m := _mat(Color(0.32, 0.22, 0.08), 0.4)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.62, 0.12)
		m.emission_energy_multiplier = 0.05
		lamps.append(m)
		# 1 2 3 across the far side, as the buttons on the form are laid out
		_part(board, _cyl(0.022, 0.024, 0.01), Vector3(-0.062 + 0.062 * (i / 3), 0.018, 0.062 - 0.062 * (i % 3)), m)
	# the same drink turns up earlier, on the table of the family who stop moving
	var food = st.zone("food")
	if food != null and food.def.has("familyTable"):
		var ft: Array = food.def.familyTable
		_cup(food.group, Vector3(ft[0] + 0.16, 0.74, ft[2] - 0.12))
	_light_room()
	_lay()


## The desk lamp: the only light in the room that throws a shadow. (The carpet and walls have it in their bake.)
func _light_room() -> void:
	var l: Dictionary = st.data.office.lamp
	var at := Vector3(l.p[0], l.p[1], l.p[2])
	var to := Vector3(l.to[0], l.to[1], l.to[2])
	lamp = SpotLight3D.new()
	lamp.position = at
	lamp.basis = Basis.looking_at(to - at, Vector3.UP)
	lamp.light_color = Color(1.0, 0.80, 0.58)
	lamp.light_energy = 0.8
	lamp.light_specular = 0.18
	lamp.spot_range = 5.0
	lamp.spot_angle = 58.0
	lamp.spot_angle_attenuation = 0.7
	lamp.spot_attenuation = 1.3
	lamp.shadow_enabled = true
	lamp.shadow_bias = 0.02
	lamp.shadow_normal_bias = 0.6
	lamp.shadow_blur = 1.6
	lamp.light_size = 0.05
	lamp.light_cull_mask = World.L_DYN
	lamp.light_bake_mode = Light3D.BAKE_DISABLED
	room.group.add_child(lamp)
	# what the lit desk top throws back up into the faces of the two adults (and only theirs)
	var bounce := OmniLight3D.new()
	bounce.position = top + Vector3(0.0, 0.10, -0.45)
	bounce.light_color = Color(1.0, 0.88, 0.72)
	bounce.light_energy = 0.42
	bounce.light_specular = 0.1
	bounce.omni_range = 3.4
	bounce.omni_attenuation = 1.2
	bounce.shadow_enabled = false
	bounce.light_cull_mask = World.L_FACE
	bounce.light_bake_mode = Light3D.BAKE_DISABLED
	room.group.add_child(bounce)
	# the bulb itself
	var lm = room.models.get("desk_lamp_arm_01")
	if lm != null:
		for c in lm.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
				if m != null and String(m.resource_name).ends_with("_light"):
					var b := m.duplicate() as BaseMaterial3D
					b.emission_enabled = true
					b.emission = Color(1.0, 0.78, 0.5)
					b.emission_energy_multiplier = 9.0
					mi.set_surface_override_material(i, b)
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# How the stand-ins are dressed if the two adults' own files are missing (see people.gd make_real): photographed cloth, 1989.
const PROCTOR := {
	"skin": { "tint": Color(0.78, 0.58, 0.49), "rough": 0.52 },
	"hair": { "tint": Color(0.20, 0.15, 0.12), "curl": 0.85, "rough": 0.55, "bump": 1.4 },
	"top": { "fabric": "wool_boucle", "scale": 1.5, "rough": 0.9, "fuzz": 0.35, "bump": 1.2 },
	"bottom": { "fabric": "poly_wool_herringbone", "tint": Color(0.16, 0.15, 0.17), "rough": 0.85, "fuzz": 0.2 },
	"shoes": { "fabric": "brown_leather", "tint": Color(0.10, 0.06, 0.045), "rough": 0.45 },
}
const OBSERVER := {
	"skin": { "tint": Color(0.74, 0.55, 0.45), "rough": 0.55 },
	"hair": { "tint": Color(0.28, 0.26, 0.25), "curl": 0.0, "rough": 0.4 },
	"top": { "fabric": "cotton_jersey", "tint": Color(0.60, 0.65, 0.72), "rough": 0.8, "fuzz": 0.12, "bump": 1.6 },
	"bottom": { "fabric": "poly_wool_herringbone", "tint": Color(0.20, 0.17, 0.14), "rough": 0.88, "fuzz": 0.25, "bump": 1.3 },
	"shoes": { "fabric": "brown_leather", "tint": Color(0.035, 0.03, 0.03), "rough": 0.35 },
}


## Put everything back as it was before you sat down.
func _lay() -> void:
	drink.visible = true
	phones.visible = true
	card.visible = false
	card.rotation = Vector3.ZERO
	board.visible = false
	if lamp != null: lamp.light_energy = 0.8
	_light(-1)


func _light(i: int) -> void:
	lit = i
	for k in lamps.size():
		lamps[k].emission_energy_multiplier = 5.0 if k == i else 0.05
	g.ui.form_light(i)


## The five things that can be on a card, drawn rather than typed so that they look the same on every machine.
static func symbol(i: int, n := 48) -> Image:
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var star := PackedVector2Array()
	for k in 10:
		var a := -PI / 2.0 + k * PI / 5.0
		star.append(Vector2(cos(a), sin(a)) * (0.8 if k % 2 == 0 else 0.34))
	for y in n:
		for x in n:
			var p := (Vector2(x + 0.5, y + 0.5) / n - Vector2(0.5, 0.5)) * 2.0
			var d := 1.0                                   # distance to the ink, in the same units
			match i:
				0: d = absf(p.length() - 0.62) - 0.07
				1: d = minf(maxf(absf(p.x) - 0.09, absf(p.y) - 0.7), maxf(absf(p.y) - 0.09, absf(p.x) - 0.7))
				2:
					for k in 3:
						d = minf(d, maxf(absf(p.x + (k - 1) * 0.42 - sin(p.y * 4.2) * 0.1) - 0.07, absf(p.y) - 0.72))
				3: d = absf(maxf(absf(p.x), absf(p.y)) - 0.6) - 0.07
				4: d = -0.05 if Geometry2D.is_point_in_polygon(p, star) else 0.05
			im.set_pixel(x, y, Color(0, 0, 0, clampf(0.5 - d * n * 0.5, 0.0, 1.0)))
	return im


# ------------------------------------------------------------------------------------------- state
func reset() -> void:
	phase = ""
	sub = ""
	score = {}
	ending = ""
	no = 0
	auto = false
	g.ui.form_hide()
	_lay()


## Coming into the office: they are already there.
func enter(o: Dictionary) -> void:
	reset()
	phase = "wait"
	cast()
	_stand_proctor()
	if o.has("test"):
		g.player.x = seat.x
		g.player.z = seat.z
		sit()
		jump(String(o.test))


## The two adults, in their chairs.
func cast() -> void:
	var s: Dictionary = st.data.office
	if proctor == null:
		# the teacher and the man from the government: the only two people in the dream with faces
		proctor = g.folk.spawn_scan("teacher", { "p": [s.proctor[0], s.proctor[2] - 0.12], "yaw": 0.0, "y": seat.y }, room)
		observer = g.folk.spawn_scan("agent", { "p": [s.observer[0], s.observer[2]], "yaw": s.observer_yaw, "y": seat.y }, room)
		if proctor == null:                        # their files are missing: the faceless stand-ins, dressed for 1989
			proctor = g.folk.spawn({ "who": "woman_b", "p": [s.proctor[0], s.proctor[2]], "k": "sit", "yaw": 0.0, "y": seat.y }, room)
			g.folk.make_real(proctor, PROCTOR)
		if observer == null:
			observer = g.folk.spawn({ "who": "man_a", "p": [s.observer[0], s.observer[2]], "k": "sit", "yaw": s.observer_yaw, "y": seat.y }, room)
			g.folk.make_real(observer, OBSERVER)
		for q in [proctor, observer]:
			if q != null:
				q.bump = false                     # their chairs are in the way already


func _stand_proctor() -> void:
	if proctor == null:
		return
	proctor.look = 1
	if observer != null:
		observer.look = 1
		observer.y = seat.y


func go(name: String) -> void:
	phase = name
	t = 0.0
	step = 0
	sub = "start"
	sub_t = 0.0


## For test runs and for skipping ahead: --o.test=drink|tones|cards|lights|done|loop
func jump(name: String) -> void:
	if phase == "wait":
		sit()
	g.player.x = seat.x
	g.player.z = seat.z
	g.player.yaw = LOOK_DESK.x
	g.player.pitch = LOOK_DESK.y
	g.fx.lift = SEAT_LIFT
	g.clear_messages()
	g.ui.form_hide()
	drink.visible = name == "drink"
	if name.begins_with("auto"):                   # auto, auto_pass, auto_fail, auto_refuse
		auto = true
		auto_how = name.trim_prefix("auto").trim_prefix("_")
		go("sit")
	elif name == "loop":
		loop_now()
	else:
		go(name if name in ["drink", "tones", "cards", "photos", "lights", "done"] else "drink")


func sit() -> void:
	g.lock_move = true
	g.lock_look = true
	g.set_free_mouse(true)
	g.clear_messages()
	g.audio.play("sfx_chair", 1.0)
	go("sit")
	look = LOOK_FACE


## How you did, as marks out of all the marks there were: a tone heard, a card, a photograph, a light remembered.
## Hearing one that was not there costs one.
func marks() -> Array:
	var got := 0
	var most := 0
	if score.has("tones"):
		got += maxi(0, score.tones - score.ghosts)
		most += TONES.size() - 2
	if score.has("cards"):
		got += score.cards
		most += CARDS - 1
	if score.has("photos"):
		got += score.photos
		most += score.photos_of
	if score.has("lights"):
		got += score.lights
		most += ROUNDS[-1]
	return [got, most]


func passed() -> bool:
	var m := marks()
	return m[1] > 0 and float(m[0]) / m[1] >= PASS


func result_line() -> String:
	var parts: Array = []
	if score.has("tones"): parts.append("hearing %d of %d" % [score.tones, TONES.size() - 2])
	if score.has("cards"): parts.append("cards %d of %d" % [score.cards, CARDS - 1])
	if score.has("photos"): parts.append("photographs %d of %d" % [score.photos, score.photos_of])
	if score.has("lights"): parts.append("lights %d of %d" % [score.lights, ROUNDS[-1]])
	return " · ".join(parts)


# ------------------------------------------------------------------------------------------ answers
func picked(i: int) -> void:
	if g.paused or g.mode != "play":
		return
	match phase:
		"drink":
			if sub == "ask" and i == 1:
				no += 1
				sub = "no"
				sub_t = 0.0
				g.ui.form_enable(false)
				g.audio.play("sfx_pencil", 1.0, 1.0, 0.2)
			elif sub == "ask":
				sub = "drunk"
				sub_t = 0.0
				drink.visible = false
				g.audio.play("sfx_gulp", 1.0)
				g.audio.play("sfx_cup", 1.0, 1.0, 3.2)
				g.ui.form_hide()
				g.say("it tastes like bubblegum.", 4.0)
				g.say("you have had this before.", 4.5)
		"tones":
			if sub == "listen":
				if TONES[step][0] > 0.0:
					if i == ear: score.tones += 1
				else:
					score.ghosts += 1
				_next_tone()
			elif sub == "gap":
				score.early += 1
		"cards":
			if sub == "pick":
				var right: bool = step < CARDS - 1 and i == target
				if right:
					score.cards += 1
				g.ui.form_enable(false)
				# they turn it over: it says what it was, and that is all anybody says
				sub = "turn"
				sub_t = 0.0
				g.audio.play("sfx_pencil", 1.0)
				g.audio.play("sfx_card", 1.0, 1.0, 0.3)
				if step == CARDS - 1:
					g.say("the last one is blank.", 4.5)
		"photos":
			if sub == "pick" and i < 2:
				if step < pairs.size() - 1 and i == pairs[step][2]:
					score.photos += 1
				g.ui.form_enable(false)
				g.audio.play("sfx_pencil", 1.0)
				sub = "next"
				sub_t = 0.0
				if step == pairs.size() - 1:
					g.say("one of them is this room. you had not been in this room.", 5.5)
		"lights":
			if sub == "repeat" and lit < 0:
				_light(i)
				lit_t = 0.22
				g.audio.play("synth_ding", 0.35, 0.7 + 0.07 * i)
				if i == seq[pos]:
					pos += 1
					if pos == seq.size():
						score.lights = maxi(score.lights, seq.size())
						sub = "between"
						sub_t = 0.0
						g.ui.form_enable(false)
				else:
					g.audio.play("synth_thud", 0.35)
					sub = "between"
					sub_t = 0.0
					g.ui.form_enable(false)


## Keys: 1-9 for whatever is on the form, A/D or the arrows for an ear.
func key(code: int) -> bool:
	if phase not in ["drink", "tones", "cards", "photos", "lights"]:
		return false
	var n := -1
	if code >= KEY_1 and code <= KEY_9: n = code - KEY_1
	elif code >= KEY_KP_1 and code <= KEY_KP_9: n = code - KEY_KP_1
	if phase == "tones":
		if code == KEY_A or code == KEY_LEFT: n = 0
		elif code == KEY_D or code == KEY_RIGHT: n = 1
		elif n > 1: n = -1
	elif phase == "drink":
		n = 0 if (code == KEY_E or code == KEY_SPACE or n == 0) else (1 if n == 1 or code == KEY_N else -1)
	elif phase == "photos":
		if code == KEY_A or code == KEY_LEFT: n = 0
		elif code == KEY_D or code == KEY_RIGHT: n = 1
		elif n > 1: n = -1
	elif phase == "cards" and n > 4:
		n = -1
	if n < 0:
		return false
	picked(n)
	return true


func pad(button: int) -> bool:
	if phase != "tones" and phase != "photos":
		return false
	if button == JOY_BUTTON_LEFT_SHOULDER or button == JOY_BUTTON_DPAD_LEFT: picked(0)
	elif button == JOY_BUTTON_RIGHT_SHOULDER or button == JOY_BUTTON_DPAD_RIGHT: picked(1)
	else: return false
	return true


func _next_tone() -> void:
	step += 1
	sub = "gap"
	sub_t = 0.0
	gap = randf_range(1.7, 3.6)
	if step == TONES.size() - 1: g.say_once("tone_g", "you are not sure there was a sound that time.", 5.0)
	if step >= TONES.size():
		sub = "end"
		g.ui.form_hide()
	else:
		g.ui.form_note("Tone %d of %d      A / D, or the arrow keys" % [step + 1, TONES.size()])


# ------------------------------------------------------------------------------------------- update
## Each frame while the school is the stage. Returns what the room should sound like.
func update(dt: float) -> Dictionary:
	var p = g.player
	t += dt
	sub_t += dt
	var quiet := 0.0                               # 1 with the headphones on
	if lit_t > 0.0:
		lit_t -= dt
		if lit_t <= 0.0: _light(-1)
	if auto:
		_auto(dt)

	if phase == "wait":
		if t > 1.2:
			g.say_once("proc0", "there is a chair for you. they have been waiting.", 5.5)
		if st.dist(p.x, p.z, seat.x, seat.z) < 1.5:
			g.prompt("sit down", sit)
		else:
			g.prompt("")
		return {}

	if phase in ["sit", "drink", "refused", "tones", "cards", "photos", "lights", "done"]:
		# held in your chair, looking where the test is
		var k := minf(1.0, dt * 3.0)
		p.x += (seat.x - p.x) * k
		p.z += (seat.z - p.z) * k
		p.yaw += angle_difference(p.yaw, look.x) * minf(1.0, dt * 2.2)
		p.pitch += (look.y - p.pitch) * minf(1.0, dt * 2.2)
		g.fx.lift += (SEAT_LIFT - g.fx.lift) * k
		g.sync()

	match phase:
		"sit":
			if t > 1.6 and sub == "start":
				sub = "said"
				g.voice("\u201cthere you are.\u201d", 2.6, "voice_there")
			if t > 4.6:
				go("drink")
		"drink":
			if sub == "start":
				sub = "ask"
				look = LOOK_DESK
				g.voice("\u201cdrink this first.\u201d", 3.0, "voice_drink")
				g.audio.play("sfx_cup", 1.0, 1.0, 1.7)
				g.ui.form("Step 1 of 5", "Drink it.", [["Drink", null], ["No, thank you", null]], 2, true)
			elif sub == "no" and sub_t > 1.0:
				# they do not make you. they only wait
				sub = "wait"
				look = LOOK_FACE
				if no == 1: g.voice("\u201cit is only a drink.\u201d", 3.0, "voice_only")
				elif no == 2: g.voice("\u201ceveryone drinks it.\u201d", 3.0, "voice_everyone")
				else:
					g.ui.form_hide()
					go("refused")
			elif sub == "wait" and sub_t > 4.2:
				sub = "ask"
				look = LOOK_DESK
				g.ui.form_note("They are waiting." if no == 1 else "They will not ask again.")
				g.ui.form_enable(true)
			elif sub == "drunk":
				var f := minf(1.0, sub_t / 5.0)
				g.set_grade({ "tint": [1.03 + 0.02 * f, 1.0 - 0.03 * f, 0.93 + 0.07 * f], "warp": 0.04 * f, "sat": 1.0 + 0.1 * f, "bloom": 0.35 + 0.15 * f })
				if sub_t > 7.0:
					go("tones")
		"refused":
			look = LOOK_FACE
			lamp.light_energy = lerpf(0.8, 0.25, minf(1.0, t / 5.0))
			if sub == "start" and t > 0.6:
				sub = "a"
				g.voice("\u201cthat\u2019s a shame.\u201d", 3.0, "voice_shame")
			elif sub == "a" and t > 4.4:
				sub = "b"
				g.audio.play("sfx_pencil", 1.0)
				g.say("the man in black closes his folder.", 4.5)
			elif sub == "b" and t > 8.6:
				ending = "refuse"
				_let_go()
		"tones":
			quiet = minf(1.0, maxf(0.0, t - 2.0))
			if sub == "start":
				sub = "on"
				look = LOOK_FACE
				score["tones"] = 0
				score["ghosts"] = 0
				score["early"] = 0
				g.voice("\u201cput these on. tell me which ear.\u201d", 3.6, "voice_phones")
			elif sub == "on" and t > 2.2:
				phones.visible = false
				g.audio.play("sfx_phones", 1.0)
				g.audio.play("sfx_tape", 1.0, 1.0, 1.7)
				look = LOOK_DESK
				g.ui.form("Step 2 of 5 - Hearing", "Which ear did you hear it in?", [["< Left", null], ["Right >", null]], 2, false)
				step = -1
				_next_tone()
			elif sub == "gap" and sub_t > gap:
				sub = "listen"
				sub_t = 0.0
				ear = randi() % 2
				if TONES[step][0] > 0.0:
					g.audio.tone(TONES[step][0], -1.0 if ear == 0 else 1.0, TONES[step][1])
			elif sub == "listen" and sub_t > 3.4:
				_next_tone()
			elif sub == "end":
				quiet = maxf(0.0, 1.0 - sub_t)
				if sub_t > 0.8 and not phones.visible:
					phones.visible = true
					g.audio.play("sfx_phones", 0.8)
					look = LOOK_FACE
					g.voice("\u201cgood.\u201d", 2.2, "voice_good")
				if sub_t > 3.6:
					go("cards")
		"cards":
			if sub == "start":
				sub = "intro"
				score["cards"] = 0
				g.voice("\u201ci am looking at a card. tell me what is on it.\u201d", 4.6, "voice_card")
			elif sub == "intro" and sub_t > 3.0:
				look = LOOK_DESK
				var b: Array = []
				for i in 5: b.append(["", icons[i]])
				g.ui.form("Step 3 of 5 - Cards", "What is on the card?", b, 5, true)
				if g.stages.clues.found.size() > 1:
					g.say("you have been shown these. in this order.", 5.0)
				g.ui.form_enable(false)
				sub = "deal"
				sub_t = 0.0
				g.audio.play("sfx_card", 1.0, 1.0, 0.25)
			elif sub == "deal":
				card.visible = true
				card.rotation = Vector3.ZERO
				face.visible = step < CARDS - 1
				if face.visible: face.material_override = g.stages.clues.ink(g.stages.clues.deck[step], Color(0.02, 0.02, 0.03))
				card.position = Vector3(lerpf(-0.25, 0.06, st.smooth(0.0, 0.6, sub_t)), 0.006, 0.0)
				if sub_t > 0.75:
					sub = "pick"
					target = g.stages.clues.deck[step] if step < CARDS - 1 else -1
					g.ui.form_note("Card %d of %d      keys 1 to 5" % [step + 1, CARDS])
					g.ui.form_enable(true)
			elif sub == "turn":
				card.rotation.z = PI * st.smooth(0.3, 1.2, sub_t)
				card.position.y = 0.006 + 0.04 * sin(PI * st.smooth(0.3, 1.2, sub_t))
				if sub_t > (2.3 if step < CARDS - 1 else 4.5):
					sub = "take"
					sub_t = 0.0
			elif sub == "take":
				card.position.x = lerpf(0.06, -0.25, st.smooth(0.15, 0.7, sub_t))
				if sub_t > 0.85:
					card.visible = false
					step += 1
					if step == 3: g.say_once("card_w", "they write something down each time. they do not say what.", 5.5)
					if step >= CARDS:
						g.ui.form_hide()
						go("photos")
					else:
						sub = "deal"
						g.audio.play("sfx_card", 1.0, 1.0, 0.25)
						sub_t = 0.0
		"photos":
			if sub == "start":
				pairs = _pairs()
				if pairs.size() < 3:                   # nothing was kept to show (a picked-up dream, a test run)
					go("lights")
				else:
					sub = "intro"
					score["photos"] = 0
					score["photos_of"] = pairs.size() - 1
					look = LOOK_FACE
					g.voice("\u201clook at these two. which one did you see first?\u201d", 4.4, "voice_first")
			elif sub == "intro" and sub_t > 3.6:
				_photo()
			elif sub == "next" and sub_t > (1.0 if step < pairs.size() - 1 else 5.0):
				step += 1
				if step >= pairs.size():
					g.ui.form_hide()
					go("lights")
				else:
					_photo()
		"lights":
			if sub == "start":
				sub = "intro"
				score["lights"] = 0
				look = LOOK_FACE
				g.voice("\u201cwatch the lights. then show me.\u201d", 3.8, "voice_lights")
			elif sub == "intro":
				board.visible = sub_t > 1.2
				board.position = Vector3(lerpf(-0.42, -0.04, st.smooth(1.2, 2.2, sub_t)), 0.004, 0.0)
				if sub_t > 2.4:
					look = LOOK_DESK
					var b: Array = []
					for i in 9: b.append([str(i + 1), null])
					g.ui.form("Step 5 of 5 - Lights", "Watch.", b, 3, true)
					_round()
			elif sub == "show":
				# one lamp at a time: on for 0.45 s, off for 0.2
				var i := int((sub_t - 0.7) / 0.65)
				var on := sub_t > 0.7 and fmod(sub_t - 0.7, 0.65) < 0.45 and i < seq.size()
				var want: int = seq[i] if on else -1
				if want != lit:
					_light(want)
					if want >= 0: g.audio.play("synth_ding", 0.35, 0.7 + 0.07 * want)
				if sub_t > 0.7 + 0.65 * seq.size():
					sub = "repeat"
					pos = 0
					g.ui.form_text("Now you.")
					g.ui.form_enable(true)
			elif sub == "between" and sub_t > 1.3:
				step += 1
				if step >= ROUNDS.size():
					g.ui.form_hide()
					go("done")
				else:
					_round()
		"done":
			look = LOOK_FACE
			board.position.x = lerpf(-0.04, -0.42, st.smooth(0.0, 0.9, t))
			board.visible = t < 0.9
			if sub == "start" and t > 1.0:
				sub = "a"
				g.voice("\u201cthat\u2019s all for today.\u201d", 3.0, "voice_all")
			elif sub == "a" and t > 4.6:
				sub = "b"
				ending = "pass" if passed() else "fail"
				if ending == "pass":
					g.voice("\u201cthis one.\u201d", 3.0, "voice_this_one")
					g.say("it is the first thing the man in black has said.", 4.5)
				else:
					g.voice("\u201cyou did very well. you always do.\u201d", 4.0, "voice_well")
			elif sub == "b" and t > 9.0:
				_let_go()
		"leave":
			g.fx.lift += (STAND_LIFT - g.fx.lift) * minf(1.0, dt * 2.5)
			if st.dist(p.x, p.z, door.x, door.z) < 1.1:
				g.prompt("leave", leave_now)
			else:
				g.prompt("")
		"loop":
			g.set_grade({ "exposure": maxf(1.7, 3.0 - 0.1 * t), "sat": maxf(0.25, 1.0 - 0.07 * t), "warp": 0.04 + 0.01 * t })
			if sub == "start" and t > 2.4:
				sub = "a"
				g.voice("\u201clet\u2019s begin again.\u201d", 4.5, "voice_again")
			elif sub == "a" and t > 4.2:
				sub = "b"
				g.say("this was never a dream.", 4.2)
				g.say("it is a memory.", 5.0)
			elif sub == "b" and t > 13.0:
				sub = "out"
				g.fade(1.0, Color.BLACK, 2600)
				g.after(2.9, g.end_dream.bind("fail"))
	if quiet > 0.0:
		return { "hum": 0.55 - 0.5 * quiet, "clock": 0.85 - 0.75 * quiet, "air": 0.12 * (1.0 - quiet) }
	if phase == "loop":
		return { "tones": 0.5, "clock": 1.0 }
	return {}


## A test run sits the tests by itself: every tone right, every other card right, one slip in the last round of lights.
func _auto(dt: float) -> void:
	auto_t += dt
	if auto_t < 0.5:
		return
	if phase == "drink" and sub == "ask": picked(1 if auto_how == "refuse" else 0)
	elif phase == "tones" and sub == "listen" and TONES[step][0] > 0.0: picked(ear)
	elif phase == "cards" and sub == "pick": picked(maxi(target, 0) if auto_how != "fail" else (target + 1) % 5)
	elif phase == "lights" and sub == "repeat" and lit < 0:
		picked((seq[pos] + 1) % 9 if auto_how == "fail" and pos == 2 else seq[pos])
	elif phase == "photos" and sub == "pick": picked(pairs[step][2] if auto_how != "fail" else 1 - pairs[step][2])
	elif phase == "leave" and t > 1.0: leave_now()
	else: return
	auto_t = 0.0


## You can stand up now.
func _let_go() -> void:
	g.say("you can go.", 3.5)
	g.lock_move = false
	g.lock_look = false
	g.set_free_mouse(false)
	g.player.z = seat.z + 0.35
	go("leave")


## Through the door, to wherever it goes this time.
func leave_now() -> void:
	match ending:
		"pass", "refuse":
			g.lock_move = true
			g.prompt("")
			g.audio.play("sfx_door_office", 1.0)
			g.fade(1.0, Color.BLACK, 500)
			var how := ending
			g.after(1.1, func() -> void:
				if g.stage_name == "office":
					if how == "pass": g.go_stage("ride", { "down": true })
					else: g.go_stage("school", { "wake": true }))
		_:
			ending = "fail"
			loop_now()


## The photographs: pairs of things you looked at in different places, and which of the two came first. The last pair is
## this room and somewhere at the start: whichever you say, you had not been in this room yet. Had you?
func _pairs() -> Array:
	var all: Array = g.stages.pictures()
	var out := []
	var tries := 0
	while all.size() >= 4 and out.size() < PHOTOS - 1 and tries < 60:
		tries += 1
		var a: int = randi() % all.size()
		var b: int = randi() % all.size()
		if a == b or all[a].stage == all[b].stage or out.any(func(q) -> bool: return q[3] == [mini(a, b), maxi(a, b)]):
			continue
		var x: int = mini(a, b)
		var y: int = maxi(a, b)
		var flip := randi() % 2 == 0
		out.append([all[y].tex if flip else all[x].tex, all[x].tex if flip else all[y].tex, 1 if flip else 0, [x, y]])
	if out.size() >= 2:
		g.stages.snap_office()
		out.append([all[0].tex, g.stages.office_view.get_texture(), 1, []])
	return out


func _photo() -> void:
	look = LOOK_DESK
	var px := Vector2(214, 124)
	g.ui.form("Step 4 of 5 - Photographs", "Which one did you see first?", [["", pairs[step][0], px], ["", pairs[step][1], px]], 1, true)
	g.ui.form_note("Pair %d of %d      keys 1 and 2" % [step + 1, pairs.size()])
	sub = "pick"
	sub_t = 0.0
	g.audio.play("sfx_card", 1.0)


func _round() -> void:
	seq = g.stages.clues.pattern.slice(0, ROUNDS[step])
	sub = "show"
	sub_t = 0.0
	g.ui.form_text("Watch.")
	g.ui.form_note("Round %d of %d      keys 1 to 9" % [step + 1, ROUNDS.size()])
	g.ui.form_enable(false)


## You go out by the door. It is the door in.
func loop_now() -> void:
	var p = g.player
	g.lock_move = true
	g.lock_look = false
	g.set_free_mouse(false)
	g.ui.form_hide()
	g.clear_messages()
	g.fade(1.0, Color.BLACK, 0)
	g.fade(0.0, Color.BLACK, 500)
	p.x = door.x
	p.z = door.z
	p.yaw = -0.5
	p.pitch = -0.04
	p.vx = 0.0
	p.vz = 0.0
	g.fx.lift = STAND_LIFT
	g.sync()
	_lay()
	_stand_proctor()
	g.prompt("")
	if observer != null:
		observer.y = seat.y - 40.0                 # one thing is different every time: his chair is empty
	g.say("the door opens onto the same office. his chair is empty.", 5.0)
	go("loop")
