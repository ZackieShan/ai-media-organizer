extends RefCounted
## The dream, in the order it goes. Each stage is a place; walking is the only verb.
##
##   mall -> ride (the glass lift) -> hall (the hall that does not end, the escalator)
##   -> upper (windows on the sea, cinema, department store, break room, staff hallway)
##   -> bath (the toilets: bath.gd) -> hosp (hospital corridor, airport) -> beach (trolley) -> school -> office (tests.gd)
##
## The way on is always marked by a tone: the beeps of the hearing test, coming from wherever you should be going.
## What the tests will ask about is hidden along the way (clues.gd). After the first dream there is one more place: watch.gd.

const SHORE_Y := -600.0                         # see blender/zones_b.py
const MALL := ["cw", "ce", "shops_w", "shops_e", "arcade", "court", "food"]
const UPPER := ["up_lobby", "cinema", "dept", "breakroom", "staffhall"]
const SHORE := ["sea", "beach", "trolley", "school", "classroom"]
const Tests := preload("res://native/tests.gd")
const Bath := preload("res://native/bath.gd")
const Watch := preload("res://native/watch.gd")
const NOWHERE := -60.0                          # where people are kept when they are not wanted
## How many things you looked at are kept from each place, and how long between them (seconds): the cinema shows them, and
## so do the tests.
const KEEP := { "mall": [4, 15.0], "hall": [2, 16.0], "upper": [3, 14.0], "bath": [2, 14.0], "hosp": [3, 10.0], "beach": [2, 12.0], "school": [1, 5.0] }

class Door:
	var node: Node3D
	var open := 0.0
	var want := 0.0
	var closed := 0.0
	var swing := 0.0

var g                                           # the game (main.gd)
var w: World
var data: Dictionary
var defs := {}
var tests                                       # the tests at the end (tests.gd)
var clues: Clues                                # what they will ask about, and where it is shown to you (clues.gd)
var bath                                        # the toilets (bath.gd)
var watch                                       # the room on the other side of the camera (watch.gd)
var office_view: SubViewport                    # the office as its camera sees it
var doors := {}

# the lift
var lift_x := 0.0
var lift_z := 9.4
var lift_open := 0.0
var lift_want := 0.0
var lift_l: Node3D
var lift_r: Node3D
var sleeve: Node3D
var sleeve_mat: ShaderMaterial
var drop := 0.0
var side := 0.0

# the hall and the escalator
var hall_cells: World.Cells
var hall_n := 4
var hall_x := 0.0
var hall_cap_z := 0.0
var hall_k := 1 << 30                           # which cell the escalator is in (none yet)
var hall_j := -99
var esc_z := 0.0
var e_pts: Array = []
var e_cum: Array = []
var e_len := 0.0
var e_off := 0.0
var e_steps: MultiMesh
const E_V := 1.55
const E_GAP := 0.42

# the cinema
var movie: Array = []
var memories: Array = []                        # what you have looked at: [{ "tex", "stage", "order" }]
var mem_t := 0.0
var mem_n := 0
var eyes: Array[SubViewport] = []

# the shore
var tro := { "state": "away", "path": {}, "s": 0.0, "v": 0.0, "x": 0.0, "z": 0.0, "yaw": 0.0 }
var coaster: MultiMesh
var coaster_cum: Array = []
var coaster_len := 0.0
var coaster_u := 0.0

# what has happened in each place, this time through
var M := {}
var R := {}
var H := {}
var U := {}
var HP := {}
var BE := {}
var SC := {}


func _init(game) -> void:
	g = game
	w = game.world
	data = w.data


static func uz(y: float) -> float:              # upper level / shore: build y -> game z
	return -(y + SHORE_Y)


static func smooth(a: float, b: float, v: float) -> float:
	var t := clampf((v - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func dist(ax: float, az: float, bx: float, bz: float) -> float:
	return Vector2(ax - bx, az - bz).length()


func folk(zone: String, f := Callable()) -> Array:
	var out := []
	if w.zones.has(zone):
		for q in (w.zones[zone] as World.Zone).people:
			if q != null and (not f.is_valid() or f.call(q)):
				out.append(q)
	return out


func zone(zname: String) -> World.Zone:
	return w.zones[zname]


func show(zname: String, on: bool) -> void:
	w.show_zone(zname, on)


func gain(mat_name: String, k: float) -> void:
	for m in w.emit.get(mat_name, []):
		(m as ShaderMaterial).set_shader_parameter("gain", k)


# ---------------------------------------------------------------------------------------------- doors
func make_door(extra: String, zone_name: String, x: float, y: float, z: float, closed: float, swing: float) -> Door:
	var d := Door.new()
	d.node = Node3D.new()
	d.node.name = extra
	if w.extras.has(extra):
		d.node.add_child(w.adopt(w.extras[extra], zone_name))
	d.node.position = Vector3(x, y, z)
	d.node.rotation.y = closed
	d.closed = closed
	d.swing = swing
	zone(zone_name).group.add_child(d.node)
	return d


func swing_door(d: Door, dt: float, rate := 1.5) -> float:
	d.open += clampf(d.want - d.open, -dt * rate, dt * rate)
	var e := d.open * d.open * (3.0 - 2.0 * d.open)
	d.node.rotation.y = d.closed + e * d.swing
	return d.open


# ------------------------------------------------------------------------------------------- the lift
func init_lift() -> void:
	var lp: Array = data.mall.lift.p
	lift_x = lp[0]
	lift_z = lp[2]
	var grp := zone("lift").group
	for pair in [["l", "lift_door_l"], ["r", "lift_door_r"]]:
		if w.extras.has(pair[1]):
			var n: Node3D = w.adopt(w.extras[pair[1]], "lift")
			grp.add_child(n)
			if pair[0] == "l": lift_l = n
			else: lift_r = n
	sleeve_mat = ShaderMaterial.new()
	sleeve_mat.shader = load("res://native/shaders/sleeve.gdshader")
	sleeve = Node3D.new()
	sleeve.name = "sleeve"
	for wall in [[4.0, 2.25, 0.42, -PI / 2.0], [4.0, -2.25, 0.42, PI / 2.0], [4.5, 0.0, 2.42, PI]]:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(wall[0], 44.0)
		q.material = sleeve_mat
		mi.mesh = q
		mi.position = Vector3(wall[1], 3.0, wall[2])
		mi.rotation.y = wall[3]
		mi.layers = World.L_STATIC
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sleeve.add_child(mi)
	sleeve.visible = false
	grp.add_child(sleeve)
	grp.position = Vector3(lift_x, 0.0, lift_z)


func lift_solid() -> void:
	g.add_colliders(zone("lift").def.colliders, lift_x, lift_z)


func lift_tick(dt: float) -> void:
	lift_open += clampf(lift_want - lift_open, -dt / 0.9, dt / 0.9)
	var e := lift_open * lift_open * (3.0 - 2.0 * lift_open)
	if lift_l != null: lift_l.position.x = -0.54 * e
	if lift_r != null: lift_r.position.x = 0.54 * e
	if lift_open < 0.7:
		g.dyn_colliders.append([lift_x - 0.6, lift_z - 1.53, lift_x + 0.6, lift_z - 1.39])


func in_car() -> bool:
	return absf(g.player.x - lift_x) < 1.05 and absf(g.player.z - lift_z) < 1.3


func into_car() -> void:
	var p = g.player
	p.x = lift_x
	p.z = lift_z + 0.2
	p.yaw = 0.0
	p.pitch = 0.0
	p.y = 0.0


func lift_home() -> void:
	zone("lift").group.position = Vector3(lift_x, 0.0, lift_z)


# =================================================================================== 1. the mall
func mall_enter(_o: Dictionary) -> void:
	var sp: Array = data.mall.spawn
	var p = g.player
	p.x = sp[0]
	p.z = sp[2]
	p.yaw = sp[3]
	p.pitch = 0.0
	p.y = 0.0
	M = { "t": 0.0, "walked": 0.0, "leaving": 0.0, "frozen": false, "ping": 0.0, "close": 0.0 }
	lift_want = 0.0
	w.set_room_light(Vector3(0.26, 0.25, 0.22))
	lift_open = 0.0
	lift_home()
	sleeve.visible = false
	lift_solid()
	if g.dream == 1:
		g.say_once("start", "you are standing outside a clothing store.", 4.0)
		g.say_once("start2", "you know this place. you have never been here.", 5.0)
	else:
		g.say_once("start", "you are standing outside the clothing store again.", 4.5)
		g.say_once("start2", ["they are playing the same song.", "everybody has been expecting you.", "you are getting better at falling asleep."][g.dream % 3], 5.0)


func mall_update(dt: float, _t: float, moved: float) -> void:
	var p = g.player
	var mw: Dictionary = data.mall
	M.t += dt
	M.walked += moved
	# near the fountain, its water is a mirror
	var fo: Dictionary = mw.fountain
	g.mirror.set_plane(fo.y if dist(p.x, p.z, fo.p[0], fo.p[2]) < 40.0 else null, "pool")
	if mw.has("candles") and g.in_rect(mw.candles, p.x, p.z, 1.5):
		g.say_once("candles", "a candle store. cinnamon.", 4.0)
	if M.walked > 45.0: g.say_once("loops", "they walk past as if you were not there. you have seen that one before.", 5.5)

	# you are wanted: the loudspeakers say where
	if not M.has("called") and (M.t > 13.0 or M.walked > 22.0):
		M["called"] = true
		g.audio.bell()
		g.after(1.3, func() -> void:
			if g.stage_name == "mall": g.voice("\u201cyour party is waiting for you, in the food court.\u201d", 5.4, "voice_pa_party", 1.0))
		M.ping = 8.0
	if g.dream > 1 and M.t > 48.0 and not M.has("lost"):
		M["lost"] = true
		g.audio.bell()
		g.after(1.3, func() -> void:
			if g.stage_name == "mall": g.voice("\u201cwould the parents of a lost child please come to the front desk.\u201d", 6.2, "voice_pa_lost", 1.0))

	# the family in the food court
	var fdef: Dictionary = zone("food").def
	var table := Vector2(lift_x, lift_z)
	if fdef.has("familyTable"):
		var ft: Array = fdef.familyTable
		table = Vector2(ft[0], ft[2])
		var fam := folk("food", func(q) -> bool: return q.def.has("family"))
		var d := dist(p.x, p.z, ft[0], ft[2])
		if d < 7.5 and not M.frozen:
			M.frozen = true
			for q in fam: q.frozen = true
			g.say_once("fam", "the family at the table has stopped moving.", 5.0)
		if d > 11.0 and M.frozen:
			M.frozen = false
			for q in fam: q.frozen = false
		var k := smooth(5.0, 2.4, d) if M.frozen else 0.0
		for q in fam:
			q.crawl += (k - q.crawl) * minf(1.0, dt * 1.5)
			q.look = 1 if g.dream > 1 and d < 6.5 else 0          # the second time, they know you
		if M.frozen and d < 3.8:
			if g.say_once("skin", "something is moving under their skin." if g.dream == 1 else "they have kept your place.", 5.0):
				g.audio.mix({ "tones": 0.6 })
		if d < 3.6: M.close += dt
		if M.close > 1.6: g.seen["family"] = true
	else:
		g.seen["family"] = true
	if M.t > 150.0: g.seen["family"] = true
	var family: bool = g.seen.has("family")
	if family and not M.has("come"):
		# they have seen you. the lift has come for you
		M["come"] = true
		M.ping = 4.5
		g.after(1.2, func() -> void:
			if g.stage_name == "mall":
				g.audio.ding()
				g.say("behind you, by the fountain, a glass elevator has arrived.", 5.5))

	# the lift
	var near := dist(p.x, p.z, lift_x, lift_z - 2.2) < 5.5 or in_car()
	if near and not family:
		g.say_once("liftNo", "the elevator does not open. you are expected in the food court first.", 5.5)
	# a tone, from wherever you should be going
	M.ping -= dt
	if M.has("called") and M.leaving == 0.0 and M.ping < 0.0 and not in_car():
		M.ping = 4.6
		if family: clues.ping(Vector3(lift_x, 1.6, lift_z), 500.0, 0.20, 60.0)
		elif dist(p.x, p.z, table.x, table.y) > 6.0: clues.ping(Vector3(table.x, 1.0, table.y), 1000.0, 0.20, 70.0)
	if M.leaving > 0.0:
		M.leaving += dt
		lift_want = 0.0
		if M.leaving > 1.6:
			if in_car():
				g.go_stage("ride", { "keep": true })
				return
			M.leaving = 0.0
	else:
		var was := lift_want
		lift_want = 1.0 if family and near else 0.0
		if lift_want > 0.0 and was == 0.0: g.audio.slide()
		if in_car() and lift_open > 0.9:
			g.prompt("press the button", func() -> void:
				M.leaving = 0.001
				clues.notice(Clues.LIFT)
				g.audio.slide())
		else:
			g.prompt("")
	lift_tick(dt)
	var machines := clampf(1.15 - dist(p.x, p.z, 34.0, 0.0) / 22.0, 0.0, 1.0)
	if g.in_rect([28.5, -8.0, 42.0, 8.0], p.x, p.z):
		g.say_once("arcade", "one of the machines is playing by itself. the same seven lights.", 5.5)
	g.audio.mix({ "indoor": 1.0, "muzak": 0.5 * (1.0 - 0.6 * machines), "ocean": 0.0, "arcade": 0.7 * machines, "tones": 0.45 if M.frozen else 0.15, "hum": 0.12, "air": 0.3, "lift": 0.0, "radio": 0.0, "clock": 0.0, "party": 0.0 })


func mall_exit() -> void:
	g.audio.mix({ "arcade": 0.0 })


# ============================================================ 2. the lift goes down, then sideways
func ride_enter(o: Dictionary) -> void:
	if not o.get("keep", false): into_car()
	R = { "t": 0.0, "down": o.has("down") }
	lift_want = 0.0
	w.set_room_light(Vector3.ZERO)
	lift_open = 0.0
	sleeve.visible = true
	drop = 0.0
	side = 0.0
	sleeve_mat.set_shader_parameter("glow", 1.0)
	sleeve_mat.set_shader_parameter("drop", 0.0)
	sleeve_mat.set_shader_parameter("side", 0.0)
	sleeve_mat.set_shader_parameter("side_amt", 0.0)
	lift_home()
	lift_solid()
	if R.down:
		_escort(true)
		g.colliders.append([lift_x + 0.22, lift_z + 0.42, lift_x + 1.05, lift_z + 1.35])
		g.player.x = lift_x - 0.35
		g.player.z = lift_z - 0.1
		g.fade(1.0, Color.BLACK, 0)
		g.fade(0.0, Color.BLACK, 1800)
	else:
		g.fade(0.9, Color.BLACK, 0)
		g.fade(0.0, Color.BLACK, 700)
	g.audio.thud()


## The man in black, on a folding chair, in the lift with you (you did well).
var _man_in_lift                                 # (people.gd, Person)
var _lift_chair: Node3D

func _escort(on: bool) -> void:
	if on and _lift_chair == null:
		_man_in_lift = g.folk.spawn_scan("agent", { "p": [0.62, 0.86], "yaw": PI, "y": 0.0 }, zone("lift"))
		_lift_chair = Node3D.new()
		_lift_chair.position = Vector3(0.62, 0.0, 0.90)
		zone("lift").group.add_child(_lift_chair)
		var steel := Clues.flat(Color(0.12, 0.12, 0.13), 0.35)
		steel.metallic = 0.6
		Tests._part(_lift_chair, Tests._box(0.42, 0.025, 0.40), Vector3(0, 0.44, 0), steel)
		Tests._part(_lift_chair, Tests._box(0.42, 0.22, 0.02), Vector3(0, 0.78, 0.24), steel)
		for q in [[-0.2, -0.18], [0.2, -0.18], [-0.2, 0.22], [0.2, 0.22]]:
			Tests._part(_lift_chair, Tests._cyl(0.011, 0.011, 0.90 if q[1] > 0.0 else 0.44), Vector3(q[0], 0.45 if q[1] > 0.0 else 0.22, q[1]), steel)
	if _lift_chair != null: _lift_chair.visible = on
	if _man_in_lift != null:
		_man_in_lift.y = 0.0 if on else NOWHERE
		_man_in_lift.look = 1 if on else 0


## You have been selected: the lift, going down, and going on going down.
func _ride_down(dt: float) -> void:
	R.t += dt
	var t: float = R.t
	var vd := 30.0 * smooth(1.0, 5.0, t)
	drop += vd * dt
	var glow := 1.0 - 0.94 * smooth(10.0, 20.0, t)          # the floors have fewer and fewer lights on
	sleeve_mat.set_shader_parameter("drop", drop)
	sleeve_mat.set_shader_parameter("glow", glow)
	sleeve_mat.set_shader_parameter("blur", Vector2(0.0, vd * 0.035))
	g.fx.shake = 0.7 * vd / 30.0
	g.audio.rumble(0.8 * vd / 30.0)
	g.audio.mix({ "indoor": 0.0, "muzak": 0.0, "tones": 0.5 * smooth(8.0, 16.0, t), "hum": 0.1, "air": 0.0, "clock": 0.0 })
	if t > 1.6: g.say_once("down1", "it is the glass elevator. he is sitting behind you.", 5.0)
	if t > 8.5: g.say_once("down2", "it does not stop at the mall.", 4.5)
	if t > 15.0: g.say_once("down3", "you are not eight any more. you are on time.", 5.0)
	lift_tick(dt)
	if t > 21.0 and not R.has("over"):
		R["over"] = true
		g.audio.ding()
		g.fade(1.0, Color.BLACK, 1800)
		g.after(3.0, g.end_dream.bind("pass"))


func ride_update(dt: float, _t: float, _moved: float) -> void:
	if R.down:
		_ride_down(dt)
		return
	R.t += dt
	var t: float = R.t
	var vd := 27.0 * (smooth(0.3, 2.6, t) - smooth(7.6, 9.4, t))
	var vs := 15.0 * (smooth(10.6, 12.4, t) - smooth(16.2, 18.2, t))
	drop += vd * dt
	side += vs * dt
	sleeve_mat.set_shader_parameter("drop", drop)
	sleeve_mat.set_shader_parameter("side", side)
	sleeve_mat.set_shader_parameter("blur", Vector2(vs * 0.035, vd * 0.035))
	sleeve_mat.set_shader_parameter("side_amt", smooth(10.0, 11.5, t))
	var jolt := maxf(0.0, 1.0 - t * 2.0) + maxf(0.0, 1.0 - absf(t - 9.6) * 2.5) + maxf(0.0, 1.0 - absf(t - 18.4) * 2.5)
	g.fx.shake = 0.9 * vd / 27.0 + 0.5 * vs / 15.0 + 1.6 * jolt
	g.fx.lift = 0.05 * (smooth(0.3, 1.2, t) - smooth(2.0, 3.2, t)) - 0.06 * (smooth(7.8, 8.6, t) - smooth(9.0, 9.8, t))
	g.fx.roll = -0.022 * (smooth(10.6, 11.6, t) - smooth(12.2, 13.4, t)) + 0.02 * (smooth(16.2, 17.2, t) - smooth(17.8, 18.8, t))
	g.set_grade({ "warp": 0.22 * vd / 27.0 })
	g.audio.rumble(0.85 * vd / 27.0 + 0.6 * vs / 15.0)
	g.audio.mix({ "indoor": 0.15, "muzak": 0.0, "tones": 0.5, "hum": 0.1, "air": 0.0 })
	if t > 1.2: g.say_once("drop", "the car drops.", 3.0)
	if t > 10.4: g.say_once("side", "it stops. then it starts to move sideways.", 4.5)
	lift_tick(dt)
	if t > 19.4:
		g.fx.shake = 0.0
		g.audio.rumble(0.0)
		g.go_stage("hall", { "keep": true })


func ride_exit() -> void:
	_escort(false)
	g.audio.rumble(0.0)
	g.set_grade({ "warp": 0.0 })


# ================================================== 3. the hall that does not end; the escalator
func cell_z(cj: int) -> float:
	return hall_cap_z - 13.0 - 20.0 * cj


func init_hall() -> void:
	var count := 2 * hall_n + 1
	hall_cells = w.make_cells("hall", count, 3, Vector3(0.0, 0.0, 20.0 * (count - 1)))
	for h in hall_cells.holders:
		g.signs.add_to(zone("hall").def.get("signs", []), h)
	var path: Array = data.esc.path
	e_pts = [[0.0, 0.0]]
	e_pts.append_array(path)
	e_cum = [0.0]
	for i in range(1, e_pts.size()):
		e_cum.append(e_cum[i - 1] + Vector2(e_pts[i][0] - e_pts[i - 1][0], e_pts[i][1] - e_pts[i - 1][1]).length())
	e_len = e_cum[-1]
	var box := BoxMesh.new()
	box.size = Vector3(1.08, 0.5, E_GAP)
	box.material = w.live_material("esc_step", Color("8a8d90"), 0.6, 0.4, { "detail": Vector4(0.05, 0.2, 0.0004, 9) })
	e_steps = MultiMesh.new()
	e_steps.transform_format = MultiMesh.TRANSFORM_3D
	e_steps.mesh = box
	e_steps.instance_count = ceili(e_len / E_GAP) + 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = e_steps
	mmi.layers = World.L_DYN
	mmi.custom_aabb = AABB(Vector3(-1, -2, -e_pts[-1][0] - 2.0), Vector3(2, e_pts[-1][1] + 4.0, e_pts[-1][0] + 4.0))
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	zone("esc").group.add_child(mmi)


## Where the escalator is, s metres along it: [run, rise, slope].
func esc_at(s: float) -> Array:
	s = clampf(s, 0.0, e_len)
	var i := 1
	while i < e_cum.size() - 1 and e_cum[i] < s:
		i += 1
	var a: Array = e_pts[i - 1]
	var b: Array = e_pts[i]
	var f: float = (s - e_cum[i - 1]) / maxf(1e-6, e_cum[i] - e_cum[i - 1])
	return [a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, (b[1] - a[1]) / maxf(1e-3, b[0] - a[0])]


func steps_tick(dt: float) -> void:
	if e_steps == null or not zone("esc").group.visible:
		return
	e_off = fmod(e_off + E_V * dt, E_GAP)
	var gone := Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3(0, -50, 0))
	for k in e_steps.instance_count:
		var s := k * E_GAP + e_off
		if s < 0.3 or s > e_len - 0.25:
			e_steps.set_instance_transform(k, gone)
			continue
		var at := esc_at(s)
		e_steps.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(0.0, at[1] + 0.004 - 0.25, -at[0])))


func layout_hall(j: int) -> void:
	hall_j = j
	var n := hall_n
	var j0 := maxi(n, j)
	var count := 2 * n + 1
	var spots := []
	spots.resize(count)
	for cj in range(j0 - n, j0 + n + 1):
		if cj >= 0 and cj < hall_k:
			spots[posmod(cj, count)] = [hall_x, cell_z(cj)]
	var near := []
	for cj in range(j - 1, j + 2):
		if cj >= 0 and cj < hall_k:
			near.append([hall_x, cell_z(cj)])
	w.place_cells(hall_cells, spots, near, Vector2(hall_x, cell_z(clampi(j, 0, mini(hall_k - 1, 1 << 20)))))
	g.colliders.clear()
	lift_solid()
	g.add_colliders(zone("hall_cap").def.colliders, hall_x, hall_cap_z)
	for cj in range(j - 1, j + 2):
		if cj >= 0 and cj < hall_k:
			g.add_colliders(zone("hall").def.colliders, hall_x, cell_z(cj))
	if hall_k < (1 << 30):
		g.add_colliders(zone("esc").def.colliders, hall_x, esc_z)
		g.colliders.append([hall_x - 1.6, esc_z - 3.2, hall_x - 0.56, esc_z - 0.1])
		g.colliders.append([hall_x + 0.56, esc_z - 3.2, hall_x + 1.6, esc_z - 0.1])


func place_esc(k: int) -> void:
	hall_k = k
	esc_z = hall_cap_z - 3.0 - 20.0 * k
	var grp := zone("esc").group
	grp.position = Vector3(hall_x, 0.0, esc_z)
	grp.visible = true
	w.refresh_probe(zone("esc").probe)
	layout_hall(hall_j)


func hall_enter(o: Dictionary) -> void:
	var p = g.player
	if not o.get("keep", false): into_car()
	hall_x = lift_x
	hall_cap_z = lift_z - 1.65
	hall_k = 1 << 30
	lift_home()
	zone("hall_cap").group.position = Vector3(hall_x, 0.0, hall_cap_z)
	zone("esc").group.visible = false
	sleeve.visible = true
	sleeve_mat.set_shader_parameter("glow", 0.25)
	sleeve_mat.set_shader_parameter("blur", Vector2.ZERO)
	sleeve_mat.set_shader_parameter("side_amt", 0.0)
	lift_want = 0.0
	lift_open = 0.0
	H = { "t": 0.0, "far": 0.0, "opened": false, "closing": -1.0, "dark": 0.0, "ping": 0.0, "last": 0.0 }
	_crowd_away()
	layout_hall(0)
	w.set_room_light(Vector3(0.22, 0.22, 0.2))
	if o.has("closing"):
		p.x = hall_x
		p.z = hall_cap_z - 60.0
		p.yaw = 0.0
		layout_hall(2)
	if o.has("escalator"):
		place_esc(5)
		p.x = hall_x
		p.z = esc_z + 6.0
		p.yaw = 0.0
		H.far = 200.0
		H.closing = 999.0
		layout_hall(4)


# The mall is now closed. The lights go, a bank at a time, and when they are out there are people standing in the dark,
# in rows, facing you, under a sign with a symbol on it. You have to walk through them. Nobody moves. They only turn
# their heads. When the lights come back there is nobody there.
var _rows: Array = []
var _sign: Clues.Plate
var _sign_lamp: OmniLight3D

func _build_rows() -> void:
	if not _rows.is_empty() or _sign != null:
		return
	var grp := zone("hall").group
	for k in 14:
		var q = g.folk.spawn({ "who": ["man_a", "woman_a", "man_b", "woman_b", "boy", "woman_a", "man_a", "girl"][k % 8], "k": "idle", "p": [0.0, 0.0], "y": NOWHERE, "yaw": 0.0 }, zone("hall"), grp)
		if q != null: _rows.append(q)
	_sign = clues.plate(grp, Vector3(0, NOWHERE, 0), 0.0, 1.15, Clues.HALL, Color(0.025, 0.022, 0.02), Clues.AMBER, 6.0, 15.0)
	Tests._part(_sign.node, Tests._box(1.25, 1.25, 0.10), Vector3(0, 0, -0.06), Clues.flat(Color(0.10, 0.09, 0.08), 0.4))
	for x in [-0.45, 0.45]:
		Tests._part(_sign.node, Tests._cyl(0.012, 0.012, 0.7), Vector3(x, 0.9, -0.05), Clues.flat(Color(0.2, 0.2, 0.2), 0.4))
	_sign_lamp = OmniLight3D.new()
	_sign_lamp.light_color = Clues.AMBER
	_sign_lamp.omni_range = 11.0
	_sign_lamp.omni_attenuation = 1.2
	_sign_lamp.light_energy = 9.0
	_sign_lamp.light_cull_mask = World.L_DYN
	_sign_lamp.light_bake_mode = Light3D.BAKE_DISABLED
	_sign_lamp.position = Vector3(0, -0.4, 1.2)
	_sign.node.add_child(_sign_lamp)


func _crowd_away() -> void:
	for q in _rows: q.y = NOWHERE
	if _sign != null: _sign.node.position.y = NOWHERE
	seat_man("hall", null)


func _crowd_here(z0: float) -> void:
	var n := 0
	for row in 5:
		for col in 3:
			if n >= _rows.size():
				break
			var x := hall_x + (col - 1) * 2.3 + (0.62 if row % 2 == 1 else -0.62) + randf_range(-0.12, 0.12)
			var z := z0 - row * 1.55 + randf_range(-0.15, 0.15)
			var clear := true
			for c in g.colliders:
				if x > c[0] - 0.4 and x < c[2] + 0.4 and z > c[1] - 0.4 and z < c[3] + 0.4:
					clear = false
			if not clear:
				continue
			var q = _rows[n]
			n += 1
			q.x = x
			q.y = 0.0
			q.z = z
			q.yaw = 0.0
			q.look = 0
			q.frozen = true
			q.ambient = false
	H["row0"] = z0
	H["row1"] = z0 - 4 * 1.55
	_sign.node.position = Vector3(hall_x, 3.05, H.row1 - 0.9)


## All of the lights in the concourse, 0 to 1.
func _hall_light(k: float) -> void:
	for m in w.emit:
		gain(m, k)


func closing_tick(dt: float) -> void:
	var p = g.player
	var was: float = H.closing
	H.closing += dt
	var c: float = H.closing
	var passed := func(at: float) -> bool: return was < at and c >= at
	if was < 0.0:
		return
	if passed.call(0.01):
		g.audio.bell()
		_build_rows()
	if passed.call(1.3): g.voice("\u201cattention, shoppers. the mall is now closed. thank you.\u201d", 6.6, "voice_pa_closed", 1.0)
	for q in [[5.6, 0.45, 0.62], [6.6, 0.16, 0.40], [7.5, 0.015, 0.22]]:
		if passed.call(q[0]):
			g.audio.play("sfx_lights_out", 1.0, randf_range(0.92, 1.04))
			_hall_light(q[1])
			H.dark = 1.0 - q[1]
			g.set_grade({ "exposure": q[2], "fog": [0.47 * q[1], 0.47 * q[1], 0.43 * q[1]], "density": 0.019 + 0.13 * H.dark })
	if passed.call(8.6):
		var z0: float = p.z - 9.0
		place_esc(maxi(hall_j, 0) + 2)
		_crowd_here(z0)
		if g.dream > 1:                              # and he is on the bench, among them
			for cj in hall_k:
				var bench := cell_z(cj) + 6.0
				if bench < p.z - 6.0 and bench > H.row1 - 1.0: seat_man("hall", [hall_x, bench, 0.0, PI / 2.0])
		g.audio.play("sfx_scrape", 0.9)
		H.ping = 1.2
	if c > 8.6 and H.has("row0") and not H.has("light"):
		g.say_once("closed1", "you are not the only one still here.", 5.0)
		for q in _rows:
			var d := dist(q.x, q.z, p.x, p.z)
			q.look = 1 if d < 3.4 and q.y > -1.0 else 0
		H.ping -= dt
		if H.ping < 0.0:
			H.ping = 3.2
			clues.ping(_sign.node.position, 1000.0, 0.26, 30.0)
			g.audio.play("sfx_scrape", 0.35, 1.0, 1.4)
		if p.z < H.row1 - 2.6:
			H["light"] = c
			clues.notice(Clues.HALL)
			g.audio.play("sfx_lights_out", 1.0, 1.15)
	if H.has("light"):
		var since: float = c - H.light
		var before: float = since - dt
		for q in [[0.5, 0.35, 0.5], [1.1, 0.7, 0.8], [1.8, 1.0, 1.0]]:
			if before < q[0] and since >= q[0]:
				_hall_light(q[1])
				_crowd_away()
				g.audio.play("sfx_lights_out", 0.8, 1.2)
				H.dark = 1.0 - q[1]
				g.set_grade({ "exposure": q[2], "fog": [0.47 * q[1], 0.47 * q[1], 0.43 * q[1]], "density": 0.019 + 0.10 * H.dark })
		if before < 2.4 and since >= 2.4: g.say_once("closed2", "the lights come back. there is nobody here.", 4.5)
		if since > 3.0:
			H.closing = -2.0
			H["closed"] = true


func hall_update(dt: float, _t: float, _moved: float) -> void:
	var p = g.player
	H.t += dt
	if H.t > 0.8 and not H.opened:
		H.opened = true
		lift_want = 1.0
		g.audio.ding()
		g.audio.slide()
	lift_tick(dt)
	var north: float = hall_cap_z - p.z
	H.far = maxf(H.far, north)
	var riding: bool = H.has("ride")
	if not riding:
		var j := floori((north - 3.0) / 20.0)
		if j != hall_j: layout_hall(j)
		if north > 24.0: g.say_once("hall2", "a hundred storefronts. more. you cannot see the end of the hall.", 6.0)
		if H.far > 62.0 and H.closing == -1.0: H.closing = 0.0
		if H.closing >= 0.0 and H.closing < 900.0: closing_tick(dt)
		if hall_k < (1 << 30):
			var ly: float = esc_z - p.z
			H.ping -= dt
			if H.has("closed") and H.ping < 0.0 and ly < -3.0:
				H.ping = 4.0
				clues.ping(Vector3(hall_x, 1.0, esc_z), 1000.0, 0.2, 60.0)
			if ly > 0.45 and absf(p.x - hall_x) < 0.6:
				H["ride"] = ly
				H["out"] = false
				g.lock_move = true
				g.audio.rumble(0.25)
	else:
		var fwd := 1.5 if g.forward_held or g.test_move.y < -0.3 else 0.0
		var s: float = H.ride + (E_V + fwd) * dt
		if fwd == 0.0:
			# stand still and you settle onto a step
			var rel := fposmod(s - e_off, E_GAP)
			if rel > E_GAP / 2.0: rel -= E_GAP
			s -= rel * minf(1.0, dt * 5.0)
		H.ride = s
		var at := esc_at(s)
		var f := s / e_len
		var sl: float = at[2]
		p.x += (hall_x - p.x) * minf(1.0, dt * 3.0)
		p.z = esc_z - at[0]
		p.y = at[1]
		var lim := -0.55 + 0.6 * smooth(0.5, 2.2, sl)
		if p.pitch < lim:
			p.pitch += (lim - p.pitch) * minf(1.0, dt * 9.0)
			if sl > 1.2: g.say_once("down", "you do not look down.", 4.0)
		g.fx.shake = 0.12
		g.sync()
		if f > 0.10 and not H.has("rail"):
			H["rail"] = true
			g.voice("\u201cplease hold the handrail. please, do not look down.\u201d", 6.4, "voice_pa_rail", 0.9)
		if f > 0.50: g.say_once("esc2", "it is getting steeper.", 4.0)
		g.set_grade({ "density": 0.019 + 0.02 * f, "exposure": 1.0 + 0.5 * smooth(0.8, 1.0, f) })
		if s > e_len - 1.4 and not H.out:
			H.out = true
			g.fade(1.0, Color.WHITE, 1200)
			g.after(1.3, func() -> void:
				if g.stage_name == "hall": g.go_stage("upper"))
	steps_tick(dt)
	g.audio.mix({ "indoor": 0.5 if riding else 0.9, "muzak": 0.12 if riding else 0.32, "tones": 0.45 if riding else 0.25, "hum": 0.3, "air": 0.25, "radio": 0.0 })


func hall_exit() -> void:
	_hall_light(1.0)
	_crowd_away()
	g.audio.rumble(0.0)
	sleeve.visible = false


# ============================================================================ 4. the upper level
func init_upper() -> void:
	var u: Dictionary = data.upper
	movie = w.emit.get("movie", [])
	doors["back"] = make_door("dept_back_door", "dept", u.dept.back.hinge[0], u.floor, u.dept.back.hinge[1], 0.0, 1.5)
	var d: Dictionary = u.hall.bath_door
	doors["bath"] = make_door("bath_door", "staffhall", d.p[0], u.floor, d.p[2] + d.w / 2.0, PI / 2.0, 1.45)


## Is there room to stand at a spot in the department store?
func staff_room(x: float, z: float, r := 0.3) -> bool:
	var rc: Array = data.upper.dept.rect
	if x < rc[0] + 0.5 or x > rc[2] - 0.5 or z < rc[1] + 0.5 or z > rc[3] - 0.5:
		return false
	for c in g.colliders:
		if x > c[0] - r and x < c[2] + r and z > c[1] - r and z < c[3] + r:
			return false
	return true


## Put one of them somewhere behind you. False if there was no room this time.
func staff_behind(s, staff: Array) -> bool:
	var p = g.player
	var a: float = p.yaw + randf_range(-1.1, 1.1)
	var r := randf_range(2.6, 5.5)
	var at := Vector2(p.x + sin(a) * r, p.z + cos(a) * r)
	if not staff_room(at.x, at.y):
		return false
	for o in staff:
		if o != s and dist(o.x, o.z, at.x, at.y) < 1.1:
			return false
	s.x = at.x
	s.z = at.y
	return true


const ASKS := [["\u201care you finding everything alright?\u201d", 2.5], ["\u201chow are you today?\u201d", 2.0], ["\u201ccan I help you find anything today?\u201d", 2.6]]

## ... unless they have heard how you did, last time.
const KNOWN := { "pass": ["\u201cwe heard you did so well!\u201d", 2.6, "pass"], "fail": ["\u201cyou\u2019ll do better this time!\u201d", 2.6, "fail"],
	"refuse": ["\u201cyou didn\u2019t finish your drink!\u201d", 2.6, "refuse"], "watch": ["\u201cwe heard you did so well!\u201d", 2.6, "pass"] }

## The department store's employees. They smile. They are never seen to move: they are behind you when you
## turn round, and then one of them is in front of your face, asking.
func staff_tick(dt: float, t: float, inside: bool) -> void:
	var p = g.player
	var d: Dictionary = data.upper.dept
	var e_z: float = d.entrance[2]
	var depth: float = e_z - p.z
	var staff := folk("dept", func(q) -> bool: return q.k == "staff")
	if staff.is_empty():
		return
	staff.sort_custom(func(a, b) -> bool: return a.def.p[0] < b.def.p[0])
	var fx := -sin(p.yaw)
	var fz := -cos(p.yaw)
	var block: bool = U.get("block", false)
	var pop = U.get("pop")
	if pop != null and (t > U.pop_until or not inside):
		# gone, as suddenly: back to somewhere you are not looking
		pop.bump = false
		pop.posted = false
		if not staff_behind(pop, staff):
			pop.x = pop.def.p[0]
			pop.z = pop.def.p[1]
		U["mv%d" % staff.find(pop)] = 0.0
		U["pop"] = null
		pop = null
	for k in staff.size():
		var s = staff[k]
		var ds := dist(s.x, s.z, p.x, p.z)
		var facing: float = ((s.x - p.x) * fx + (s.z - p.z) * fz) / maxf(ds, 0.001)
		s.look = 1 if ds < 18.0 else 0
		s.yaw = atan2(p.x - s.x, p.z - s.z)          # squarely at you, always
		if s == pop:
			if facing < 0.8 and t > U.get("pop_move", 0.0):      # you looked away. they are in front of you again
				var at := Vector2(p.x + fx * 0.95, p.z + fz * 0.95)
				if staff_room(at.x, at.y, 0.1):
					s.x = at.x
					s.z = at.y
					U["pop_move"] = t + 0.55
			continue
		if not inside:
			continue
		var seg := 10.0 / staff.size()
		var x0 := -5.0 + k * seg
		if block:
			# between you and the way you came in. never seen getting there
			var tx: float = clampf(p.x, x0 + 0.32, x0 + seg - 0.32) if depth < 9.0 else x0 + seg / 2.0
			var tz := e_z - 1.0
			var dt_there := dist(tx, tz, p.x, p.z)
			var seen_there: bool = ((tx - p.x) * fx + (tz - p.z) * fz) / maxf(dt_there, 0.001) > 0.25
			if facing < 0.25 and not seen_there and (dt_there > 5.0 or s.posted):
				s.x = tx
				s.z = tz
				s.posted = true
		elif facing < 0.15 and (ds > 7.0 or t > U.get("mv%d" % k, 0.0)):
			# following: somewhere behind you, a little nearer each time
			if staff_behind(s, staff):
				U["mv%d" % k] = t + randf_range(3.0, 6.0)
	if inside and not U.has("ask_at"):
		U["ask_at"] = t + 3.0
	if inside and pop == null and t > U.get("ask_at", 1e9):
		# one of them, in front of your face
		var at := Vector2(p.x + fx * 0.95, p.z + fz * 0.95)
		if staff_room(at.x, at.y, 0.1):
			var n: int = U.get("asks", 0)
			var who = staff[[1, 2, 0, 3][n % 4] % staff.size()]          # a different one each time
			who.x = at.x
			who.z = at.y
			who.yaw = atan2(p.x - who.x, p.z - who.z)
			who.bump = true
			who.posted = false
			var line: Array = ASKS[n % ASKS.size()]
			var sex := "f" if String(who.def.get("who", "")).begins_with("woman") else "m"
			var snd := "voice_c%s_%d" % [sex, n % ASKS.size() + 1]
			if n == 0 and KNOWN.has(g.last):              # word gets round
				line = KNOWN[g.last]
				snd = "voice_c%s_%s" % [sex, line[2]]
			g.voice(line[0], line[1] + 0.5, snd, 0.95)
			U["pop"] = who
			U["pop_until"] = t + line[1] + 0.35
			U["pop_move"] = t + 0.5
			U["ask_at"] = t + line[1] + randf_range(2.6, 4.6)
			U["asks"] = n + 1
	if inside and not block and ((U.get("asks", 0) >= 3 and depth > 7.0) or depth > 21.0):
		U["block"] = true
	if U.get("block", false) and staff.filter(func(s) -> bool: return s != pop).all(func(s) -> bool: return s.posted):
		if g.say_once("block", "they are standing between you and the way you came in.", 5.5):
			g.say("there is a door at the back.", 4.5)


func upper_enter(o: Dictionary) -> void:
	var u: Dictionary = data.upper
	var p = g.player
	var sp: Array = u.spawn
	p.x = sp[0]
	p.y = u.floor
	p.z = sp[2]
	p.yaw = sp[3]
	p.pitch = 0.0
	U = { "t": 0.0, "region": "", "film": 0.0, "frame": 0, "ping": 6.0 }
	bath.peek(g.colliders.size())
	show("bath", false)
	_build_watch_door()
	for k in ["back", "bath"]:
		doors[k].open = 0.0
		doors[k].want = 0.0
	for q in folk("breakroom"):
		q.look = 0
		g.folk.play(q, "sit", 0.0)
	for s in folk("dept", func(q) -> bool: return q.k == "staff"):
		s.posted = false
		s.x = s.def.p[0]
		s.z = s.def.p[1]
		s.bump = false
	if o.get("at", "") == "hall":
		p.x = 2.0
		p.z = uz(47.5)
		p.yaw = PI / 2.0
	if o.get("at", "") == "dept":
		p.x = 0.0
		p.z = uz(20.0)
		p.yaw = 0.0
	if o.get("at", "") == "cinema":
		p.x = (u.cinema[0] + u.cinema[2]) * 0.5
		p.z = (u.cinema[1] + u.cinema[3]) * 0.5
	g.fade(1.0, Color.WHITE, 0)
	g.fade(0.0, Color.WHITE, 2600)


func open_bath() -> void:
	doors.bath.want = 1.0
	g.audio.swing()
	show("bath", true)
	bath.layout(true)


# One of the doors in the staff hallway has a red lamp over it, once you have been through all this before.
var _watch_lamp: Node3D
const WATCH_DOOR := [-16.5, 553.35]

func _build_watch_door() -> void:
	if _watch_lamp == null:
		var y: float = data.upper.floor
		_watch_lamp = Node3D.new()
		_watch_lamp.position = Vector3(WATCH_DOOR[0], y, WATCH_DOOR[1])
		zone("staffhall").group.add_child(_watch_lamp)
		var red := Clues.flat(Color(0.5, 0.02, 0.02), 0.3)
		red.emission_enabled = true
		red.emission = Color(1.0, 0.06, 0.04)
		red.emission_energy_multiplier = 2.6
		Tests._part(_watch_lamp, Tests._box(0.30, 0.13, 0.06), Vector3(0, 2.26, -0.05), Clues.flat(Color(0.06, 0.06, 0.06), 0.5))
		Tests._part(_watch_lamp, Tests._box(0.24, 0.08, 0.02), Vector3(0, 2.26, -0.085), red)
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.albedo_color = Color(0.20, 0.27, 0.32)
		gm.albedo_texture = _soft()
		var under: MeshInstance3D = Clues.quad(1.1, 0.9, gm)      # the flicker of screens under the door
		under.position = Vector3(0, 0.012, -0.05)
		under.rotation.x = -PI / 2.0
		_watch_lamp.add_child(under)
	_watch_lamp.visible = g.dream > 1


static func _soft() -> GradientTexture2D:
	var gr := Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gr.colors = PackedColorArray([Color(1, 1, 1), Color(0.3, 0.3, 0.3), Color(0, 0, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	return gt


func upper_update(dt: float, t: float, _moved: float) -> void:
	var u: Dictionary = data.upper
	var p = g.player
	U.t += dt
	var region := "lobby"
	if g.in_rect(u.cinema, p.x, p.z): region = "cinema"
	elif g.in_rect(u.dept.rect, p.x, p.z): region = "dept"
	elif g.in_rect(u.breakroom.rect, p.x, p.z, 0.2): region = "break"
	elif g.in_rect(u.hall.rect, p.x, p.z, 0.3): region = "hall"
	elif p.x < u.hall.rect[0]: region = "bath"
	if region != U.region:
		U.region = region
		# eyes get used to each room: the dark-carpeted ones are exposed up, and the windows burn out
		match region:
			"cinema": g.set_grade({ "exposure": 2.3, "bloom": 0.8, "sat": 0.8, "grain": 0.08 })
			"hall", "bath": g.set_grade({ "exposure": 2.3, "bloom": 0.5, "sat": 0.75, "grain": 0.07 })
			"dept": g.set_grade({ "exposure": 2.5, "bloom": 0.45, "sat": 0.9, "grain": 0.055 })
			"break": g.set_grade({ "exposure": 1.5, "bloom": 0.5, "sat": 0.9, "grain": 0.055 })
			_: g.set_grade({ "exposure": 2.0, "bloom": 0.5, "sat": 0.9, "grain": 0.055 })
	match region:
		"cinema": g.audio.mix({ "indoor": 0.25, "muzak": 0.0, "ocean": 0.0, "tones": 0.55, "hum": 0.0, "air": 0.15, "radio": 0.0, "clock": 0.0 })
		"dept": g.audio.mix({ "indoor": 0.9, "muzak": 0.25, "ocean": 0.0, "tones": 0.2, "hum": 0.2, "air": 0.2, "radio": 0.3, "clock": 0.0 })
		"break": g.audio.mix({ "indoor": 0.4, "muzak": 0.0, "ocean": 0.0, "tones": 0.35, "hum": 0.6, "air": 0.1, "radio": 0.12, "clock": 0.6 })
		"hall", "bath": g.audio.mix({ "indoor": 0.3, "muzak": 0.0, "ocean": 0.0, "tones": 0.45, "hum": 0.8, "air": 0.45, "radio": 0.0, "clock": 0.0 })
		_: g.audio.mix({ "indoor": 0.7, "muzak": 0.3, "ocean": 0.14, "tones": 0.2, "hum": 0.1, "air": 0.25, "radio": 0.0, "clock": 0.0 })

	# the wall of windows
	if region == "lobby" and g.in_rect(u.windows, p.x, p.z, 1.5):
		if g.say_once("sea1", "behind the mall there is an ocean.", 4.5):
			g.say("the wave is as tall as a skyscraper. it does not move.", 5.5)
	# the cinema: one film
	if not movie.is_empty():
		U.film += dt
		if not memories.is_empty() and (U.film > 2.7 or not U.has("showing")):
			U.film = 0.0
			U.frame = (U.frame + 1) % memories.size()
			U["showing"] = true
			for m in movie:
				m.set_shader_parameter("use_tex", true)
				m.set_shader_parameter("tex", memories[U.frame].tex)
		# the picture was taken at the light of the place it shows; this room is exposed for the dark
		var fl := (0.62 if U.has("showing") else 0.35) * (0.9 + 0.12 * sin(t * 33.0) * sin(t * 7.3)) * (0.25 if U.film < 0.12 else 1.0)
		for m in movie:
			m.set_shader_parameter("color", Vector3(fl, fl, fl))
	if region == "cinema":
		g.say_once("cine1", "the cinema is showing one film: everything you have seen. watch closely.", 6.0)
	# the department store
	var inside := region == "dept"
	staff_tick(dt, t, inside)
	var want := ""
	var act := Callable()
	var bk: Dictionary = u.dept.back
	var bx: float = bk.hinge[0] + bk.w / 2.0
	var bz: float = bk.hinge[1]
	if doors.back.want == 0.0 and inside and dist(p.x, p.z, bx, bz) < 2.0:
		want = "leave through the back"
		act = func() -> void:
			doors.back.want = 1.0
			g.audio.swing()
	if swing_door(doors.back, dt) < 0.75:
		g.dyn_colliders.append([bk.hinge[0], bz - 0.1, bk.hinge[0] + bk.w, bz + 0.1])
	# the break room
	if region == "break":
		if not U.has("stood"):
			U["stood"] = t
			for q in folk("breakroom"):
				g.folk.play(q, "stand_up", 0.15)
				q.look = 1
			g.say("everyone at the table stands up.", 4.0)
		if t > U.stood + 1.3 and t > U.get("out_at", 0.0):
			U["out_at"] = t + 3.2
			g.voice("\u201cget out.\u201d" if U.has("outs") else "\u201cGET OUT!\u201d", 2.2, "voice_getout_%d" % (2 if U.has("outs") else 1), 1.0)
			U["outs"] = U.get("outs", 0) + 1
			g.audio.murmur(3)
			g.fx.shake = 0.5
		g.fx.shake *= 0.94
	elif U.has("stood"):
		g.fx.shake = 0.0
		for q in folk("breakroom"):
			g.folk.face(q, p.x, p.z, dt, 2.0)
	# the staff hallway
	var bd: Dictionary = u.hall.bath_door
	if region == "hall":
		if p.x < -9.0 and not U.has("voice"):
			U["voice"] = true
			g.audio.knock()
			g.voice("\u201cyou shouldn\u2019t be here.\u201d", 3.4, "voice_shouldnt", 1.0)
		if g.dream > 1:
			g.say_once("redlamp", "there is a red lamp on over one of the doors. it was not on before.", 5.0)
			if absf(p.x - WATCH_DOOR[0]) < 1.0 and not U.has("in"):
				want = "go in"
				act = func() -> void:
					U["in"] = true
					g.lock_move = true
					g.audio.swing()
					g.fade(1.0, Color.BLACK, 600)
					g.after(1.2, func() -> void:
						if g.stage_name == "upper": g.go_stage("watch"))
		if doors.bath.want == 0.0 and dist(p.x, p.z, bd.p[0], bd.p[2]) < 1.9:
			want = "open the door"
			act = open_bath
	if swing_door(doors.bath, dt) < 0.75:
		g.dyn_colliders.append([bd.p[0] - 0.1, bd.p[2] - bd.w / 2.0, bd.p[0] + 0.1, bd.p[2] + bd.w / 2.0])
	g.prompt(want, act)
	# the way on: out through the back of the store; then the door at the end of the hallway
	U.ping -= dt
	if U.ping < 0.0 and doors.bath.want == 0.0 and region != "break":
		U.ping = 5.0
		var goal := Vector3(bx, u.floor + 1.0, bz) if region != "hall" else Vector3(bd.p[0], u.floor + 1.0, bd.p[2])
		if dist(p.x, p.z, goal.x, goal.z) > 3.0: clues.ping(goal, 2000.0, 0.17, 80.0)
	# through it: the toilets. once you are in and not looking back, the door is not there any more
	if doors.bath.want > 0.0:
		bath.layout(false)
		var back: float = (bd.p[0] - p.x) * -sin(p.yaw) + (bd.p[2] - p.z) * -cos(p.yaw)
		if p.x < bd.p[0] - 5.5 and back < 0.0:
			g.go_stage("bath", { "keep": true })


# ============================================================ 6. a hospital hallway; an airport
func init_hosp() -> void:
	var h: Dictionary = data.hosp
	doors["hosp"] = make_door("hosp_door", "hosp", h.door.hinge[0], 0.0, h.door.hinge[1], 0.0, 1.5)
	doors["day"] = make_door("day_door", "airport", h.day_door.hinge[0], 0.0, h.day_door.hinge[1], 0.0, -1.35)
	# behind the door you came through there is nothing
	var dark := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 2.4)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.008, 0.012, 0.012)
	m.disable_fog = true
	q.material = m
	dark.mesh = q
	dark.position = Vector3(h.entry[0], 1.2, h.entry[2] + 0.55)
	dark.rotation.y = PI
	dark.layers = World.L_STATIC
	zone("hosp").group.add_child(dark)


# The airport. You have no ticket; the machine gives you one, with a symbol on it. Your gate is the one with that symbol
# over it, until you get there. Then it is another one. Then it is not a gate at all.
const GATES := [127.0, 112.0, 97.0]
var _kiosk: Node3D
var _gate_boards: Array[Clues.Plate] = []
var _day_board: Clues.Plate

func _build_airport() -> void:
	var grp := zone("airport").group
	_kiosk = Node3D.new()
	_kiosk.position = Vector3(-298.2, 0.0, 130.5)
	grp.add_child(_kiosk)
	var body := w.live_material("kiosk", Color("c9c4b4"), 0.0, 0.45, { "detail": Vector4(0.05, 0.1, 0.0004, 7) })
	var dark := Clues.flat(Color(0.05, 0.05, 0.055), 0.3)
	Tests._part(_kiosk, Tests._box(0.62, 1.02, 0.46), Vector3(0, 0.51, 0), body)
	Tests._part(_kiosk, Tests._box(0.66, 0.06, 0.50), Vector3(0, 0.03, 0), dark)
	var head := Node3D.new()
	head.position = Vector3(0, 1.22, -0.02)
	head.rotation.x = -0.30
	_kiosk.add_child(head)
	Tests._part(head, Tests._box(0.62, 0.50, 0.26), Vector3.ZERO, body)
	Tests._part(head, Tests._box(0.50, 0.36, 0.02), Vector3(0, 0.03, 0.125), dark)
	var glow := Clues.flat(Color(0.9, 0.5, 0.1), 0.3)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.10, 0.045, 0.01)
	var scr: MeshInstance3D = Clues.quad(0.44, 0.30, glow)
	scr.position = Vector3(0, 0.03, 0.138)
	head.add_child(scr)
	var bar := Clues.flat(Clues.AMBER, 0.3)
	bar.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bar.albedo_color = Clues.AMBER * 1.4
	for q in [[0.0, 0.11, 0.34, 0.018], [-0.05, 0.07, 0.24, 0.018], [0.0, -0.05, 0.12, 0.05]]:
		var ln: MeshInstance3D = Clues.quad(q[2], q[3], bar)
		ln.position = Vector3(q[0], q[1] + 0.03, 0.141)
		head.add_child(ln)
	Tests._part(_kiosk, Tests._box(0.24, 0.016, 0.02), Vector3(0, 0.86, 0.232), dark)      # the slot
	var lip := Tests._part(_kiosk, Tests._box(0.20, 0.002, 0.07), Vector3(0, 0.862, 0.262), Clues.flat(Color(0.9, 0.88, 0.8), 0.8))
	lip.name = "lip"
	# over each gate: a lit board
	for z in GATES:
		Tests._part(grp, Tests._box(0.10, 1.62, 1.62), Vector3(-280.22, 4.15, z), Clues.flat(Color(0.03, 0.03, 0.035), 0.35))
		_gate_boards.append(clues.plate(grp, Vector3(-280.29, 4.15, z), -PI / 2.0, 1.5, -1, Color(0.03, 0.028, 0.025), Clues.AMBER, 2.2, 0.0))
	Tests._part(grp, Tests._box(1.12, 1.12, 0.08), Vector3(-300.0, 3.05, 84.22), Clues.flat(Color(0.03, 0.03, 0.035), 0.35))
	_day_board = clues.plate(grp, Vector3(-300.0, 3.05, 84.28), 0.0, 1.0, Clues.TICKET, Color(0.03, 0.028, 0.025), Clues.AMBER, 2.2, -1.0)
	_day_board.ink.albedo_color.a = 0.0


## What the boards over the gates say. right: which of them is yours (-1: none, and they have gone out).
func _boards(right: int) -> void:
	var mine: int = clues.deck[Clues.TICKET]
	var others := range(5).filter(func(n: int) -> bool: return n != mine)
	others.shuffle()
	for i in 3:
		var b := _gate_boards[i]
		b.ink.albedo_texture = clues.tex[mine if i == right else others[i]]
		b.ink.albedo_color.a = 0.0 if right < 0 else 1.0
	_day_board.ink.albedo_texture = clues.tex[mine]
	_day_board.ink.albedo_color.a = 1.0 if right < 0 else 0.0


## The boards turn over for a while, and stop somewhere else. Some of the people have gone.
func _flip_boards(right: int) -> void:
	g.audio.play("sfx_flipboard", 1.0)
	for i in 7:
		g.after(0.16 * i, func() -> void:
			for b in _gate_boards: b.ink.albedo_texture = clues.tex[randi() % 5])
	g.after(1.2, _boards.bind(right))
	for q in folk("airport"):
		if q.ambient and randf() < 0.45:
			q.gone = true
			q.gone_t = 1e6


func hosp_enter(o: Dictionary) -> void:
	var h: Dictionary = data.hosp
	var p = g.player
	p.y = 0.0
	if not o.get("keep", false):
		p.x = h.entry[0]
		p.z = h.entry[2] - 1.0
		p.yaw = 0.0
		p.pitch = 0.0
	for n in ["hosp", "airport"]:
		zone(n).group.position = Vector3.ZERO
	HP = { "t": 0.0, "shut": false, "opening": 0.0, "flap": 0.0, "out": false, "step": "ticket", "gate": 1 + randi() % 2, "ping": 3.0, "wait": 0.0 }
	clues.ticket_on = false
	_kiosk.get_node("lip").visible = true
	_boards(HP.gate)
	doors.hosp.open = 1.0
	doors.hosp.want = 1.0
	doors.day.open = 0.0
	doors.day.want = 0.0
	if o.get("at", "") == "airport":
		p.z = h.airport[3] - 3.0
		HP.shut = true
		doors.hosp.open = 0.0
		doors.hosp.want = 0.0


func hosp_update(dt: float, _t: float, _moved: float) -> void:
	var h: Dictionary = data.hosp
	var p = g.player
	var ly: float = h.entry[2] - p.z
	HP.t += dt
	if not HP.shut and ly > 1.4:
		HP.shut = true
		doors.hosp.want = 0.0
		g.audio.swing()
		g.after(0.38, g.audio.thud)
	var o := swing_door(doors.hosp, dt, 3.2)
	if HP.shut and o < 0.6:
		g.dyn_colliders.append([h.entry[0] - 0.6, h.entry[2] - 0.12, h.entry[0] + 0.6, h.entry[2] + 0.12])
	else:
		g.dyn_colliders.append([h.entry[0] - 0.8, h.entry[2] + 0.3, h.entry[0] + 0.8, h.entry[2] + 0.5])
	var f0: float = h.entry[2] - h.flare[0]
	var f1: float = h.entry[2] - h.flare[1]
	var k := smooth(f0, f1, ly)
	if ly > f0 + 4.0: g.say_once("hosp2", "the hallway is getting wider.", 4.0)
	var in_air: bool = g.in_rect(h.airport, p.x, p.z)
	if in_air:
		g.say_once("air1", "it is an airport. you have a flight to catch. you have no ticket.", 5.5)
	g.set_grade({ "density": 0.014 - 0.009 * k, "exposure": 1.0 + 0.08 * k, "sat": 0.8 + 0.08 * k })
	if in_air:
		HP.flap -= dt
		if HP.flap < 0.0:
			HP.flap = 5.0 + randf() * 6.0
			g.audio.flap(5 + randi() % 6)
	# the door at the far end
	var dd: Dictionary = h.day_door
	var far := dist(p.x, p.z, dd.p[0], dd.p[2])
	var want := ""
	var act := Callable()
	HP.wait = maxf(0.0, HP.wait - dt)
	g.dyn_colliders.append([-298.53, 130.25, -297.87, 130.75])
	var goal := Vector3(-298.2, 1.2, 130.8)
	match HP.step:
		"ticket":
			if dist(p.x, p.z, -298.2, 131.0) < 1.7:
				want = "take the ticket"
				act = func() -> void:
					HP.step = "gate"
					HP["tries"] = 0
					HP.ping = 2.0
					g.audio.play("sfx_ticket", 1.0)
					_kiosk.get_node("lip").visible = false
					clues.ticket_on = true
					clues.notice(Clues.TICKET)
					g.say_once("tick", "there is no flight on it. only a mark. find the gate with the same one.", 6.0)
		"gate":
			goal = Vector3(-281.2, 1.6, GATES[HP.gate])
			for i in 3:
				if p.x > -285.2 and absf(p.z - GATES[i]) < 2.3 and HP.wait == 0.0:
					want = "show your ticket"
					act = _show_ticket.bind(i)
		"door":
			goal = Vector3(dd.p[0], 1.6, dd.p[2])
	if in_air and HP.opening == 0.0:
		HP.ping -= dt
		if HP.ping < 0.0:
			HP.ping = 4.2
			clues.ping(goal, { "ticket": 500.0, "gate": 1000.0, "door": 2000.0 }[HP.step], 0.22, 60.0)
	if in_air and far < 7.0 and HP.step != "door":
		g.say_once("day1", "a door, with daylight around its edges. it is not your gate.", 5.0)
	if HP.opening == 0.0 and far < 2.0 and HP.step == "door":
		want = "open the door"
		act = func() -> void:
			HP.opening = 0.001
			doors.day.want = 1.0
			clues.ticket_on = false
			g.audio.swing()
	g.prompt(want, act)
	swing_door(doors.day, dt, 0.9)
	if HP.opening == 0.0:
		g.dyn_colliders.append([dd.hinge[0] - 0.1, dd.hinge[1] - 0.08, dd.hinge[0] + dd.w + 0.1, dd.hinge[1] + 0.08])
	else:
		HP.opening += dt
		g.set_grade({ "exposure": 1.1 + HP.opening * 1.6, "bloom": 0.6 + HP.opening })
		if HP.opening > 0.9 and not HP.out:
			HP.out = true
			g.fade(1.0, Color.WHITE, 1100)
			g.after(1.25, func() -> void:
				if g.stage_name == "hosp": g.go_stage("beach"))
	if in_air:
		g.audio.mix({ "indoor": 0.8, "muzak": 0.18, "ocean": 0.0, "tones": 0.2, "hum": 0.15, "air": 0.5, "radio": 0.0, "clock": 0.0 })
	else:
		g.audio.mix({ "indoor": 0.3, "muzak": 0.0, "ocean": 0.0, "tones": 0.35, "hum": 0.5, "air": 0.35, "radio": 0.0, "clock": 0.35 })


func _show_ticket(i: int) -> void:
	HP.wait = 2.5
	if i != HP.gate:
		g.audio.play("synth_ding", 0.4, 0.55)
		g.say("this is not your gate.", 3.0)
		return
	HP.tries += 1
	HP.ping = 7.5
	g.audio.bell()
	if HP.tries == 1:
		HP.gate = [2, 2, 0][i] if i != 1 else (0 if randf() < 0.5 else 2)
		_flip_boards(HP.gate)
		g.after(1.4, func() -> void: g.voice("\u201cyour flight is boarding. the gate has changed.\u201d", 5.6, "voice_pa_gate", 1.0))
	else:
		HP.step = "door"
		_flip_boards(-1)
		g.after(1.4, func() -> void: g.voice("\u201cthis is the last call for your flight.\u201d", 4.8, "voice_pa_last", 1.0))
		g.after(6.4, func() -> void:
			if g.stage_name == "hosp": g.say_once("nogate", "none of the gates are yours now. the door at the far end is.", 5.5))


func hosp_exit() -> void:
	clues.ticket_on = false


# ================================================================== 7. the beach; the trolley
static func polyline(pts: Array) -> Dictionary:
	var cum := [0.0]
	for i in range(1, pts.size()):
		cum.append(cum[i - 1] + Vector2(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]).length())
	return { "pts": pts, "cum": cum, "len": cum[-1] }


## A point s metres along a path: [x, z, heading].
static func along(pl: Dictionary, s: float) -> Array:
	s = clampf(s, 0.0, pl.len)
	var cum: Array = pl.cum
	var i := 1
	while i < cum.size() - 1 and cum[i] < s:
		i += 1
	var a: Array = pl.pts[i - 1]
	var b: Array = pl.pts[i]
	var f: float = (s - cum[i - 1]) / maxf(1e-6, cum[i] - cum[i - 1])
	return [a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, atan2(-(b[1] - a[1]), b[0] - a[0])]


func init_shore() -> void:
	var sh: Dictionary = data.shore
	if not sh.has("coaster"):
		return
	var pts: Array = sh.coaster.pts
	coaster_cum = [0.0]
	for i in range(1, pts.size() + 1):
		var a: Array = pts[i - 1]
		var b: Array = pts[i % pts.size()]
		coaster_cum.append(coaster_cum[i - 1] + Vector3(b[0] - a[0], b[1] - a[1], b[2] - a[2]).length())
	coaster_len = coaster_cum[-1]
	var box := BoxMesh.new()
	box.size = Vector3(1.9, 0.8, 1.1)
	box.material = w.live_material("coaster_car", Color("9a1f1a"), 0.1, 0.45, { "rim": 0.2, "detail": Vector4(0.08, 0.12, 0.0005, 6) })
	coaster = MultiMesh.new()
	coaster.transform_format = MultiMesh.TRANSFORM_3D
	coaster.mesh = box
	coaster.instance_count = 10
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = coaster
	mmi.layers = World.L_DYN | World.L_SUN
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := -lo
	for q in pts:
		lo = lo.min(Vector3(q[0], q[1], q[2]))
		hi = hi.max(Vector3(q[0], q[1], q[2]))
	mmi.custom_aabb = AABB(lo - Vector3(3, 3, 3), hi - lo + Vector3(6, 6, 6))
	zone("beach").group.add_child(mmi)
	_build_bell()


# A bell on a post beside the rails. Ring it, and the trolley comes.
const BELL := Vector3(5.0, 0.0, 613.6)
var _bell: Node3D
var _bell_swing := 0.0

func _build_bell() -> void:
	var post := Node3D.new()
	post.position = BELL
	zone("beach").group.add_child(post)
	var wood := w.live_material("bell_post", Color("e8e2d4"), 0.0, 0.7, { "detail": Vector4(0.12, 0.15, 0.0012, 9) })
	var brass := w.live_material("bell_brass", Color("b98a3a"), 0.9, 0.28, { "detail": Vector4(0.1, 0.15, 0.0004, 14) })
	var parts: Array = [Tests._part(post, Tests._box(0.12, 2.15, 0.12), Vector3(0, 1.075, 0), wood), Tests._part(post, Tests._box(0.10, 0.10, 0.55), Vector3(0, 2.05, -0.24), wood),
		Tests._part(post, Tests._box(0.05, 0.05, 0.42), Vector3(0, 1.86, -0.14), wood)]
	parts[2].rotation.x = 0.75
	_bell = Node3D.new()
	_bell.position = Vector3(0, 1.98, -0.42)
	post.add_child(_bell)
	var sf := SurfaceTool.new()
	sf.begin(Mesh.PRIMITIVE_TRIANGLES)
	sf.set_smooth_group(0)
	Bath._lathe(sf, [[0.005, 0.0], [0.05, -0.01], [0.075, -0.05], [0.082, -0.12], [0.10, -0.19], [0.135, -0.235], [0.128, -0.237], [0.07, -0.12], [0.005, -0.03]], 22, 1.0, 1.0)
	sf.generate_normals()
	parts.append(Tests._part(_bell, sf.commit(), Vector3.ZERO, brass))
	parts.append(Tests._part(_bell, Tests._cyl(0.010, 0.010, 0.55), Vector3(0, -0.42, 0), wood))
	parts.append(Tests._part(_bell, Tests._cyl(0.022, 0.028, 0.07), Vector3(0, -0.70, 0), w.live_material("bell_knot", Color("a3182a"), 0.0, 0.8)))
	for m in parts: m.layers = World.L_DYN | World.L_SUN


func coaster_at(s: float) -> Vector3:
	var pts: Array = data.shore.coaster.pts
	var n := pts.size()
	s = fposmod(s, coaster_len)
	var i := 1
	while i < n and coaster_cum[i] < s:
		i += 1
	var a: Array = pts[i - 1]
	var b: Array = pts[i % n]
	var f: float = (s - coaster_cum[i - 1]) / maxf(1e-6, coaster_cum[i] - coaster_cum[i - 1])
	return Vector3(a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f)


func coaster_tick(dt: float) -> void:
	if coaster == null:
		return
	var v1 := coaster_at(coaster_u)
	coaster_u += (7.0 + maxf(0.0, 24.0 - v1.y) * 0.75) * dt
	for k in 10:
		var s := coaster_u - (k % 5) * 2.2 + (coaster_len * 0.5 if k >= 5 else 0.0)
		var a := coaster_at(s)
		var dir := (coaster_at(s + 0.6) - a).normalized()
		var basis := Basis(Quaternion(Vector3.RIGHT, dir)) if dir.length_squared() > 0.5 else Basis.IDENTITY
		coaster.set_instance_transform(k, Transform3D(basis, a + basis * Vector3(0.0, 0.55, 0.0)))


func tro_place() -> void:
	var grp := zone("trolley").group
	grp.position = Vector3(tro.x, 0.0, tro.z)
	grp.rotation.y = tro.yaw


## Run the trolley along its path, slowing for the end of it: [arrived, how far it turned].
func tro_run(dt: float, vmax: float, acc := 2.2) -> Array:
	var path: Dictionary = tro.path
	var left: float = path.len - tro.s
	var want := minf(vmax, sqrt(2.0 * acc * maxf(0.0, left)) + 0.15)
	tro.v += clampf(want - tro.v, -acc * 2.0 * dt, acc * dt)
	tro.s = minf(path.len, tro.s + tro.v * dt)
	var at := along(path, tro.s)
	var turn: float = angle_difference(tro.yaw, at[2]) * minf(1.0, dt * 1.6)
	tro.x = at[0]
	tro.z = at[1]
	tro.yaw += turn
	return [left < 0.05, turn]


func seat_world(sx: float, sz: float) -> Vector2:
	var yaw: float = tro.yaw
	return Vector2(tro.x + sx * cos(yaw) + sz * sin(yaw), tro.z - sx * sin(yaw) + sz * cos(yaw))


func trolley_tick(dt: float, t: float) -> Array:
	var p = g.player
	var sh: Dictionary = data.shore
	var td: Dictionary = zone("trolley").def.trolley
	var route: Array = sh.route
	var riders := folk("trolley", func(q) -> bool: return q.k == "applaud")
	var want := ""
	var act := Callable()
	match tro.state:
		"away":
			show("trolley", false)
			if BE.t > 120.0 or BE.get("now", false):
				var sx := clampf(p.x, route[2][0], route[4][0] - 8.0)
				tro.path = polyline([route[0], [sx, route[0][1]]])
				tro.s = 0.0
				tro.v = 9.0
				tro.yaw = 0.0
				tro.state = "arriving"
				show("trolley", true)
				for q in riders: g.folk.play(q, "sit", 0.0)
				g.audio.tram()
				g.say("a trolley is coming down the beach.", 4.5)
		"arriving":
			if tro_run(dt, 9.0)[0]:
				tro.state = "stopped"
				tro.v = 0.0
				BE["stop_t"] = t
				for q in riders:
					g.folk.play(q, "applaud", 0.3)
					q.look = 1
				g.audio.applause(1.0)
				g.say("everyone on board is applauding you.", 4.5)
		"stopped":
			if t > BE.get("clap", 0.0):
				BE["clap"] = t + 3.4
				g.audio.applause(0.6)
			if t > BE.stop_t + 3.0 and not BE.has("offer"):
				BE["offer"] = true
				g.voice("\u201ci can take you anywhere you want to go.\u201d", 4.5, "voice_drv_any", 1.0)
			for col in zone("trolley").def.colliders:
				g.dyn_colliders.append([col[0] + tro.x, col[1] + tro.z, col[2] + tro.x, col[3] + tro.z])
			if dist(p.x, p.z, tro.x, tro.z + td.wide / 2.0 + 0.7) < 2.4:
				want = "get on"
				act = func() -> void:
					tro.state = "boarding"
					BE["board"] = 0.0
					BE["from"] = Vector3(p.x, p.y, p.z)
					g.lock_move = true
		"boarding":
			BE.board += dt / 1.1
			var k := smooth(0.0, 1.0, BE.board)
			var seat := seat_world(td.seat[0], -td.seat[1])
			var from: Vector3 = BE.from
			p.x = from.x + (seat.x - from.x) * k
			p.z = from.z + (seat.y - from.z) * k
			p.y = td.deck * k
			g.fx.lift = -0.42 * k
			g.sync()
			if BE.board >= 1.0:
				tro.state = "riding"
				BE["ride_t"] = 0.0
				var pts := [[tro.x, tro.z]]
				for i in route.size():
					var r: Array = route[i]
					if (i >= 4 or r[0] > tro.x + 6.0) and (r[0] > tro.x + 2.0 or r[1] < tro.z - 1.0):
						pts.append(r)
				tro.path = polyline(pts)
				tro.s = 0.0
				tro.v = 0.0
				g.audio.tram()
				for q in riders:
					q.look = 0
					g.folk.play(q, "sit", 0.6)
		"riding":
			BE.ride_t += dt
			var res := tro_run(dt, 6.2, 1.2)
			var seat := seat_world(td.seat[0], -td.seat[1])
			p.x = seat.x
			p.z = seat.y
			p.y = td.deck
			p.yaw += res[1]
			g.fx.lift = -0.42
			g.fx.shake = 0.1 * tro.v / 6.0
			g.sync()
			var f: float = tro.s / tro.path.len
			if f > 0.35 and not BE.has("fine1"):
				BE["fine1"] = true
				g.voice("\u201cyou\u2019re fine.\u201d", 3.2, "voice_drv_fine", 1.0)
			if f > 0.7 and not BE.has("fine2"):
				BE["fine2"] = true
				g.voice("\u201cyou\u2019re going to be fine.\u201d", 3.6, "voice_drv_fine2", 1.0)
			if res[0]:
				tro.state = "school"
				BE["school_t"] = t
				g.fx.shake = 0.0
				g.voice("\u201cthis is your stop.\u201d", 3.5, "voice_drv_stop", 1.0)
		"school":
			if not BE.has("off") and t > BE.school_t + 1.6:
				BE["off"] = 0.001
				BE["from"] = Vector3(p.x, p.y, p.z)
			if BE.has("off") and BE.off < 1.0:
				BE.off = minf(1.0, BE.off + dt / 1.2)
				var k := smooth(0.0, 1.0, BE.off)
				var from: Vector3 = BE.from
				var tx: float = tro.x - 2.3
				p.x = from.x + (tx - from.x) * k
				p.z = from.z + (tro.z - from.z) * k
				p.y = from.y * (1.0 - k)
				g.fx.lift = -0.42 * (1.0 - k)
				g.sync()
				if BE.off >= 1.0:
					g.lock_move = false
					BE["leave_t"] = t + 5.0
					tro.path = polyline([[tro.x, tro.z], [tro.x, tro.z - 60.0]])
					tro.s = 0.0
					tro.v = 0.0
			if BE.get("off", 0.0) >= 1.0 and t > BE.leave_t:
				if tro_run(dt, 7.0, 1.0)[0]:
					tro.state = "gone"
					show("trolley", false)
	if tro.state != "away" and tro.state != "gone":
		tro_place()
	return [want, act]


func shore_ambient(dt: float, t: float) -> void:
	coaster_tick(dt)
	gain("hotel_top", 0.75 + 0.35 * sin(t * 8.2) * sin(t * 1.3))


func beach_enter(o: Dictionary) -> void:
	var sh: Dictionary = data.shore
	var p = g.player
	p.x = sh.spawn[0]
	p.y = 0.0
	p.z = sh.spawn[2]
	p.yaw = sh.spawn[3]
	p.pitch = 0.0
	BE = { "t": 0.0, "now": o.has("trolley"), "ping": 9.0 }
	tro.state = "away"
	show("trolley", false)
	g.fade(1.0, Color.WHITE, 0)
	g.fade(0.0, Color.WHITE, 3000)


func beach_update(dt: float, t: float, _moved: float) -> void:
	var sh: Dictionary = data.shore
	var p = g.player
	BE.t += dt
	var d_park: float = maxf(0.0, sh.park[0] - 50.0 - p.x)
	var d_hotel: float = maxf(0.0, p.x - (sh.hotel[0] + 12.0))
	if d_park < 22.0 and not BE.has("park"):
		BE["park"] = true
		g.say("the rides are running. pieces of the track are missing.", 5.5)
	if d_hotel < 22.0 and not BE.has("hotel"):
		BE["hotel"] = true
		g.say("there is a party on the top floor. you can hear it. you cannot see anyone.", 5.5)
	if p.z > sh.water - 6.0 and not BE.has("water"):
		BE["water"] = true
		g.say("there is nowhere left to go but the water.", 5.5)
	# the sand goes on down under the water, and so do you, as far as you can
	if not (tro.state in ["riding", "school", "boarding"]):
		var sea: Dictionary = sh.sea
		var s: float = maxf(0.0, p.z - sea.z0)
		p.y = -(sea.a * s + sea.b * s * s)
		p.speed_k = 0.55 if s > 2.0 else 1.0
	var res := trolley_tick(dt, t)
	if tro.state == "away" and not BE.now:
		# the bell by the rails
		if BE.t > 14.0: g.say_once("bell", "there is a bell on a post, down by the rails.", 5.0)
		BE.ping -= dt
		if BE.ping < 0.0:
			BE.ping = 5.0
			clues.ping(BELL + Vector3(0, 1.8, 0), 2000.0, 0.22, 60.0)
		if dist(p.x, p.z, BELL.x, BELL.z - 0.4) < 1.7:
			res = ["ring the bell", func() -> void:
				BE.now = true
				_bell_swing = 1.0
				g.audio.bell()
				g.audio.tram()]
	if _bell != null:
		_bell_swing = maxf(0.0, _bell_swing - dt * 0.35)
		_bell.rotation.x = sin(t * 9.0) * 0.55 * _bell_swing + sin(t * 1.3) * 0.02
	g.dyn_colliders.append([BELL.x - 0.08, BELL.z - 0.08, BELL.x + 0.08, BELL.z + 0.08])
	g.prompt(res[0], res[1])
	shore_ambient(dt, t)
	var on_road: bool = tro.state in ["riding", "school"]
	g.audio.mix({ "indoor": 0.0, "muzak": 0.0, "ocean": 0.6 if on_road else 1.0, "tones": 0.12, "hum": 0.0, "air": 0.0, "radio": 0.0, "clock": 0.0,
		"arcade": clampf(1.1 - d_park / 70.0, 0.0, 1.0) * 0.9, "party": clampf(1.1 - d_hotel / 60.0, 0.0, 1.0) })
	# the school door, round the side of the building
	var sd: Array = sh.school_door
	if tro.state != "riding" and p.x < sd[0] - 0.25 and absf(p.z - sd[2]) < 1.3 and p.z < sh.spawn[2] - 20.0:
		g.go_stage("school", { "keep": true })


# ================================================================================ 8. the school
func school_enter(o: Dictionary) -> void:
	var sh: Dictionary = data.shore
	var p = g.player
	if not o.get("keep", false):
		p.x = sh.school_door[0] - 1.2
		p.z = sh.school_door[2]
		p.yaw = PI / 2.0
		p.pitch = 0.0
		show("trolley", false)
	else:
		show("trolley", tro.state != "gone" and tro.state != "away")
	p.y = data.school.floor
	SC = { "t": 0.0, "wake": o.has("wake"), "ping": 1.5 }
	if SC.wake:                                 # you would not drink it
		p.x = data.school.office_door[0]
		p.z = data.school.office_door[2] + 0.5
		p.yaw = -PI / 2.0
		p.pitch = 0.0
		tro.state = "gone"
		show("trolley", false)
		g.fade(1.0, Color.BLACK, 0)
		g.fade(0.0, Color.BLACK, 1500)
		g.audio.play("sfx_door_office", 0.8)
	else:
		g.say("inside, it is your elementary school.", 5.0)
	if o.has("test"):
		g.after(0.05, func(): g.go_stage("office", o))


func school_update(dt: float, t: float, _moved: float) -> void:
	var s: Dictionary = data.school
	var p = g.player
	SC.t += dt
	if SC.wake:
		_waking(dt, t)
		return
	if tro.state == "school": trolley_tick(dt, t)
	shore_ambient(dt, t)
	var in_class: bool = g.in_rect(s["class"], p.x, p.z)
	if in_class: g.say_once("sch3", "your desk is where you left it. you know which coat hook was yours.", 5.5)
	# the loudspeaker, and the door between the lockers that was never there
	if SC.t > 11.0 and g.say_once("sch_pa", "the loudspeaker in the ceiling clicks on.", 3.5):
		if not g.audio.play("sfx_pa_click", 1.0): g.audio.play("synth_ding", 0.3, 0.6)
		g.after(1.6, func(): g.voice("\u201c\u2026to the office, please.\u201d", 4.0, "voice_office", 1.0))
		g.after(5.5, func(): g.say("it said your name first.", 4.0))
	var od: Array = s.office_door
	var near_door: bool = dist(p.x, p.z, od[0], od[2]) < 1.5
	if near_door and not SC.has("going"):
		g.say_once("sch_door", "a door between the lockers. you do not remember a door here.", 5.0)
		g.prompt("go in", to_office)
	elif not SC.has("going"):
		g.prompt("")
	SC.ping -= dt
	if SC.t > 18.0 and SC.ping < 0.0 and not SC.has("going"):
		SC.ping = 5.0
		if not near_door: clues.ping(Vector3(od[0], 1.4, od[2]), 1000.0, 0.2, 40.0)
	g.audio.mix({ "indoor": 0.15, "muzak": 0.0, "ocean": 0.08 if in_class else 0.2, "tones": 0.2, "hum": 0.3, "air": 0.0, "radio": 0.0, "clock": 0.7, "arcade": 0.0, "party": 0.0 })


## You said no, three times. The corridor is empty, the doors at the end are full of daylight, and an alarm clock is going
## off. It is the tone. It always was.
func _waking(dt: float, t: float) -> void:
	var p = g.player
	shore_ambient(dt, t)
	var k := smooth(33.0, 47.5, p.x)
	SC.ping -= dt
	if SC.ping < 0.0:
		SC.ping = 1.25
		clues.ping(Vector3(50.0, 1.4, 555.0), 1000.0, 0.16 + 0.34 * k, 60.0)
	if SC.t > 1.5: g.say_once("wake1", "the school is empty. something is beeping.", 4.5)
	if p.x > 38.0: g.say_once("wake2", "it is an alarm clock.", 4.0)
	g.set_grade({ "exposure": 1.05 + 1.9 * k * k, "bloom": 0.75 + 0.6 * k })
	var od: Array = data.school.office_door
	if not SC.has("going"):
		if dist(p.x, p.z, od[0], od[2]) < 1.3 and SC.t > 6.0: g.prompt("go back in", to_office)
		else: g.prompt("")
	if p.x > 47.0 and not SC.has("going"):
		SC["going"] = true
		g.lock_move = true
		g.fade(1.0, Color.WHITE, 1700)
		g.after(3.4, g.end_dream.bind("refuse"))
	g.audio.mix({ "indoor": 0.05, "muzak": 0.0, "ocean": 0.35 * k, "tones": 0.0, "hum": 0.1, "air": 0.0, "radio": 0.0, "clock": 0.5, "arcade": 0.0, "party": 0.0 })


func to_office() -> void:
	if SC.has("going"):
		return
	SC["going"] = true
	g.lock_move = true
	g.clear_messages()
	g.audio.play("synth_thud", 0.3)
	g.fade(1.0, Color.BLACK, 700)
	g.after(1.5, func(): g.go_stage("office", {}))


# ================================================================================ 9. the office
func office_enter(o: Dictionary) -> void:
	var of: Dictionary = data.office
	var p = g.player
	p.x = of.door[0]
	p.z = of.door[2]
	p.y = of.floor
	p.yaw = -0.5
	p.pitch = -0.03
	p.vx = 0.0
	p.vz = 0.0
	g.audio.play("sfx_door_office", 1.0, 1.0, 0.5)
	# you are the height you were in third grade (see tests.gd), and you walk like it
	g.fx.lift = Tests.STAND_LIFT
	p.speed_k = 0.84
	g.sync()
	g.fade(0.0, Color.BLACK, 1800)
	if not o.has("test"): g.say("the door handle is level with your eyes. you are eight.", 5.0)
	tests.enter(o)


func office_update(dt: float, _t: float, _moved: float) -> void:
	var m := { "indoor": 0.0, "muzak": 0.0, "ocean": 0.0, "tones": 0.0, "hum": 0.55, "air": 0.12, "radio": 0.0, "clock": 0.85, "arcade": 0.0, "party": 0.0 }
	m.merge(tests.update(dt), true)
	g.audio.mix(m)


# ------------------------------------------------------------------------------------------- set-up
func init() -> void:
	clues = Clues.new(g, self)
	bath = Bath.new(g, self)
	watch = Watch.new(g, self)
	defs = {
		"mall": {
			"zones": MALL + ["lift"], "sky": true,
			"grade": { "exposure": 1.0, "fog": [0.42, 0.42, 0.38], "density": 0.006, "tint": [1.0, 0.99, 0.95], "bloom": 0.55, "grain": 0.055, "sat": 0.9, "warp": 0.0 },
			"enter": mall_enter, "update": mall_update, "exit": mall_exit,
		},
		"ride": {
			"zones": ["lift"], "haze": 0.0,
			"grade": { "exposure": 0.95, "fog": [0.012, 0.013, 0.015], "density": 0.0005, "tint": [0.97, 1.0, 1.02], "bloom": 0.85, "grain": 0.07, "sat": 0.85, "warp": 0.0 },
			"enter": ride_enter, "update": ride_update, "exit": ride_exit,
		},
		"hall": {
			"zones": ["lift", "hall_cap", "hall", "esc"], "haze": 1.2,
			"grade": { "exposure": 1.0, "fog": [0.47, 0.47, 0.43], "density": 0.019, "tint": [1.0, 0.99, 0.95], "bloom": 0.6, "grain": 0.06, "sat": 0.88, "warp": 0.0 },
			"enter": hall_enter, "update": hall_update, "exit": hall_exit,
		},
		"upper": {
			"zones": UPPER + ["sea", "beach"], "solid": UPPER, "sky": true, "mirror": "sea", "haze": 0.5, "floor_y": 14.0,
			"grade": { "exposure": 2.0, "fog": [0.62, 0.70, 0.74], "density": 0.0011, "tint": [1.0, 1.0, 0.98], "bloom": 0.5, "grain": 0.055, "sat": 0.9, "warp": 0.0 },
			"enter": upper_enter, "update": upper_update,
		},
		"bath": {
			"zones": ["bath"],
			"grade": { "exposure": 2.6, "fog": [0.10, 0.12, 0.10], "density": 0.045, "tint": [0.93, 1.0, 0.92], "bloom": 0.45, "grain": 0.085, "sat": 0.7, "warp": 0.04 },
			"enter": bath.enter, "update": bath.update, "exit": bath.leave,
		},
		"hosp": {
			"zones": ["hosp", "airport"],
			"grade": { "exposure": 1.0, "fog": [0.55, 0.60, 0.57], "density": 0.014, "tint": [0.95, 1.0, 0.98], "bloom": 0.6, "grain": 0.06, "sat": 0.8, "warp": 0.0 },
			"enter": hosp_enter, "update": hosp_update, "exit": hosp_exit,
		},
		"beach": {
			"zones": SHORE, "sky": true, "surface": "sand", "shadows": true, "mirror": "sea", "sky_gain": 1.9, "haze": 0.3,
			"grade": { "exposure": 0.42, "fog": [1.18, 1.33, 1.41], "density": 0.0011, "tint": [1.02, 1.0, 0.96], "bloom": 0.7, "grain": 0.05, "sat": 0.97, "warp": 0.0 },
			"enter": beach_enter, "update": beach_update,
		},
		"school": {
			"zones": SHORE, "sky": true, "shadows": true, "sky_gain": 1.9, "haze": 0.8,
			"grade": { "exposure": 1.05, "fog": [0.62, 0.66, 0.62], "density": 0.004, "tint": [1.03, 1.0, 0.93], "bloom": 0.75, "grain": 0.07, "sat": 0.82, "warp": 0.0 },
			"enter": school_enter, "update": school_update,
		},
		# here the dream stops looking like one: no haze, almost no grain, nothing soft. only what the lamps reach.
		"office": {
			"zones": ["office"], "haze": 0.0, "floor_y": 0.0, "surface": "carpet",
			"grade": { "exposure": 3.0, "fog": [0.02, 0.02, 0.018], "density": 0.0006, "tint": [1.0, 1.0, 0.98], "bloom": 0.35, "grain": 0.018, "sat": 1.0, "warp": 0.0 },
			"enter": office_enter, "update": office_update,
		},
		# the other side of the camera in the corner of its ceiling (only after the first dream)
		"watch": {
			"zones": ["office"], "solid": ["watch"], "haze": 0.0, "floor_y": 0.0, "surface": "carpet",
			"grade": { "exposure": 3.0, "fog": [0.0, 0.0, 0.0], "density": 0.0006, "tint": [0.96, 1.0, 1.02], "bloom": 0.6, "grain": 0.05, "sat": 0.9, "warp": 0.0 },
			"enter": watch.enter, "update": watch.update, "exit": watch.leave,
		},
	}
	init_lift()
	init_hall()
	init_upper()
	init_hosp()
	_build_airport()
	init_shore()
	tests = Tests.new(g, self)
	clues.build()


func always(_dt: float, _t: float) -> void:
	pass


## Start the dream again from the first place.
func reset() -> void:
	g.folk.reset_crowd()
	M = {}
	R = {}
	H = {}
	U = {}
	HP = {}
	BE = {}
	SC = {}
	for q in folk("food"):
		q.frozen = false
		q.crawl = 0.0
	tro.state = "away"
	bath.clear_portal()
	for n in ["hosp", "airport"]:
		zone(n).group.position = Vector3.ZERO
	for k in doors:
		doors[k].open = 0.0
		doors[k].want = 0.0
		swing_door(doors[k], 0.0)
	for m in movie:
		m.set_shader_parameter("use_tex", false)
	memories.clear()
	mem_n = 0
	clues.ticket_on = false
	tests.reset()


## Every time you come to a place.
func entered(sname: String) -> void:
	mem_t = g.time + 5.0
	g.ui.cue("")
	_place_men(sname)


# --------------------------------------------------------------------------------- the man in black
# After the first dream he is there before you: on a bench, at a table, among the people waiting for a flight, on the
# trolley. Turn away and he is gone.
const MEN := {
	"mall": [["cw", -24.1, -1.75, 0.0, 0.0], ["food", 3.62, -24.0, 0.0, PI / 2.0]],
	"hosp": [["airport", -311.98, 110.36, 0.0, PI / 2.0], ["airport", -291.02, 98.36, 0.0, -PI / 2.0]],
	"beach": [["trolley", 1.47, 0.625, 0.55, PI / 2.0]],
}
var _men := {}

func seat_man(zname: String, at) -> void:
	if at != null and not _men.has(zname):
		_men[zname] = g.folk.spawn_scan("agent", { "p": [at[0], at[1]], "yaw": at[3], "y": at[2] }, zone(zname))
	var q = _men.get(zname)
	if q == null:
		return
	q.y = NOWHERE if at == null else at[2]
	if at != null:
		q.x = at[0]
		q.z = at[1]
		q.yaw = at[3]
		q.look = 1
		q.ambient = zname != "trolley"
		q.seen = false
		q.gone = false


func _place_men(sname: String) -> void:
	if not MEN.has(sname):
		return
	var list: Array = MEN[sname]
	for m in list:                                 # whoever he sat in place of can have their seat back
		seat_man(m[0], null)
		for q in folk(m[0]):
			if dist(q.def.get("p", [1e6, 0])[0], q.def.get("p", [0, 1e6])[1], m[1], m[2]) < 0.2: q.y = q.def.get("y", 0.0)
	if g.dream < 2:
		return
	var pick: Array = list[randi() % list.size()]
	for q in folk(pick[0]):
		if dist(q.def.get("p", [1e6, 0])[0], q.def.get("p", [0, 1e6])[1], pick[1], pick[2]) < 0.2: q.y = NOWHERE
	seat_man(pick[0], [pick[1], pick[2], pick[3], pick[4]])


# ------------------------------------------------------------------------------------- what you looked at
## Keep what you are looking at now: the cinema shows these back to you, and so do the tests.
func remember() -> void:
	if World.lite.has("nomem") or g.time < mem_t or not KEEP.has(g.stage_name):
		return
	var rule: Array = KEEP[g.stage_name]
	if memories.filter(func(m: Dictionary) -> bool: return m.stage == g.stage_name).size() >= rule[0]:
		return
	mem_t = g.time + 1.0
	if absf(g.player.pitch) > 0.4 or absf(g.cam.global_position.y - g.player.y - g.player.eye) > 0.3 or _wall_ahead(3.5):
		return                                     # nothing to see: wait for a better one
	mem_t = g.time + rule[1]
	snap()


func _wall_ahead(far: float) -> bool:
	var p = g.player
	for i in 7:
		var d := far * (i + 1) / 7.0
		var x: float = p.x - sin(p.yaw) * d
		var z: float = p.z - cos(p.yaw) * d
		for c in g.colliders:
			if x > c[0] and x < c[2] and z > c[1] and z < c[3]:
				return true
	return false


func _eye(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var c := Camera3D.new()
	c.cull_mask = World.SEEN
	vp.add_child(c)
	g.add_child(vp)
	return vp


func snap() -> void:
	var held: int = memories.filter(func(m: Dictionary) -> bool: return m.has("eye")).size()
	if held >= eyes.size():
		eyes.append(_eye(Vector2i(384, 216)))
	var vp := eyes[held]
	var cam := vp.get_child(0) as Camera3D
	cam.fov = 66.0
	cam.near = g.cam.near
	cam.far = g.cam.far
	cam.global_transform = Transform3D(Basis.from_euler(Vector3(g.player.pitch * 0.5, g.player.yaw, 0.0)), g.cam.global_position)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	memories.append({ "tex": vp.get_texture(), "stage": g.stage_name, "order": mem_n, "eye": held })
	mem_n += 1


## In the order you saw them.
func pictures() -> Array:
	return memories


## The office, from the camera in the corner of its ceiling. live: go on looking.
func snap_office(live := false) -> void:
	if office_view == null:
		office_view = _eye(Vector2i(640, 360))
		var c := office_view.get_child(0) as Camera3D
		var rm: Array = data.office.room
		c.fov = 68.0
		c.near = 0.05
		c.far = 40.0
		c.look_at_from_position(Vector3(rm[2] - 0.22, 2.42, rm[3] - 0.25), Vector3(303.3, 0.75, 302.1))
	office_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_ONCE


## Write them down with the dream (main.gd, save_dream).
func keep_memories() -> Array:
	var out := []
	DirAccess.make_dir_recursive_absolute("user://mem")
	for m in memories:
		if not m.has("kept"):
			var im: Image = (m.tex as Texture2D).get_image()
			if im == null or im.is_empty() or im.save_jpg("user://mem/%d.jpg" % m.order, 0.9) != OK:
				continue
			m["kept"] = true
		out.append({ "stage": m.stage, "order": m.order })
	return out


func recall(list: Array) -> void:
	memories.clear()
	mem_n = 0
	for m in list:
		var path := "user://mem/%d.jpg" % int(m.order)
		mem_n = maxi(mem_n, int(m.order) + 1)
		if FileAccess.file_exists(path):
			var im := Image.load_from_file(path)
			if im != null: memories.append({ "tex": ImageTexture.create_from_image(im), "stage": String(m.stage), "order": int(m.order), "kept": true })


## Hooks for test runs (--steps files, bot.gd): jump the dream forward.
func debug(what: String) -> void:
	match what:
		"family": g.seen["family"] = true
		"open_bath": open_bath()
		"block": U["block"] = true
		"remember": snap()
		"trolley": BE["now"] = true
		"sit": tests.sit()
		"office": to_office()
		"closing": H.closing = 0.0
		"stall": bath.to_door()
		"bath1": bath.make_bad(1)
		"bath2": bath.make_bad(2)
		"ticket":
			HP.step = "gate"
			HP["tries"] = 0
			clues.ticket_on = true
		"cast": tests.cast()
		"seat": watch.sit()
		"down": R.t = 12.0
		_:
			if what.begins_with("t_"): tests.jump(what.substr(2))
