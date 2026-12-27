extends RefCounted
## The other side of it. After the first dream, one of the doors in the staff hallway has a red lamp over it. Behind it is a
## small dark room with a bank of monitors. They show what you looked at on the way here. The big one shows the office, from
## the camera in the corner of its ceiling, and the chair the child sits in is empty. So is the one in front of the monitors.

const Tests := preload("res://native/tests.gd")
const AT := Vector3(400.0, 0.0, 400.0)
const W := 2.3                                    # half its width
const D := 2.6                                    # half its depth (you come in at +z, the monitors are at -z)
const H := 2.45
const SEAT := Vector3(0.0, 0.0, -0.55)

var g
var st
var room: Node3D
var screens: Array[ShaderMaterial] = []
var big: ShaderMaterial
var child
var glow: Array[OmniLight3D] = []
var t := 0.0
var sat := -1.0
var lift := 0.0


func _init(game, stages) -> void:
	g = game
	st = stages


func _build() -> void:
	var w: World = g.world
	room = Node3D.new()
	room.position = AT
	w.add_child(room)
	var felt: Material = w.live_material("watch_wall", Color("3a3630"), 0.0, 0.95, { "detail": Vector4(0.25, 0.1, 0.004, 5) })
	var tile: Material = w.live_material("watch_ceiling", Color("5a564c"), 0.0, 0.95, { "detail": Vector4(0.25, 0.1, 0.002, 12) })
	var rug: Material = w.live_material("watch_floor", Color("28262a"), 0.0, 0.98, { "detail": Vector4(0.4, 0.1, 0.004, 60) })
	var steel: Material = w.live_material("watch_steel", Color("4a4c4e"), 0.4, 0.45, { "detail": Vector4(0.1, 0.2, 0.0004, 8) })
	var black: Material = w.live_material("watch_case", Color("121213"), 0.0, 0.5, { "detail": Vector4(0.1, 0.2, 0.0006, 30) })
	var wood: Material = w.live_material("watch_desk", Color("4b3321"), 0.0, 0.42, { "detail": Vector4(0.35, 0.2, 0.0006, 4) })
	var part := func(size: Vector3, at: Vector3, m: Material) -> MeshInstance3D: return Tests._part(room, Tests._box(size.x, size.y, size.z), at, m)
	part.call(Vector3(W * 2, 0.1, D * 2), Vector3(0, -0.05, 0), rug)
	part.call(Vector3(W * 2, 0.1, D * 2), Vector3(0, H + 0.05, 0), tile)
	for sx in [-1, 1]: part.call(Vector3(0.1, H, D * 2), Vector3(sx * (W + 0.05), H / 2, 0), felt)
	for sz in [-1, 1]: part.call(Vector3(W * 2, H, 0.1), Vector3(0, H / 2, sz * (D + 0.05)), felt)
	for x in [-1.53, -0.77, 0.0, 0.77, 1.53]:            # battens on the walls
		for sz in [-1, 1]: part.call(Vector3(0.03, H, 0.02), Vector3(x, H / 2, sz * (D - 0.01)), black)
	part.call(Vector3(0.92, 2.06, 0.06), Vector3(1.1, 1.03, D - 0.03), steel)
	# the desk, with nothing on it that is yours
	part.call(Vector3(3.3, 0.05, 0.75), Vector3(0, 0.74, -1.62), wood)
	for sx in [-1, 1]: part.call(Vector3(0.5, 0.72, 0.68), Vector3(sx * 1.38, 0.36, -1.62), steel)
	part.call(Vector3(2.4, 0.09, 0.30), Vector3(0, 0.81, -1.78), black)                      # the switches
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 40:
		var k := Clues.flat([Color(0.5, 0.48, 0.42), Color(0.35, 0.05, 0.04), Color(0.3, 0.3, 0.3), Color(0.6, 0.45, 0.1)][rng.randi() % 4], 0.5)
		if rng.randf() < 0.2:
			k.emission_enabled = true
			k.emission = k.albedo_color
			k.emission_energy_multiplier = 1.4
		part.call(Vector3(0.035, 0.012, 0.022), Vector3(-1.12 + (i % 20) * 0.118, 0.861, -1.84 + 0.09 * int(i / 20.0)), k)
	var paper := Clues.flat(Color(0.78, 0.75, 0.68), 0.9)
	part.call(Vector3(0.22, 0.006, 0.30), Vector3(-0.42, 0.768, -1.42), paper).rotation.y = 0.14
	part.call(Vector3(0.008, 0.008, 0.17), Vector3(-0.24, 0.772, -1.40), Clues.flat(Color(0.7, 0.45, 0.08), 0.5)).rotation.y = -0.4
	var cup := Tests._part(room, Tests._cyl(0.036, 0.027, 0.085), Vector3(0.52, 0.808, -1.40), paper)
	Tests._part(cup, Tests._cyl(0.033, 0.033, 0.004), Vector3(0, 0.04, 0), Clues.flat(Clues.PINK, 0.2))
	# your chair
	part.call(Vector3(0.48, 0.07, 0.46), SEAT + Vector3(0, 0.45, 0.02), black)
	part.call(Vector3(0.46, 0.50, 0.06), SEAT + Vector3(0, 0.80, 0.27), black)
	Tests._part(room, Tests._cyl(0.03, 0.03, 0.40), SEAT + Vector3(0, 0.22, 0.02), steel)
	for a in 5:
		var leg: MeshInstance3D = part.call(Vector3(0.05, 0.035, 0.30), SEAT + Vector3(sin(a * TAU / 5.0) * 0.15, 0.05, 0.02 + cos(a * TAU / 5.0) * 0.15), steel)
		leg.rotation.y = a * TAU / 5.0
	# the monitors: eight small ones round a big one
	var n := 0
	for spot in [[0.0, 1.36, 0.98], [-1.12, 1.72, 0.52], [-1.12, 1.18, 0.52], [1.12, 1.72, 0.52], [1.12, 1.18, 0.52], [-1.75, 1.72, 0.52], [-1.75, 1.18, 0.52], [1.75, 1.72, 0.52], [1.75, 1.18, 0.52]]:
		var size: float = spot[2]
		var cx: float = spot[0]
		var turn: float = -cx * 0.16
		var holder := Node3D.new()
		holder.position = Vector3(cx, spot[1], -D + 0.42 + absf(cx) * 0.10)
		holder.rotation.y = turn
		room.add_child(holder)
		Tests._part(holder, Tests._box(size + 0.06, size * 0.75 + 0.08, 0.5), Vector3(0, 0, -0.26), black)
		var m := ShaderMaterial.new()
		m.shader = load("res://native/shaders/crt.gdshader")
		m.set_shader_parameter("seed", n * 0.37)
		m.set_shader_parameter("gain", 0.42)
		var q: MeshInstance3D = Clues.quad(size, size * 0.75, m)
		q.position.z = 0.004
		holder.add_child(q)
		if n == 0: big = m
		else: screens.append(m)
		n += 1
	for q in [[0.0, 1.35, -1.2, 1.1], [-1.4, 1.45, -1.3, 0.5], [1.4, 1.45, -1.3, 0.5]]:
		var o := OmniLight3D.new()
		o.position = Vector3(q[0], q[1], q[2])
		o.light_color = Color(0.70, 0.86, 1.0)
		o.light_energy = q[3] * 0.32
		o.omni_range = 4.2
		o.light_cull_mask = World.L_DYN
		o.light_bake_mode = Light3D.BAKE_DISABLED
		o.shadow_enabled = false
		room.add_child(o)
		glow.append(o)


func enter(_o: Dictionary) -> void:
	if room == null: _build()
	room.visible = true
	var p = g.player
	p.x = AT.x + 1.1
	p.z = AT.z + D - 0.6
	p.y = 0.0
	p.yaw = 0.25
	p.pitch = 0.0
	t = 0.0
	sat = -1.0
	lift = 0.0
	g.colliders.clear()
	for c in [[-W - 1, -D - 1, W + 1, -D + 1.42], [-W - 1, D, W + 1, D + 1], [-W - 1, -D, -W, D], [W, -D, W + 1, D], [-0.24, SEAT.z - 0.2, 0.24, SEAT.z + 0.32]]:
		g.colliders.append([c[0] + AT.x, c[1] + AT.z, c[2] + AT.x, c[3] + AT.z])
	st.tests.reset()
	st.tests.cast()
	if child == null:
		child = g.folk.spawn({ "who": "boy", "k": "sit", "p": [0.0, 0.0], "yaw": PI, "y": -60.0 }, st.zone("office"))
		if child != null: child.bump = false
	if child != null: child.y = -60.0
	var pics: Array = st.pictures()
	for i in screens.size():
		screens[i].set_shader_parameter("use_tex", 1.0 if not pics.is_empty() else 0.0)
		if not pics.is_empty(): screens[i].set_shader_parameter("tex", pics[(i * 2 + i / 4) % pics.size()].tex)
	st.snap_office(true)
	big.set_shader_parameter("use_tex", 1.0)
	big.set_shader_parameter("tex", st.office_view.get_texture())
	g.fade(1.0, Color.BLACK, 0)
	g.fade(0.0, Color.BLACK, 1800)
	g.say("everything you looked at. somebody has been keeping it.", 5.0)


func leave() -> void:
	if room != null: room.visible = false
	if st.office_view != null: st.snap_office(false)
	if child != null: child.y = -60.0


func sit() -> void:
	sat = 0.0
	g.prompt("")
	g.lock_move = true


func update(dt: float, now: float, _moved: float) -> void:
	var p = g.player
	t += dt
	for i in glow.size():
		glow[i].light_energy = [1.1, 0.5, 0.5][i] * 0.32 * (0.92 + 0.10 * sin(now * (7.0 + i * 3.1)) * sin(now * 2.3 + i))
	# the small ones change now and then
	if fmod(t, 2.2) < dt:
		var pics: Array = st.pictures()
		if pics.size() > 2: screens[randi() % screens.size()].set_shader_parameter("tex", pics[randi() % pics.size()].tex)
	g.audio.mix({ "indoor": 0.0, "muzak": 0.0, "ocean": 0.0, "arcade": 0.0, "tones": 0.35, "hum": 0.7, "air": 0.12, "radio": 0.05, "clock": 0.0, "party": 0.0, "drips": 0.0, "flies": 0.0 })
	if sat < 0.0:
		if t > 6.0: g.say_once("watch1", "the chair in front of them is still warm.", 4.5)
		if st.dist(p.x, p.z, AT.x + SEAT.x, AT.z + SEAT.z) < 1.35 and t > 1.0: g.prompt("sit down", sit)
		else: g.prompt("")
		return
	# you sit. on the big screen, so does somebody else
	var was := sat
	sat += dt
	var k := minf(1.0, dt * 3.0)
	p.x += (AT.x - p.x) * k
	p.z += (AT.z + SEAT.z + 0.04 - p.z) * k
	p.yaw += angle_difference(p.yaw, 0.0) * minf(1.0, dt * 2.2)
	p.pitch += (-0.02 - p.pitch) * minf(1.0, dt * 2.2)
	lift += (-0.44 - lift) * k
	g.fx.lift = lift
	g.lock_look = sat < 2.0
	g.sync()
	var passed := func(at: float) -> bool: return was < at and sat >= at
	if passed.call(3.2):
		g.audio.play("sfx_lights_out", 0.5, 1.3)
		for m in screens: m.set_shader_parameter("tex", st.office_view.get_texture())
	if passed.call(4.4):
		g.audio.play("sfx_door_office", 0.6)
		big.set_shader_parameter("use_tex", 0.0)
	if passed.call(4.9):
		big.set_shader_parameter("use_tex", 1.0)
		var s: Array = st.data.office.seat
		if child != null:
			child.x = s[0]
			child.z = s[2]
			child.y = 0.0
			child.yaw = PI
			g.folk.play(child, "sit", 0.0)
	if passed.call(6.4): g.voice("“there you are.”", 3.0, "voice_there", 0.6)
	if passed.call(9.6): g.say("it is a child. they look like someone you know.", 5.0)
	if passed.call(12.6): g.audio.play("sfx_pencil", 1.2)
	if passed.call(13.2): g.say("you are holding the pencil.", 4.5)
	if passed.call(17.0):
		g.fade(1.0, Color.BLACK, 1600)
		g.after(2.6, g.end_dream.bind("watch"))
