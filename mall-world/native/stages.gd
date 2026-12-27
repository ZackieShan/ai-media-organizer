extends RefCounted
## The dream, in the order it goes. Each stage is a place; walking is the only verb.
##
##   mall -> ride (the glass lift) -> hall (the hall that does not end, the escalator)
##   -> upper (windows on the sea, cinema, department store, break room, staff hallway)
##   -> bath (the toilets) -> hosp (hospital corridor, airport) -> beach (trolley) -> school -> office (the tests: tests.gd)

const SHORE_Y := -600.0                         # see blender/zones_b.py
const MALL := ["cw", "ce", "shops_w", "shops_e", "arcade", "court", "food"]
const UPPER := ["up_lobby", "cinema", "dept", "breakroom", "staffhall"]
const SHORE := ["sea", "beach", "trolley", "school", "classroom"]
const Tests := preload("res://native/tests.gd")

class Door:
	var node: Node3D
	var open := 0.0
	var want := 0.0
	var closed := 0.0
	var swing := 0.0

class Stall:
	var node: Node3D
	var key := ""
	var x := 0.0
	var z := 0.0
	var open := 0.0

var g                                           # the game (main.gd)
var w: World
var data: Dictionary
var defs := {}
var tests                                       # the tests at the end (tests.gd)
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
const E_V := 1.12
const E_GAP := 0.42

# the toilets
var bath_cells: World.Cells
var bath := { "ax": -34.6, "az": 0.0, "y": 14.0, "ci": 1 << 30, "cj": 1 << 30, "tries": 0, "exit": "", "half": false, "base": 0,
	"ni": 4, "nj": 3, "px": 9.0, "pz": 5.6, "A": 1.1, "x0": -3.3, "w": 1.3, "n": 6 }
var stalls: Array[Stall] = []
var stalls_live: Array[Stall] = []
var tried := {}
var portal: DreamView
var portal_quad: MeshInstance3D
var portal_off := Vector3.ZERO

# the cinema
var movie: Array = []
var memories: Array[SubViewport] = []
var mem_next := 0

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
var B := {}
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
	M = { "t": 0.0, "walked": 0.0, "leaving": 0.0, "frozen": false }
	lift_want = 0.0
	w.set_room_light(Vector3(0.26, 0.25, 0.22))
	lift_open = 0.0
	lift_home()
	sleeve.visible = false
	lift_solid()
	g.say_once("start", "you are standing outside a clothing store.", 4.0)
	g.say_once("start2", "you know this place. you have never been here.", 5.0)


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
	if M.walked > 14.0: g.say_once("gates", "some of the stores have their gates down. the lights are on. everything is in stock.", 6.0)
	if M.walked > 40.0: g.say_once("loops", "people shop. people eat. they walk past as if you were not there.", 6.0)
	if M.walked > 75.0: g.say_once("loops2", "you have seen that one walk past before.", 5.0)

	# the family in the food court
	var fdef: Dictionary = zone("food").def
	if fdef.has("familyTable"):
		var ft: Array = fdef.familyTable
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
		if M.frozen and d < 3.8:
			if g.say_once("skin", "closer. something is moving under their skin.", 5.0):
				g.audio.mix({ "tones": 0.6 })
			g.seen["family"] = true
		if d < 5.5: g.seen["family"] = true
	else:
		g.seen["family"] = true
	if M.t > 170.0: g.seen["family"] = true
	var family: bool = g.seen.has("family")
	if family and M.walked > 6.0:
		g.say_once("liftHint", "there is a glass elevator by the fountain.", 5.0)

	# the lift
	var near := dist(p.x, p.z, lift_x, lift_z - 2.2) < 5.5 or in_car()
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
			g.prompt("press a button", func() -> void:
				M.leaving = 0.001
				g.audio.slide())
		else:
			g.prompt("")
	lift_tick(dt)
	g.audio.mix({ "indoor": 1.0, "muzak": 0.5, "ocean": 0.0, "arcade": 0.0, "tones": 0.45 if M.frozen else 0.15, "hum": 0.12, "air": 0.3, "lift": 0.0, "radio": 0.0, "clock": 0.0, "party": 0.0 })


# ============================================================ 2. the lift goes down, then sideways
func ride_enter(o: Dictionary) -> void:
	if not o.get("keep", false): into_car()
	R = { "t": 0.0 }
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
	g.fade(0.9, Color.BLACK, 0)
	g.fade(0.0, Color.BLACK, 700)
	g.audio.thud()


func ride_update(dt: float, _t: float, _moved: float) -> void:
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
	if t > 5.0: g.say_once("fifty", "fifty floors. you stop counting.", 4.0)
	if t > 10.4: g.say_once("side", "it stops. then it starts to move sideways.", 4.5)
	lift_tick(dt)
	if t > 19.4:
		g.fx.shake = 0.0
		g.audio.rumble(0.0)
		g.go_stage("hall", { "keep": true })


func ride_exit() -> void:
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
	H = { "t": 0.0, "far": 0.0, "opened": false }
	layout_hall(0)
	w.set_room_light(Vector3(0.22, 0.22, 0.2))
	if o.has("escalator"):
		place_esc(5)
		p.x = hall_x
		p.z = esc_z + 6.0
		p.yaw = 0.0
		H.far = 200.0
		layout_hall(4)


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
		if north > 1.5: g.say_once("hall1", "the doors open on a part of the mall you have never seen.", 5.0)
		if north > 30.0: g.say_once("hall2", "a hundred storefronts. more. you cannot see the end of the hall.", 6.0)
		if north > 85.0: g.say_once("hall3", "every gate is down. every light is on.", 5.0)
		if H.far > 128.0 and hall_k == (1 << 30): place_esc(maxi(hall_j, 0) + 5)
		if hall_k < (1 << 30):
			var ly: float = esc_z - p.z
			if ly > -45.0: g.say_once("esc0", "an escalator.", 3.5)
			if ly > 0.45 and absf(p.x - hall_x) < 0.6:
				H["ride"] = ly
				H["out"] = false
				g.lock_move = true
				g.audio.rumble(0.25)
	else:
		var fwd := 1.0 if g.forward_held else 0.0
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
		if f > 0.16: g.say_once("esc1", "it is taking a very long time.", 4.5)
		if f > 0.42: g.say_once("esc2", "it is getting steeper.", 4.0)
		if f > 0.66: g.say_once("esc3", "steeper.", 3.0)
		g.set_grade({ "density": 0.019 + 0.02 * f, "exposure": 1.0 + 0.5 * smooth(0.8, 1.0, f) })
		if s > e_len - 1.4 and not H.out:
			H.out = true
			g.fade(1.0, Color.WHITE, 1200)
			g.after(1.3, func() -> void:
				if g.stage_name == "hall": g.go_stage("upper"))
	steps_tick(dt)
	g.audio.mix({ "indoor": 0.5 if riding else 0.9, "muzak": 0.12 if riding else 0.32, "tones": 0.45 if riding else 0.25, "hum": 0.3, "air": 0.25, "radio": 0.0 })


func hall_exit() -> void:
	g.audio.rumble(0.0)
	sleeve.visible = false


# ============================================================================ 4. the upper level
func init_upper() -> void:
	var u: Dictionary = data.upper
	bath.y = u.floor
	bath.az = uz(47.5)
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
			var snd := "voice_c%s_%d" % ["f" if String(who.def.get("who", "")).begins_with("woman") else "m", n % ASKS.size() + 1]
			g.voice(line[0], line[1] + 0.5, snd, 0.95)
			U["pop"] = who
			U["pop_until"] = t + line[1] + 0.35
			U["pop_move"] = t + 0.5
			U["ask_at"] = t + line[1] + randf_range(2.6, 4.6)
			U["asks"] = n + 1
			if n == 0: g.say("the staff see you.", 4.0)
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
	U = { "t": 0.0, "region": "", "film": 0.0, "frame": 0 }
	bath.base = g.colliders.size()
	bath.half = true
	bath.ci = 1 << 30
	bath.cj = 1 << 30
	show("bath", false)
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
	g.say("at the top, you do not know where anything is.", 5.0)


func open_bath() -> void:
	doors.bath.want = 1.0
	g.audio.swing()
	show("bath", true)
	zone("bath").group.position = Vector3(0.0, bath.y, 0.0)
	layout_bath(true)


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
		if g.say_once("sea1", "a wall of windows. behind the mall there is an ocean.", 5.5):
			g.say("there is no door to it.", 4.0)
			g.say("the wave is as tall as a skyscraper. it does not move.", 6.0)
	# the cinema: one film
	if not movie.is_empty():
		U.film += dt
		if not memories.is_empty() and (U.film > 2.7 or not U.has("showing")):
			U.film = 0.0
			U.frame = (U.frame + 1) % memories.size()
			U["showing"] = true
			for m in movie:
				m.set_shader_parameter("use_tex", true)
				m.set_shader_parameter("tex", memories[U.frame].get_texture())
		# the picture was taken at the light of the place it shows; this room is exposed for the dark
		var fl := (0.62 if U.has("showing") else 0.35) * (0.9 + 0.12 * sin(t * 33.0) * sin(t * 7.3)) * (0.25 if U.film < 0.12 else 1.0)
		for m in movie:
			m.set_shader_parameter("color", Vector3(fl, fl, fl))
	if region == "cinema":
		if g.say_once("cine1", "the cinema is showing one film.", 4.5):
			g.say("it is everything you have seen, through your own eyes.", 6.0)
			g.say("you do not stay.", 4.0)
	# the department store
	var inside := region == "dept"
	if inside: g.say_once("dept1", "a department store. the shoppers never see you.", 5.0)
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
			g.voice("\u201cget out.\u201d" if U.has("outs") else "\u201cGET OUT.\u201d", 2.2)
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
		g.say_once("staff1", "a hallway that is not for you.", 4.0)
		if p.x < -9.0 and not U.has("voice"):
			U["voice"] = true
			g.audio.knock()
			g.voice("\u201cyou shouldn\u2019t be here.\u201d", 3.4)
			g.say("a voice, through the wall.", 4.0)
		if p.x < -21.0: g.say_once("staff2", "the hallway ends at a door.", 4.0)
		if doors.bath.want == 0.0 and dist(p.x, p.z, bd.p[0], bd.p[2]) < 1.9:
			want = "open the door"
			act = open_bath
	if swing_door(doors.bath, dt) < 0.75:
		g.dyn_colliders.append([bd.p[0] - 0.1, bd.p[2] - bd.w / 2.0, bd.p[0] + 0.1, bd.p[2] + bd.w / 2.0])
	g.prompt(want, act)
	# through it: the toilets. once you are in and not looking back, the door is not there any more
	if doors.bath.want > 0.0:
		layout_bath(false)
		if p.x < bd.p[0] - 0.4: g.say_once("bath1", "a bathroom.", 3.0)
		var back: float = (bd.p[0] - p.x) * -sin(p.yaw) + (bd.p[2] - p.z) * -cos(p.yaw)
		if p.x < bd.p[0] - 5.5 and back < 0.0:
			g.go_stage("bath", { "keep": true })


# ================================================================================ 5. the toilets
func b_x(ci: int) -> float:
	return bath.ax + bath.px * ci


func b_z(cj: int) -> float:
	return bath.az - bath.pz * cj


static func hash3(a: int, b: int, k: int) -> float:
	var h := (a * 374761393 + b * 668265263 + k * 2246822519) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	return float(h ^ (h >> 16)) / 4294967296.0


func init_bath() -> void:
	var b: Dictionary = data.get("bath", {})
	if b.has("period"):
		bath.px = b.period[0]
		bath.pz = b.period[1]
		bath.A = b.aisle
		bath.x0 = b.x0
		bath.w = b.w
		bath.n = int(b.n)
	var ni: int = bath.ni
	var nj: int = bath.nj
	bath_cells = w.make_cells("bath", (2 * ni + 1) * (2 * nj + 1), 9, Vector3(bath.px * 2 * ni, 0.0, bath.pz * 2 * nj))
	var grp := zone("bath").group
	var src: Node3D = w.extras.get("stall_door")
	if src != null: w.adopt(src, "bath")
	for k in 44:
		var s := Stall.new()
		s.node = Node3D.new()
		if src != null:
			s.node.add_child(src if k == 0 else src.duplicate())
		s.node.visible = false
		grp.add_child(s.node)
		stalls.append(s)
	# the doorway that should not be there
	portal = DreamView.new()
	portal.name = "PortalView"
	g.add_child(portal)
	portal.cam.cull_mask = World.SEEN
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 1.95)
	var pm := ShaderMaterial.new()
	pm.shader = load("res://native/shaders/portal.gdshader")
	pm.set_shader_parameter("view", portal.get_texture())
	q.material = pm
	portal_quad = MeshInstance3D.new()
	portal_quad.mesh = q
	portal_quad.layers = World.L_FX
	portal_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	portal_quad.visible = false
	grp.add_child(portal_quad)


func layout_bath(force: bool) -> void:
	var p = g.player
	var ci := roundi((p.x - bath.ax) / bath.px)
	var cj := roundi((bath.az - p.z) / bath.pz)
	if not force and ci == bath.ci and cj == bath.cj:
		return
	bath.ci = ci
	bath.cj = cj
	var ni: int = bath.ni
	var nj: int = bath.nj
	var half: bool = bath.half
	var spots := []
	spots.resize((2 * ni + 1) * (2 * nj + 1))
	for i in range(ci - ni, ci + ni + 1):
		for j in range(cj - nj, cj + nj + 1):
			if not (half and i > 0):
				spots[posmod(i, 2 * ni + 1) * (2 * nj + 1) + posmod(j, 2 * nj + 1)] = [b_x(i), b_z(j)]
	var near := []
	g.colliders.resize(bath.base)
	for i in range(ci - 1, ci + 2):
		for j in range(cj - 1, cj + 2):
			if not (half and i > 0):
				near.append([b_x(i), b_z(j)])
				g.add_colliders(zone("bath").def.colliders, b_x(i), b_z(j))
	w.place_cells(bath_cells, spots, near, Vector2(b_x(mini(ci, 0) if half else ci), b_z(cj)))
	# a few of the stalls have doors
	var n := 0
	stalls_live.clear()
	for i in range(ci - 3, ci + 4):
		for j in range(cj - 2, cj + 3):
			if half and i > 0:
				continue
			for k in int(bath.n):
				if hash3(i, j, k) > 0.12 or n >= stalls.size():
					continue
				var d := stalls[n]
				n += 1
				d.key = "%d,%d,%d" % [i, j, k]
				d.x = b_x(i) + bath.x0 + k * bath.w + 0.3
				d.z = b_z(j) - bath.A
				d.node.position = Vector3(d.x, 0.2, d.z)
				d.node.visible = true
				d.open = 1.0 if bath.exit == d.key else 0.0
				d.node.rotation.y = -1.45 * d.open
				stalls_live.append(d)
	while n < stalls.size():
		stalls[n].node.visible = false
		n += 1


func try_stall(d: Stall) -> void:
	tried[d.key] = true
	bath.tries += 1
	if bath.tries < 2:
		g.audio.knock()
		g.say("locked.", 2.5)
		return
	bath.exit = d.key
	g.audio.swing()
	# behind this one: the hospital corridor, seen by a second camera that stands as far into it as you stand from the door
	var h: Dictionary = data.hosp
	var px: float = d.x + 0.35
	portal_off = Vector3(px - h.entry[0], bath.y, d.z - h.entry[2])
	for n in ["hosp", "airport"]:
		zone(n).group.position = Vector3.ZERO
		show(n, true)
	doors.hosp.open = 1.0
	doors.hosp.want = 1.0
	swing_door(doors.hosp, 0.0)
	portal_quad.position = Vector3(px, 0.975, d.z)
	portal_quad.visible = true
	portal.on(true)
	B["portal"] = Vector2(px, d.z)
	g.say("this one opens. behind it is a hospital hallway.", 5.5)


func clear_portal() -> void:
	if portal != null:
		portal.on(false)
		portal_quad.visible = false


func bath_enter(o: Dictionary) -> void:
	var p = g.player
	p.y = bath.y
	if not o.get("keep", false):
		p.x = bath.ax - 1.0
		p.z = bath.az
		p.yaw = PI / 2.0
		p.pitch = 0.0
	zone("bath").group.position = Vector3(0.0, bath.y, 0.0)
	bath.half = false
	bath.base = 0
	bath.exit = ""
	bath.tries = 5 if o.has("exit") else 0
	tried.clear()
	B = { "t": 0.0, "turned": false, "yaw0": p.yaw, "walked": 0.0 }
	layout_bath(true)


func bath_update(dt: float, t: float, moved: float) -> void:
	var p = g.player
	B.t += dt
	B.walked += moved
	layout_bath(false)
	if not B.turned and absf(angle_difference(B.yaw0, p.yaw)) > 1.9:
		B.turned = true
		g.say("you turn around. the door you came in by is gone.", 5.5)
	if B.walked > 9.0: g.say_once("bath2", "stalls with no doors. hundreds of them. none of the toilets work.", 6.0)
	if B.walked > 34.0: g.say_once("bath3", "a few of the stalls do have doors.", 5.0)
	if B.walked > 90.0 and bath.exit == "": g.say_once("bath4", "one of them must open.", 4.0)
	var want := ""
	var act := Callable()
	for d in stalls_live:
		var is_exit: bool = bath.exit == d.key
		if is_exit:
			d.open = minf(1.0, d.open + dt * 1.4)
			d.node.rotation.y = -1.45 * d.open * d.open * (3.0 - 2.0 * d.open)
		if not is_exit or d.open < 0.6:
			if absf(d.x - p.x) < 6.0 and absf(d.z - p.z) < 6.0:
				g.dyn_colliders.append([d.x, d.z - 0.05, d.x + 0.7, d.z + 0.05])
		if bath.exit == "" and p.z > d.z and dist(p.x, p.z, d.x + 0.35, d.z + 0.5) < 1.1:
			want = "" if tried.has(d.key) else "try the door"
			act = try_stall.bind(d)
	g.prompt(want, act)
	if B.has("portal"):
		var at: Vector2 = B.portal
		portal.fit(g.get_viewport(), g.cam)
		portal.follow(w.env)
		var hg: Dictionary = defs.hosp.grade
		portal.env.fog_light_color = Color(hg.fog[0], hg.fog[1], hg.fog[2]).linear_to_srgb()
		portal.env.fog_depth_end = 2.1 / hg.density
		portal.cam.global_transform = Transform3D(g.cam.global_basis, g.cam.global_position - portal_off)
		if p.z < at.y + 0.09 and absf(p.x - at.x) < 0.4:
			clear_portal()
			p.x -= portal_off.x
			p.z -= portal_off.z
			g.go_stage("hosp", { "keep": true })
			return
	# the lights are not well
	var fl := 0.86 + 0.14 * sin(t * 50.0) * (1.0 if sin(t * 2.3) > 0.6 else 0.0)
	gain("light_dim", fl * (0.3 if sin(t * 0.9) > 0.92 else 1.0))
	g.audio.mix({ "indoor": 0.3, "muzak": 0.0, "ocean": 0.0, "tones": 0.55, "hum": 0.75, "air": 0.2, "radio": 0.0, "clock": 0.0 })


func bath_exit() -> void:
	clear_portal()
	gain("light_dim", 1.0)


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
	HP = { "t": 0.0, "shut": false, "opening": 0.0, "flap": 0.0, "pa": 14.0, "pas": false, "out": false }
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
	if ly > 2.2: g.say_once("hosp1", "a hospital hallway. the door shuts behind you.", 5.0)
	var f0: float = h.entry[2] - h.flare[0]
	var f1: float = h.entry[2] - h.flare[1]
	var k := smooth(f0, f1, ly)
	if ly > f0 + 4.0: g.say_once("hosp2", "the hallway is getting wider.", 4.0)
	var in_air: bool = g.in_rect(h.airport, p.x, p.z)
	if in_air:
		if g.say_once("air1", "it is an airport.", 3.5):
			g.say("you have a flight to catch.", 4.0)
			g.say("you cannot find your gate.", 4.5)
	g.set_grade({ "density": 0.014 - 0.009 * k, "exposure": 1.0 + 0.08 * k, "sat": 0.8 + 0.08 * k })
	if in_air:
		HP.flap -= dt
		HP.pa -= dt
		if HP.flap < 0.0:
			HP.flap = 5.0 + randf() * 6.0
			g.audio.flap(5 + randi() % 6)
		if HP.pa < 0.0 and HP.opening == 0.0:
			HP.pa = 24.0
			g.audio.bell()
			g.voice("\u201cthis is the last call for your flight.\u201d" if HP.pas else "\u201cyour flight is boarding. the gate has changed.\u201d", 4.0)
			HP.pas = true
	# the door at the far end
	var dd: Dictionary = h.day_door
	var far := dist(p.x, p.z, dd.p[0], dd.p[2])
	var want := ""
	var act := Callable()
	if in_air and far < 16.0: g.say_once("day1", "a door. there is daylight all around its edges.", 5.0)
	if HP.opening == 0.0 and far < 2.0:
		want = "open the door"
		act = func() -> void:
			HP.opening = 0.001
			doors.day.want = 1.0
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
			var seen := (1 if BE.has("park") else 0) + (1 if BE.has("hotel") else 0) + (1 if BE.has("water") else 0)
			if (seen >= 2 and BE.has("water") and BE.t > 40.0) or BE.t > 150.0 or BE.get("now", false):
				var sx := clampf(p.x, route[2][0], route[4][0] - 8.0)
				tro.path = polyline([route[0], [sx, route[0][1]]])
				tro.s = 0.0
				tro.v = 9.0
				tro.yaw = 0.0
				tro.state = "arriving"
				show("trolley", true)
				for q in riders: g.folk.play(q, "sit", 0.0)
				g.audio.tram()
				g.say("a bell. a trolley is coming down the beach.", 5.0)
		"arriving":
			if tro_run(dt, 9.0)[0]:
				tro.state = "stopped"
				tro.v = 0.0
				BE["stop_t"] = t
				for q in riders:
					g.folk.play(q, "applaud", 0.3)
					q.look = 1
				g.audio.applause(1.0)
				g.say("it pulls up. everyone on board is applauding you.", 5.5)
		"stopped":
			if t > BE.get("clap", 0.0):
				BE["clap"] = t + 3.4
				g.audio.applause(0.6)
			if t > BE.stop_t + 3.0 and not BE.has("offer"):
				BE["offer"] = true
				g.voice("\u201ci can take you anywhere you want to go.\u201d", 4.5)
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
			if BE.ride_t > 2.5: g.say_once("ride1", "it drives down the beach, and around the building.", 5.5)
			if f > 0.35 and not BE.has("fine1"):
				BE["fine1"] = true
				g.voice("\u201cyou\u2019re fine.\u201d", 3.2)
			if f > 0.7 and not BE.has("fine2"):
				BE["fine2"] = true
				g.voice("\u201cyou\u2019re going to be fine.\u201d", 3.6)
			if res[0]:
				tro.state = "school"
				BE["school_t"] = t
				g.fx.shake = 0.0
				g.voice("\u201cthis is your stop.\u201d", 3.5)
				g.say("it stops at a door you have not tried.", 5.0)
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
					g.say("a school. the doors are open.", 5.0)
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
	BE = { "t": 0.0, "now": o.has("trolley") }
	tro.state = "away"
	show("trolley", false)
	g.fade(1.0, Color.WHITE, 0)
	g.fade(0.0, Color.WHITE, 3000)
	g.say("the beach.", 3.5)


func beach_update(dt: float, t: float, _moved: float) -> void:
	var sh: Dictionary = data.shore
	var p = g.player
	BE.t += dt
	var d_park: float = maxf(0.0, sh.park[0] - 50.0 - p.x)
	var d_hotel: float = maxf(0.0, p.x - (sh.hotel[0] + 12.0))
	if d_park < 22.0 and not BE.has("park"):
		BE["park"] = true
		g.say("an amusement park, past the beach. the rides are running.", 5.5)
		g.say("nobody is at the controls. pieces of the track are missing.", 6.0)
	if d_hotel < 22.0 and not BE.has("hotel"):
		BE["hotel"] = true
		g.say("a hotel on the shore. there is a party on the top floor.", 5.5)
		g.say("you can hear it. you cannot see anyone.", 5.0)
	if p.z > sh.water - 6.0 and not BE.has("water"):
		BE["water"] = true
		g.say("there is nowhere left to go but the water.", 5.5)
	if BE.t > 9.0: g.say_once("beach2", "the door you came out of has no handle on this side.", 5.0)
	# the sand goes on down under the water, and so do you, as far as you can
	if not (tro.state in ["riding", "school", "boarding"]):
		var sea: Dictionary = sh.sea
		var s: float = maxf(0.0, p.z - sea.z0)
		p.y = -(sea.a * s + sea.b * s * s)
		p.speed_k = 0.55 if s > 2.0 else 1.0
	var res := trolley_tick(dt, t)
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
	SC = { "t": 0.0 }
	g.say("inside, it is your elementary school.", 5.5)
	if o.has("test"):
		g.after(0.05, func(): g.go_stage("office", o))


func school_update(dt: float, t: float, _moved: float) -> void:
	var s: Dictionary = data.school
	var p = g.player
	SC.t += dt
	if tro.state == "school": trolley_tick(dt, t)
	shore_ambient(dt, t)
	if SC.t > 7.0: g.say_once("sch2", "you know which coat hook was yours.", 5.0)
	var in_class: bool = g.in_rect(s["class"], p.x, p.z)
	if in_class: g.say_once("sch3", "your classroom. your desk is where you left it.", 5.5)
	# the loudspeaker, and the door between the lockers that was never there
	if SC.t > 11.0 and g.say_once("sch_pa", "the loudspeaker in the ceiling clicks on.", 3.5):
		if not g.audio.play("sfx_pa_click", 1.0): g.audio.play("synth_ding", 0.3, 0.6)
		g.after(1.6, func(): g.voice("\u201c\u2026to the office, please.\u201d", 4.0, "voice_office", 1.0))
		g.after(5.5, func(): g.say("it said your name first. you did not hear it, but it was yours.", 5.5))
	var od: Array = s.office_door
	var near_door: bool = dist(p.x, p.z, od[0], od[2]) < 1.5
	if near_door and not SC.has("going"):
		g.say_once("sch_door", "a door between the lockers. you do not remember a door here.", 5.0)
		g.prompt("go in", to_office)
	elif not SC.has("going"):
		g.prompt("")
	g.audio.mix({ "indoor": 0.15, "muzak": 0.0, "ocean": 0.08 if in_class else 0.2, "tones": 0.2, "hum": 0.3, "air": 0.0, "radio": 0.0, "clock": 0.7, "arcade": 0.0, "party": 0.0 })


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
	g.say("the door shuts behind you. the school cannot be heard from in here.", 5.5)
	g.say("the door handle is level with your eyes. you are eight.", 5.5)
	tests.enter(o)


func office_update(dt: float, _t: float, _moved: float) -> void:
	var m := { "indoor": 0.0, "muzak": 0.0, "ocean": 0.0, "tones": 0.0, "hum": 0.55, "air": 0.12, "radio": 0.0, "clock": 0.85, "arcade": 0.0, "party": 0.0 }
	m.merge(tests.update(dt), true)
	g.audio.mix(m)


# ------------------------------------------------------------------------------------------- set-up
func init() -> void:
	defs = {
		"mall": {
			"zones": MALL + ["lift"], "sky": true,
			"grade": { "exposure": 1.0, "fog": [0.42, 0.42, 0.38], "density": 0.006, "tint": [1.0, 0.99, 0.95], "bloom": 0.55, "grain": 0.055, "sat": 0.9, "warp": 0.0 },
			"enter": mall_enter, "update": mall_update,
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
			"enter": bath_enter, "update": bath_update, "exit": bath_exit,
		},
		"hosp": {
			"zones": ["hosp", "airport"],
			"grade": { "exposure": 1.0, "fog": [0.55, 0.60, 0.57], "density": 0.014, "tint": [0.95, 1.0, 0.98], "bloom": 0.6, "grain": 0.06, "sat": 0.8, "warp": 0.0 },
			"enter": hosp_enter, "update": hosp_update,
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
	}
	init_lift()
	init_hall()
	init_upper()
	init_bath()
	init_hosp()
	init_shore()
	tests = Tests.new(g, self)


func always(_dt: float, _t: float) -> void:
	pass


## Start the dream again from the first place.
func reset() -> void:
	g.folk.reset_crowd()
	M = {}
	R = {}
	H = {}
	U = {}
	B = {}
	HP = {}
	BE = {}
	SC = {}
	for q in folk("food"):
		q.frozen = false
		q.crawl = 0.0
	tro.state = "away"
	tried.clear()
	bath.tries = 0
	bath.exit = ""
	clear_portal()
	for n in ["hosp", "airport"]:
		zone(n).group.position = Vector3.ZERO
	for k in doors:
		doors[k].open = 0.0
		doors[k].want = 0.0
		swing_door(doors[k], 0.0)
	for m in movie:
		m.set_shader_parameter("use_tex", false)
	mem_next = 0
	tests.reset()


## Keep what you are looking at now: the cinema shows these back to you.
func remember() -> void:
	if World.lite.has("nomem"):
		return
	var vp: SubViewport
	if memories.size() < 14:
		vp = SubViewport.new()
		vp.size = Vector2i(256, 144)
		vp.positional_shadow_atlas_size = 0
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var c := Camera3D.new()
		c.cull_mask = World.SEEN
		vp.add_child(c)
		g.add_child(vp)
		memories.append(vp)
	else:
		vp = memories[mem_next % memories.size()]
	mem_next += 1
	var cam := vp.get_child(0) as Camera3D
	cam.fov = g.cam.fov
	cam.near = g.cam.near
	cam.far = g.cam.far
	cam.global_transform = g.cam.global_transform
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Hooks for test screenshots (--steps files): jump the dream forward.
func debug(what: String) -> void:
	match what:
		"family": g.seen["family"] = true
		"open_bath": open_bath()
		"block": U["block"] = true
		"remember": remember()
		"trolley": BE["now"] = true
		"sit": tests.sit()
		"office": to_office()
		"t_drink", "t_tones", "t_cards", "t_lights", "t_done", "t_loop", "t_auto": tests.jump(what.substr(2))
		"stall":
			# open the nearest stall door that has one, and stand in front of it
			if not stalls_live.is_empty():
				var best: Stall = stalls_live[0]
				for d in stalls_live:
					if dist(g.player.x, g.player.z, d.x, d.z) < dist(g.player.x, g.player.z, best.x, best.z):
						best = d
				bath.tries = 5
				try_stall(best)
				g.player.x = best.x + 0.35
				g.player.z = best.z + 1.7
				g.player.yaw = 0.0
				g.player.pitch = 0.0
