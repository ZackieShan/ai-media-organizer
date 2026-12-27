class_name Clues
extends RefCounted
## What the tests at the end will ask about, hidden in the dream on the way there.
##
##   the cards    seven symbols, one in each place you go through (the deck): on the family's table, in the lift, over the
##                crowd in the concourse, on the door out of the department store, on the right stall in the toilets, on your
##                boarding pass, on the door in the school. The cards at the end are these, in the order you met them.
##   the lights   a machine in the mall's arcade plays a pattern of lights to itself. It is the pattern on the board.
##   the tones    where there is a way to go, a tone comes from it: the beeps of the hearing test.
##
## Each time you notice one, somewhere a pencil writes something down.

const Tests := preload("res://native/tests.gd")
const TABLE := 0
const LIFT := 1
const HALL := 2
const DEPT := 3
const BATH := 4
const TICKET := 5
const SCHOOL := 6
const SLOTS := 7
const AMBER := Color(1.0, 0.72, 0.25)
const PINK := Color(1.0, 0.42, 0.72)

class Plate:
	var slot := -1
	var node: Node3D
	var ink: StandardMaterial3D
	var near := 3.5
	var hold := 0.0

var g                                          # the game (main.gd)
var st                                         # the stages
var deck: Array = []                           # seven symbols, 0 to 4
var pattern: Array = []                        # seven lamps, 0 to 8
var found := {}                                # what has been noticed: slot number, or "lights"
var tex: Array[Texture2D] = []                 # the symbols, white, to be tinted
var plates: Array[Plate] = []
var ticket: Node3D                             # the boarding pass, held in front of you
var ticket_k := 0.0
var ticket_on := false
# the machine in the arcade
var board: Array[StandardMaterial3D] = []
var board_at := Vector3.ZERO
var board_t := 0.0
var board_lit := -1
var board_seen := 0.0


func _init(game, stages) -> void:
	g = game
	st = stages
	for i in 5:
		var im: Image = Tests.symbol(i, 112)
		for y in im.get_height():
			for x in im.get_width():
				im.set_pixel(x, y, Color(1, 1, 1, im.get_pixel(x, y).a))
		im.generate_mipmaps()
		tex.append(ImageTexture.create_from_image(im))
	deal()


## A new dream, new cards.
func deal() -> void:
	found.clear()
	deck = []
	while deck.size() < SLOTS:
		var n := randi() % 5
		if deck.count(n) < 2 and (deck.is_empty() or deck[-1] != n):
			deck.append(n)
	pattern = []
	while pattern.size() < 7:
		var n := randi() % 9
		if pattern.is_empty() or pattern[-1] != n:
			pattern.append(n)
	redraw()


func redraw() -> void:
	for p in plates:
		if p.slot >= 0:
			p.ink.albedo_texture = tex[deck[p.slot]]
			if p.ink.emission_enabled: p.ink.emission_texture = tex[deck[p.slot]]


# ------------------------------------------------------------------------------------------ making them
static func quad(w: float, h: float, m: Material, layers := World.L_FX) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.layers = layers
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mi


static func flat(c: Color, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


## A symbol drawn in something: `glow` 0 is ink on whatever is behind it, more is a sign lit from inside.
func ink(symbol: int, c: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex[symbol]
	m.albedo_color = c * maxf(glow, 1.0)
	m.albedo_color.a = 1.0
	m.roughness = 0.8
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.render_priority = 2
	if glow > 0.0:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.disable_fog = true                         # it carries through the dark
	return m


## A square with a symbol on it. slot >= 0: one of the seven, and it follows the deck. Faces +z.
func plate(parent: Node3D, at: Vector3, yaw: float, size: float, slot: int, back: Color, c: Color, glow := 0.0, near := 3.5, symbol := 0) -> Plate:
	var p := Plate.new()
	p.slot = slot
	p.near = near
	p.node = Node3D.new()
	p.node.position = at
	p.node.rotation.y = yaw
	parent.add_child(p.node)
	if back.a > 0.0:
		p.node.add_child(quad(size, size, flat(back, 0.6), World.L_DYN))
	p.ink = ink(deck[slot] if slot >= 0 else symbol, c, glow)
	var q := quad(size * 0.8, size * 0.8, p.ink)
	q.position.z = 0.004
	p.node.add_child(q)
	plates.append(p)
	return p


func build() -> void:
	var w: World = g.world
	# 1. a number stand on the family's table, as food courts have. it is not a number
	var food: World.Zone = st.zone("food")
	if food.def.has("familyTable"):
		var ft: Array = food.def.familyTable
		for s in [1.0, -1.0]:
			var p := plate(food.group, Vector3(ft[0] + 0.05, 0.855, ft[2] + 0.02 + s * 0.028), 0.0 if s > 0.0 else PI, 0.2, TABLE, Color(0.86, 0.85, 0.80), Color(0.03, 0.03, 0.04), 0.0, 5.0)
			p.node.rotation.x = -0.26
	# 2. the lift: the button you press, and what is lit over the doors all the way down
	var lift: World.Zone = st.zone("lift")
	Tests._part(lift.group, Tests._box(0.31, 0.22, 0.012), Vector3(0.85, 1.62, -1.375), flat(Color(0.05, 0.05, 0.055), 0.4))
	plate(lift.group, Vector3(0.85, 1.62, -1.366), 0.0, 0.17, LIFT, Color(0, 0, 0, 0), AMBER, 1.3, 1.6)
	Tests._part(lift.group, Tests._box(0.42, 0.40, 0.012), Vector3(0.0, 2.36, -1.385), flat(Color(0.03, 0.03, 0.035), 0.3))
	plate(lift.group, Vector3(0.0, 2.36, -1.376), 0.0, 0.36, LIFT, Color(0, 0, 0, 0), AMBER, 1.3, 2.6)
	# 4. the door at the back of the department store
	if st.doors.has("back"):
		var p := plate(st.doors.back.node, Vector3(0.55, 1.56, 0.034), 0.0, 0.34, DEPT, Color(0.80, 0.79, 0.74), Color(0.04, 0.04, 0.05), 0.0, 4.5)
		p.node.name = "back_card"
	# 7. a card taped to the door between the lockers; the same over your coat hook in the classroom
	plate(st.zone("school").group, Vector3(31.075, 0.12 + 1.30, 553.757), 0.0, 0.21, SCHOOL, Color(0.85, 0.83, 0.76), Color(0.05, 0.05, 0.07), 0.0, 5.0)
	plate(st.zone("classroom").group, Vector3(38.3, 0.12 + 1.52, 556.672), 0.0, 0.13, SCHOOL, Color(0.9, 0.85, 0.5), Color(0.1, 0.1, 0.3), 0.0, 3.0)
	_build_arcade(w)
	_build_ticket()


## The machine that plays to itself: nine lamps on the arcade's back wall, over the cabinets, in line with the door.
func _build_arcade(w: World) -> void:
	if not w.zones.has("arcade"):
		return
	var holder := Node3D.new()
	board_at = Vector3(41.80, 2.62, 0.0)
	holder.position = board_at
	holder.rotation.y = -PI / 2.0
	st.zone("arcade").group.add_child(holder)
	Tests._part(holder, Tests._box(1.30, 1.30, 0.08), Vector3(0, 0, -0.02), flat(Color(0.04, 0.035, 0.05), 0.35))
	Tests._part(holder, Tests._box(1.38, 1.38, 0.05), Vector3(0, 0, -0.03), flat(Color(0.55, 0.5, 0.45), 0.3))
	for i in 9:
		var m := flat(Color(0.30, 0.20, 0.07), 0.35)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.62, 0.12)
		m.emission_energy_multiplier = 0.06
		board.append(m)
		var lamp := Tests._part(holder, Tests._cyl(0.15, 0.16, 0.05), Vector3((i % 3 - 1) * 0.40, (1 - i / 3) * 0.40, 0.03), m)
		lamp.rotation.x = PI / 2.0


func _build_ticket() -> void:
	ticket = Node3D.new()
	ticket.name = "ticket"
	ticket.visible = false
	g.cam.add_child(ticket)
	ticket.position = Vector3(0.17, -0.20, -0.42)
	ticket.rotation = Vector3(-0.35, -0.22, 0.10)
	var paper := flat(Color(0.86, 0.85, 0.80), 0.8)
	paper.emission_enabled = true
	paper.emission = Color(0.86, 0.85, 0.80)
	paper.emission_energy_multiplier = 0.12
	ticket.add_child(quad(0.20, 0.085, paper, World.L_DYN))
	var band := quad(0.20, 0.014, flat(Color(0.12, 0.2, 0.5)), World.L_DYN)
	band.position = Vector3(0, 0.0355, 0.0006)
	ticket.add_child(band)
	for r in [[-0.055, 0.014, 0.07, 0.006], [-0.045, 0.0, 0.09, 0.006], [-0.065, -0.014, 0.05, 0.006], [-0.06, -0.028, 0.06, 0.004]]:       # printed lines you cannot read
		var ln := quad(r[2], r[3], flat(Color(0.25, 0.25, 0.27)), World.L_DYN)
		ln.position = Vector3(r[0], r[1], 0.0007)
		ticket.add_child(ln)
	var p := plate(ticket, Vector3(0.058, -0.006, 0.0008), 0.0, 0.066, TICKET, Color(0, 0, 0, 0), Color(0.03, 0.03, 0.04), 0.0, -1.0)
	(p.node.get_child(0) as MeshInstance3D).position.z = 0.0006


# --------------------------------------------------------------------------------------------- noticing
func notice(what) -> void:
	if found.has(what):
		return
	found[what] = true
	g.audio.play("sfx_pencil", 1.3, 1.0, 0.15)
	g.say_once("pencil", "somewhere, a pencil writes something down.", 4.0)


func update(dt: float) -> void:
	var cp: Vector3 = g.cam.global_position
	var fwd: Vector3 = -g.cam.global_basis.z
	for p in plates:
		if p.slot < 0 or p.near < 0.0 or found.has(p.slot) or not p.node.is_visible_in_tree():
			continue
		var v: Vector3 = p.node.global_position - cp
		var d := v.length()
		if d < p.near and (v / maxf(d, 0.01)).dot(fwd) > 0.90 and p.node.global_basis.z.dot(v) < 0.0:
			p.hold += dt
			if p.hold > 0.45: notice(p.slot)
	if st.zone("arcade").group.visible and not board.is_empty():
		_arcade(dt, cp, fwd)
	# the boarding pass comes up into view, and goes away again
	ticket_k = move_toward(ticket_k, 1.0 if ticket_on else 0.0, dt * 2.2)
	ticket.visible = ticket_k > 0.01
	ticket.position.y = -0.36 + 0.17 * st.smooth(0.0, 1.0, ticket_k) + sin(g.player.bob * 2.0) * 0.002


func _arcade(dt: float, cp: Vector3, fwd: Vector3) -> void:
	var d := cp.distance_to(board_at)
	board_t += dt
	var span := 0.65 * pattern.size() + 2.4
	if board_t > span: board_t -= span
	var i := int(board_t / 0.65)
	var want: int = pattern[i] if i < pattern.size() and fmod(board_t, 0.65) < 0.45 else -1
	if want != board_lit:
		board_lit = want
		for k in 9:
			board[k].emission_energy_multiplier = 7.0 if k == want else 0.06
		if want >= 0 and d < 26.0:
			g.audio.play("synth_ding", 0.30 * clampf(1.2 - d / 24.0, 0.0, 1.0), 0.7 + 0.07 * want)
	if d < 14.0 and (board_at - cp).normalized().dot(fwd) > 0.8:
		board_seen += dt
		if board_seen > 5.0: notice("lights")


## A tone from somewhere in particular: louder as you near it, in the ear that is nearer to it.
func ping(at: Vector3, hz: float, vol: float, reach := 40.0) -> void:
	var p = g.player
	var dx: float = at.x - p.x
	var dz: float = at.z - p.z
	var d := maxf(0.01, sqrt(dx * dx + dz * dz))
	var fx := -sin(p.yaw)
	var fz := -cos(p.yaw)
	var ahead := (dx * fx + dz * fz) / d
	var right := (dx * -fz + dz * fx) / d
	var pan := clampf(right * 1.15, -1.0, 1.0)
	g.audio.ping(hz, pan if d > 1.5 else pan * 0.5, vol * clampf(1.0 - d / reach, 0.12, 1.0) * (1.0 if ahead > -0.2 else 0.72))
	var where := "ahead" if ahead > 0.75 else ("behind you" if ahead < -0.75 else ("right" if right > 0.0 else "left"))
	g.cue("tone: %s" % where)
