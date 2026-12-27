extends RefCounted
## The toilets. Stalls with no doors, for ever, all the same: a grid, repeated round you (blender/zones_c.py, build_bath).
##
## Something behind one of the few stalls that do have doors is beeping. Follow it: it is louder as you near it, it comes from
## the side it is on, and there is pink light under the door. Behind the first two there is a toilet, and nothing to do but
## flush it, which makes everything worse. The third is the way out.
## The other doors are other people's, or are holding something back.

const CARD := 4                                  # its place in the deck (clues.gd)
const TONES := [1000.0, 500.0, 2000.0]           # the pitches of the hearing test
const PINK := Color(1.0, 0.42, 0.72)
const DRIPS := 0
const MOULD := 1
const SPLAT := 2
const RING := 3
const HANDS := 4
const SCRATCH := 5
const HAIR := 6
const SMEAR := 7

class Stall:
	var node: Node3D
	var ink: MeshInstance3D
	var shoes: Node3D
	var key := ""
	var i := 0
	var j := 0
	var k := 0
	var x := 0.0
	var z := 0.0
	var open := 0.0

var g                                            # the game
var st                                           # the stages
var w: World
var cells: World.Cells
# where the grid is and how it repeats
var ax := -34.6
var az := 0.0
var y := 14.0
var ci := 1 << 30
var cj := 1 << 30
var half := false                                # seen through the staff hallway's door: only what is west of it
var base := 0
var ni := 4
var nj := 3
var px := 9.0
var pz := 5.6
var A := 1.1
var x0 := -3.3
var sw := 1.3
var n := 6
var H := 2.7

var stalls: Array[Stall] = []
var live: Array[Stall] = []
var tried := {}                                  # doors tried: key -> what was behind it
var seed_n := 0
var target := ""                                 # the right door
var target_at := Vector3.ZERO
var target_ijk := [0, 0, 0]
var right := 0                                   # how many right doors so far
var level := 0.0                                 # how bad it is, as shown (0 to 2)
var level_to := 0.0
var wrong := 0
var opened := ""                                 # the right door, standing open
var ping_t := 0.0
var glow_k := 0.0
var dark := 0.0                                  # the lights are out for this much longer
var t := 0.0
var walked := 0.0
var lost := 0.0

var grime: ShaderMaterial
var sludge: ShaderMaterial
var pool: MeshInstance3D
var murk: StandardMaterial3D
var shell: MeshInstance3D
var sets: Array = []                             # three kinds of cell: { grime, piles, growth, floats: MultiMesh, counts }
var decks: Array = []                            # for each cell copy: [the nodes that carry them]
var tints: Array = []                            # [material, its clean colour, its filthy one]
var glow: Node3D
var glow_mats: Array[StandardMaterial3D] = []
var glow_lamp: OmniLight3D
var cups: Node3D                                 # behind the first right door
var telly: Node3D                                # behind the second
var telly_mat: ShaderMaterial
var burst: Node3D
var flies: MultiMesh
var fly_at: Array[Vector3] = []
var drips: MultiMesh
var toilet: ArrayMesh
var folk: Array = []                             # the ones who are using it
var portal: DreamView
var portal_quad: MeshInstance3D
var portal_off := Vector3.ZERO
var portal_at = null


func _init(game, stages) -> void:
	g = game
	st = stages
	w = game.world
	y = w.data.upper.floor
	az = st.uz(47.5)
	var b: Dictionary = w.data.get("bath", {})
	if b.has("period"):
		px = b.period[0]
		pz = b.period[1]
		A = b.aisle
		x0 = b.x0
		sw = b.w
		n = int(b.n)
	cells = w.make_cells("bath", (2 * ni + 1) * (2 * nj + 1), 9, Vector3(px * 2 * ni, 0.0, pz * 2 * nj))
	_build()


func grp() -> Node3D:
	return st.zone("bath").group


func b_x(i: int) -> float:
	return ax + px * i


func b_z(j: int) -> float:
	return az - pz * j


static func hash3(a: int, b: int, k: int) -> float:
	var h := (a * 374761393 + b * 668265263 + k * 2246822519) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	return float(h ^ (h >> 16)) / 4294967296.0


# ------------------------------------------------------------------------------------------ building it
func _build() -> void:
	var src: Node3D = w.extras.get("stall_door")
	if src != null: w.adopt(src, "bath")
	var scratch := StandardMaterial3D.new()
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.03, 0.025, 0.02)
	leather.roughness = 0.35
	for k in 44:
		var s := Stall.new()
		s.node = Node3D.new()
		if src != null:
			s.node.add_child(src if k == 0 else src.duplicate())
		# something scratched into the paint
		s.ink = Clues.quad(0.30, 0.30, scratch)
		s.ink.position = Vector3(0.35, 1.22, 0.021)
		s.node.add_child(s.ink)
		# and, under some of them, a pair of shoes
		s.shoes = Node3D.new()
		for sx in [0.24, 0.45]:
			var b := BoxMesh.new()
			b.size = Vector3(0.10, 0.075, 0.27)
			var mi := MeshInstance3D.new()
			mi.mesh = b
			mi.material_override = leather
			mi.position = Vector3(sx, -0.155, -0.42)
			mi.rotation.y = 0.12 if sx < 0.3 else -0.12
			mi.layers = World.L_DYN
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			s.shoes.add_child(mi)
		s.node.add_child(s.shoes)
		s.node.visible = false
		grp().add_child(s.node)
		stalls.append(s)
	_build_portal()
	for h in cells.holders:                             # the clean puddles that were here: it is not water any more
		for mi in h.get_children():
			if mi is MeshInstance3D and not (mi as MeshInstance3D).mesh is QuadMesh and (mi as MeshInstance3D).mesh.get_aabb().size.y < 0.01: mi.visible = false
	# what gets dirty
	var seen := {}
	var from: Array = cells.holders[0].find_children("*", "MeshInstance3D", true, false)
	if src != null: from.append_array(src.find_children("*", "MeshInstance3D", true, false))
	for mi in from:
		for i in (mi as MeshInstance3D).mesh.get_surface_count():
			var m := (mi as MeshInstance3D).get_surface_override_material(i) as ShaderMaterial
			if m == null or seen.has(m):
				continue
			seen[m] = true
			var to = { "bath_wall": Color(0.62, 0.50, 0.30), "bath_floor": Color(0.50, 0.38, 0.22), "partition": Color(0.62, 0.52, 0.36), "ceiling_plain": Color(0.55, 0.47, 0.32),
				"porcelain": Color(0.80, 0.68, 0.45), "porcelain_stain": Color(0.62, 0.46, 0.26), "white": Color(0.7, 0.6, 0.4), "metal": Color(0.55, 0.42, 0.28), "door_stall": Color(0.62, 0.52, 0.34) }.get(m.resource_name)
			if to != null:
				var c: Color = m.get_shader_parameter("albedo")
				tints.append([m, c, Color(c.r * to.r, c.g * to.g, c.b * to.b)])
	_build_filth()
	_soil_doors()
	_build_glow()
	_build_behind()
	flies = _swarm(64, _tiny(Vector3(0.007, 0.005, 0.010)), Color(0.01, 0.01, 0.012))
	drips = _swarm(26, _tiny(Vector3(0.004, 0.11, 0.004)), Color(0.10, 0.07, 0.03))


static func _tiny(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _swarm(count: int, mesh: Mesh, c: Color) -> MultiMesh:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	for i in count: mm.set_instance_transform(i, gone)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.layers = World.L_FX
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.custom_aabb = AABB(Vector3(-4000, -60, -4000), Vector3(8000, 120, 8000))
	grp().add_child(mi)
	return mm


## A turned shape: [[radius, height], ...], squashed to an oval. The profile runs so that its outside is on the way out and down.
static func _lathe(sf: SurfaceTool, prof: Array, segs: int, sx: float, sz: float, at := Vector3.ZERO) -> void:
	for i in prof.size() - 1:
		for k in segs:
			var q := []
			for c in [[i, k], [i, k + 1], [i + 1, k + 1], [i + 1, k]]:
				var a: float = TAU * c[1] / segs
				q.append(at + Vector3(cos(a) * prof[c[0]][0] * sx, prof[c[0]][1], sin(a) * prof[c[0]][0] * sz))
			for v in [0, 2, 1, 0, 3, 2]:
				sf.add_vertex(q[v])


## One toilet: bowl, seat, lid up, cistern. Surface 0 is china, 1 is what is in it.
static func _toilet(cistern := true) -> ArrayMesh:
	var out := ArrayMesh.new()
	var sf := SurfaceTool.new()
	sf.begin(Mesh.PRIMITIVE_TRIANGLES)
	sf.set_smooth_group(0)
	_lathe(sf, [[0.12, 0.31], [0.15, 0.385], [0.192, 0.405], [0.20, 0.395], [0.185, 0.34], [0.135, 0.26], [0.10, 0.17], [0.105, 0.09], [0.128, 0.03], [0.125, 0.0]], 18, 0.90, 1.20)
	sf.set_smooth_group(1)
	_lathe(sf, [[0.140, 0.408], [0.146, 0.428], [0.178, 0.434], [0.207, 0.428], [0.212, 0.408]], 18, 0.90, 1.20)          # the seat
	sf.index()                                         # (append_from brings its own indices: without this the bowl would have none)
	sf.set_smooth_group(-1)
	var lid := CylinderMesh.new()
	lid.top_radius = 0.205
	lid.bottom_radius = 0.205
	lid.height = 0.018
	lid.radial_segments = 20
	lid.rings = 1
	sf.append_from(lid, 0, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5 - 0.16) * Basis.from_scale(Vector3(0.90, 1.0, 1.16)), Vector3(0, 0.66, -0.27)))
	if cistern:
		var b := BoxMesh.new()
		b.size = Vector3(0.37, 0.30, 0.15)
		sf.append_from(b, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.56, -0.385)))
		b.size = Vector3(0.40, 0.03, 0.18)
		sf.append_from(b, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.725, -0.385)))
	sf.generate_normals()
	sf.commit(out)
	sf = SurfaceTool.new()
	sf.begin(Mesh.PRIMITIVE_TRIANGLES)
	sf.set_smooth_group(0)
	_lathe(sf, [[0.001, 0.368], [0.06, 0.362], [0.142, 0.345]], 14, 0.90, 1.20)
	sf.generate_normals()
	sf.commit(out)
	return out


func _china(m: ArrayMesh) -> void:
	m.surface_set_material(0, w.live_material("grown_porcelain", Color(0.60, 0.55, 0.42), 0.0, 0.2, { "detail": Vector4(0.25, 0.15, 0.0006, 7) }))
	m.surface_set_material(1, w.live_material("bowl_filth", Color(0.13, 0.08, 0.03), 0.0, 0.15, { "detail": Vector4(0.4, 0.2, 0.002, 12) }))


func _multi(mesh: Mesh, list: Array, customs := false) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = customs
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i][0])
		if customs: mm.set_instance_custom_data(i, list[i][1])
	return mm


## Three different cells' worth of filth; each copy of the cell wears one of them.
func _build_filth() -> void:
	grime = ShaderMaterial.new()
	grime.shader = load("res://native/shaders/grime.gdshader")
	grime.set_shader_parameter("sheet", load("res://assets/art/grime.png"))
	toilet = _toilet()
	var grown := _toilet(false)
	for m in [toilet, grown]: _china(m)
	var pile := SphereMesh.new()
	pile.radius = 1.0
	pile.height = 2.0
	pile.radial_segments = 20
	pile.rings = 10
	pile.material = w.live_material("pile", Color(0.115, 0.066, 0.024), 0.0, 0.24, { "detail": Vector4(0.5, 0.25, 0.010, 16) })
	var cup := CylinderMesh.new()
	cup.top_radius = 0.036
	cup.bottom_radius = 0.027
	cup.height = 0.085
	cup.radial_segments = 12
	cup.rings = 1
	cup.material = w.live_material("wet_cup", Color(0.72, 0.62, 0.55), 0.0, 0.6)
	var sq := QuadMesh.new()
	sq.material = grime
	var bz := A + 1.5                                    # the stalls' back walls
	for v in 3:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1990 + v
		var G := []
		# n: the way it faces; a stain `ww` across and `hh` tall, turned by `roll`; which; how bad it must be; how strong
		var put := func(at: Vector3, nn: Vector3, ww: float, hh: float, which: int, bad: float, k: float, roll: float) -> void:
			var up := Vector3.UP if absf(nn.y) < 0.9 else Vector3.BACK
			var xx := up.cross(nn).normalized()
			var yy := nn.cross(xx)
			var b := Basis(xx, yy, nn) * Basis(Vector3.BACK, roll)
			G.append([Transform3D(b * Basis.from_scale(Vector3(ww, hh, 1.0)), at + nn * rng.randf_range(0.003, 0.006)), Color(which, bad, k, 0)])
		for s in [1, -1]:
			var wall: float = -s * bz                      # (game z runs the other way from the plan's y)
			var face := Vector3(0, 0, s)
			for i in n:
				var xc := x0 + (i + 0.5) * sw
				# round every toilet: rings on the floor, runs down the wall behind, something at the splash line
				put.call(Vector3(xc + rng.randf_range(-0.15, 0.15), 0.0, wall + s * rng.randf_range(0.6, 0.95)), Vector3.UP, rng.randf_range(0.8, 1.25), rng.randf_range(0.8, 1.2), RING, [0.0, 0.0, 0.6][rng.randi() % 3], rng.randf_range(0.6, 0.95), rng.randf() * TAU)
				var hh := rng.randf_range(1.5, 2.5)
				put.call(Vector3(xc + rng.randf_range(-0.2, 0.2), H - hh * 0.5, wall), face, rng.randf_range(0.8, 1.4), hh, DRIPS, [-0.4, 0.0, 0.8][rng.randi() % 3], rng.randf_range(0.6, 1.0), 0.0)
				if rng.randf() < 0.85:
					put.call(Vector3(xc + rng.randf_range(-0.3, 0.3), rng.randf_range(0.7, 1.1), wall), face, 1.0, 1.0, SPLAT, [-0.4, 0.0, 1.2][rng.randi() % 3], rng.randf_range(0.7, 1.0), rng.randf_range(-0.4, 0.4))
				if rng.randf() < 0.55:
					put.call(Vector3(xc + rng.randf_range(-0.4, 0.4), rng.randf_range(1.6, 2.5), wall), face, rng.randf_range(0.7, 1.4), rng.randf_range(0.7, 1.4), MOULD, rng.randf_range(-0.5, 1.2), 0.95, rng.randf() * TAU)
				# on the partitions, both sides of every one of them
				for side in [1, -1]:
					var xp: float = x0 + (i + (0 if side > 0 else 1)) * sw + side * 0.017
					put.call(Vector3(xp, rng.randf_range(0.8, 1.4), wall + s * rng.randf_range(0.5, 1.0)), Vector3(side, 0, 0), 0.95, 0.95, [HANDS, SCRATCH, SMEAR, SPLAT, SCRATCH][rng.randi() % 5], rng.randf_range(-0.7, 1.0), 1.0, rng.randf_range(-0.15, 0.15))
					put.call(Vector3(xp, 1.95 - 0.85, wall + s * 0.75), Vector3(side, 0, 0), 1.5, 1.7, DRIPS, rng.randf_range(-0.6, 1.2), rng.randf_range(0.3, 0.6), 0.0)
				# down the fronts, where hands have been, and out under every door into the aisle
				var front: float = -s * A + s * 0.021
				put.call(Vector3(x0 + i * sw + (0.17 if i == 0 else 0.0), rng.randf_range(0.95, 1.12), front), face, 0.62, rng.randf_range(1.4, 1.75), [DRIPS, SMEAR, DRIPS][rng.randi() % 3], rng.randf_range(-0.8, 0.8), rng.randf_range(0.6, 0.95), 0.0)
				if rng.randf() < 0.5:
					put.call(Vector3(x0 + i * sw + (0.17 if i == 0 else 0.0), rng.randf_range(1.0, 1.5), front + s * 0.002), face, 0.55, 0.55, HANDS, rng.randf_range(-0.5, 1.0), 1.0, rng.randf_range(-0.3, 0.3))
				put.call(Vector3(xc + rng.randf_range(-0.15, 0.15), 0.0, front + s * rng.randf_range(-0.25, 0.25)), Vector3.UP, rng.randf_range(0.9, 1.5), rng.randf_range(0.9, 1.4), [RING, SPLAT, SMEAR, HAIR][rng.randi() % 4], rng.randf_range(-0.6, 0.6), 0.95, rng.randf() * TAU)
			# along the aisle floor
			for i in 5:
				put.call(Vector3(rng.randf_range(-4.2, 4.0), 0.0, -s * rng.randf_range(0.0, 0.8)), Vector3.UP, rng.randf_range(0.8, 1.8), rng.randf_range(0.8, 1.8), [RING, SMEAR, HAIR, SPLAT][rng.randi() % 4], rng.randf_range(-0.7, 1.0), 1.0, rng.randf() * TAU)
			# the two ends of the row, in the cross corridor
			for q in [[x0 - 0.017, Vector3(-1, 0, 0)], [px * 0.5 + 0.017, Vector3(1, 0, 0)]]:
				put.call(Vector3(q[0], 1.62, -s * 1.95), q[1], 1.7, 2.1, DRIPS, 0.0, 0.9, 0.0)
				put.call(Vector3(q[0], rng.randf_range(0.9, 1.5), -s * rng.randf_range(1.6, 2.3)), q[1], 1.1, 1.1, [HANDS, SPLAT, MOULD, HANDS][rng.randi() % 4], rng.randf_range(0.2, 1.1), 1.0, 0.0)
		for i in 9:                                        # the ceiling
			put.call(Vector3(rng.randf_range(-4.2, 4.2), H, rng.randf_range(-2.5, 2.5)), Vector3.DOWN, rng.randf_range(0.9, 2.1), rng.randf_range(0.9, 2.1), [MOULD, RING, RING, MOULD, SPLAT][rng.randi() % 5], rng.randf_range(-0.7, 1.2), 1.0, rng.randf() * TAU)
		# heaped in the bowls. the first few at once, the rest later
		var P := []
		for i in n:
			for s in [1, -1]:
				if rng.randf() < 0.9:
					var bad := rng.randf_range(-1.2, 1.7)
					var at := Vector3(x0 + (i + 0.5) * sw, 0.385, -s * (bz - 0.52))
					P.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(0.135, 0.05 + 0.05 * rng.randf(), 0.15)), at), bad])
					if bad > 0.6 or bad < -0.7:            # and over the side
						P.append([Transform3D(Basis.from_scale(Vector3(0.11, 0.035, 0.12)), Vector3(at.x + rng.randf_range(-0.16, 0.16), 0.02, at.z + s * rng.randf_range(0.30, 0.42))), bad])
						P.append([Transform3D(Basis.from_scale(Vector3(0.05, 0.16, 0.035)), Vector3(at.x + rng.randf_range(-0.08, 0.08), 0.29, at.z + s * 0.225)), bad])
		P.sort_custom(func(a, b) -> bool: return a[1] < b[1])
		# toilets growing out of the walls and the ceiling like mushrooms
		var T := []
		var grow := func(at: Vector3, nn: Vector3, size: float, bad: float) -> void:
			var ref := Vector3(0.3, 0.8, 0.52).normalized() if absf(nn.y) > 0.9 else Vector3.UP
			var xx := ref.cross(nn).normalized()
			var b := Basis(xx, nn, xx.cross(nn)) * Basis(Vector3.UP, rng.randf_range(-0.7, 0.7) + (rng.randf() * TAU if absf(nn.y) > 0.9 else PI))
			b = b * Basis(Vector3.RIGHT, rng.randf_range(-0.2, 0.2))
			T.append([Transform3D(b * Basis.from_scale(Vector3.ONE * size), at - nn * 0.02), bad])
		for c in 7:                                        # clusters: a big one and its young
			var on_ceiling := c < 3 or c == 5
			var s := 1.0 if rng.randf() < 0.5 else -1.0
			var at := Vector3(rng.randf_range(-3.8, 4.0), H, s * rng.randf_range(0.0, 0.9)) if on_ceiling else Vector3(x0 + (rng.randi() % n + 0.5) * sw + rng.randf_range(-0.3, 0.3), rng.randf_range(1.3, 2.1), s * bz)
			if c == 4: at = Vector3(x0 - 0.01, rng.randf_range(0.7, 1.9), s * 1.95)
			var nn := Vector3.DOWN if on_ceiling else (Vector3(-1, 0, 0) if c == 4 else Vector3(0, 0, -s))
			var bad := [0.9, 1.6, 1.8, 0.95, 1.7, 1.4, 1.5][c] as float
			grow.call(at, nn, rng.randf_range(0.7, 1.05), bad)
			for q in 9:
				var a := rng.randf() * TAU
				var r := rng.randf_range(0.30, 0.75)
				var off := Vector3(cos(a), 0, sin(a)) * r if on_ceiling else (Vector3(0, sin(a), cos(a)) * r if c == 4 else Vector3(cos(a), sin(a), 0) * r)
				grow.call(at + off, nn, rng.randf_range(0.12, 0.48), bad + rng.randf_range(0.0, 0.25))
		T.sort_custom(func(a, b) -> bool: return a[1] < b[1])
		# afloat: paper cups, and other things
		var F := []
		for i in 5:
			F.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, PI / 2.0 + rng.randf_range(-0.3, 0.3)), Vector3(rng.randf_range(-4.0, 4.3), 0.012, rng.randf_range(-0.95, 0.95)))])
		var L := []
		for i in 6:
			L.append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(0.026, 0.022, rng.randf_range(0.05, 0.10))), Vector3(rng.randf_range(-4.0, 4.3), 0.004, rng.randf_range(-0.95, 0.95)))])
		sets.append({ "grime": _multi(sq, G, true), "piles": _multi(pile, P), "growth": _multi(grown, T), "cups": _multi(cup, F), "lumps": _multi(pile, L),
			"pile_bad": P.map(func(q) -> float: return q[1]), "grow_bad": T.map(func(q) -> float: return q[1]) })
	# past the last copy there is nothing: a dark the colour of the air, all round
	murk = StandardMaterial3D.new()
	murk.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	murk.albedo_color = Color(0.10, 0.12, 0.07).linear_to_srgb()
	murk.cull_mode = BaseMaterial3D.CULL_FRONT
	var round_you := BoxMesh.new()
	round_you.size = Vector3(px * (2 * ni + 1) - 0.4, 8.0, pz * (2 * nj + 1) - 0.4)
	shell = MeshInstance3D.new()
	shell.mesh = round_you
	shell.material_override = murk
	shell.layers = World.L_FX
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	shell.visible = false
	grp().add_child(shell)
	for h in cells.holders:
		var d := {}
		for what in ["grime", "piles", "growth", "cups", "lumps"]:
			var mi := MultiMeshInstance3D.new()
			mi.layers = World.L_FX if what == "grime" else World.L_DYN
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.visibility_range_end = 27.0 if what != "growth" else 34.0
			h.add_child(mi)
			d[what] = mi
		decks.append(d)
	_dress_cells()
	# the floor's own
	sludge = ShaderMaterial.new()
	sludge.shader = load("res://native/shaders/sludge.gdshader")
	sludge.render_priority = 1
	pool = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(90, 70)
	pm.material = sludge
	pool.mesh = pm
	pool.layers = World.L_DYN
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	grp().add_child(pool)
	_show_level()


func _soil_doors() -> void:
	var sq := QuadMesh.new()
	sq.material = grime
	var kinds := []
	for v in 4:
		var rng := RandomNumberGenerator.new()
		rng.seed = 77 + v
		var G := []
		for q in [[DRIPS, 0.35, 0.95, 0.82, 1.7, -0.6, 0.62], [[HANDS, SMEAR, SCRATCH, SPLAT][v], 0.35 + rng.randf_range(-0.1, 0.1), rng.randf_range(0.75, 1.0), 0.6, 0.6, -0.4, 1.0], [MOULD, 0.30, 0.2, 0.7, 0.55, 0.2, 0.9],
				[[SMEAR, HANDS, SPLAT, HANDS][v], 0.45, 0.6, 0.5, 0.5, 0.7, 1.0]]:
			var out: float = 0.0185 + 0.0004 * G.size()
			G.append([Transform3D(Basis.from_scale(Vector3(q[3], q[4], 1.0)), Vector3(q[1], q[2], out)), Color(q[0], q[5], q[6], 0.0)])
			G.append([Transform3D(Basis(Vector3.UP, PI) * Basis.from_scale(Vector3(q[3], q[4], 1.0)), Vector3(0.7 - q[1], q[2], -out)), Color(q[0], q[5], q[6], 0.0)])
		kinds.append(_multi(sq, G, true))
	for k in stalls.size():
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = kinds[k % 4]
		mi.layers = World.L_FX
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		stalls[k].node.add_child(mi)


func _dress_cells() -> void:
	for k in decks.size():
		var s: Dictionary = sets[(k * 5 + k / 7 + seed_n) % 3]
		for what in decks[k]:
			(decks[k][what] as MultiMeshInstance3D).multimesh = s[what]


## Everything that says how bad it is.
func _show_level() -> void:
	grime.set_shader_parameter("level", level)
	for s in sets:
		(s.piles as MultiMesh).visible_instance_count = (s.pile_bad as Array).filter(func(b: float) -> bool: return b <= level).size()
		(s.growth as MultiMesh).visible_instance_count = (s.grow_bad as Array).filter(func(b: float) -> bool: return b <= level).size()
	var deep := depth()
	for d in decks:
		for what in ["cups", "lumps"]:
			d[what].visible = level > 0.7
			d[what].position.y = deep
	sludge.set_shader_parameter("amount", clampf(0.24 + level * 0.40 + wrong * 0.03, 0.0, 1.0))
	sludge.set_shader_parameter("pink", st.smooth(0.9, 2.0, level) * 0.85)
	pool.position.y = deep


## How stained everything itself is, 0 to 1 (it has to be put back: other places are made of the same things).
var stain := 0.0

func _stain(k: float) -> void:
	stain = k
	for q in tints:
		(q[0] as ShaderMaterial).set_shader_parameter("albedo", (q[1] as Color).lerp(q[2], k))


func depth() -> float:
	return 0.008 + 0.055 * level + minf(0.03, wrong * 0.004)


func _build_glow() -> void:
	glow = Node3D.new()
	grp().add_child(glow)
	var gr := Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gr.colors = PackedColorArray([Color(1, 1, 1), Color(0.35, 0.35, 0.35), Color(0, 0, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 96
	gt.height = 96
	# light spilling out under the door, and up the walls inside
	for q in [[Vector3(0.35, 0.016, 0.25), 1.5, 2.0, -PI / 2.0, 1.0], [Vector3(0.35, 2.05, -1.45), 1.25, 2.6, 0.0, 0.6], [Vector3(0.35, 2.66, -0.6), 1.3, 1.6, PI / 2.0, 0.5]]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = gt
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.render_priority = 3
		m.set_meta("k", q[4])
		var mi: MeshInstance3D = Clues.quad(q[1], q[2], m)
		mi.position = q[0]
		mi.rotation.x = q[3]
		glow.add_child(mi)
		glow_mats.append(m)
	glow_lamp = OmniLight3D.new()
	glow_lamp.position = Vector3(0.35, 0.7, -0.55)
	glow_lamp.light_color = PINK
	glow_lamp.omni_range = 3.2
	glow_lamp.light_cull_mask = World.L_DYN
	glow_lamp.shadow_enabled = false
	glow_lamp.light_bake_mode = Light3D.BAKE_DISABLED
	glow.add_child(glow_lamp)
	glow.visible = false


func _part(parent: Node3D, mesh: Mesh, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.layers = World.L_DYN
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi


## What is behind the first two right doors, and what comes out of some of the wrong ones. Laid out from the door's hinge.
func _build_behind() -> void:
	# the drink: every paper cup you have ever been given, and the bowl full of it
	cups = Node3D.new()
	grp().add_child(cups)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.80, 0.76, 0.70)
	paper.roughness = 0.8
	var pink := StandardMaterial3D.new()
	pink.albedo_color = Color(0.72, 0.17, 0.38)
	pink.roughness = 0.12
	var china := StandardMaterial3D.new()
	china.albedo_color = Color(0.62, 0.58, 0.47)
	china.roughness = 0.2
	# its own toilet, over the one in the bake, so that the light in there falls on it
	var own := MeshInstance3D.new()
	own.mesh = toilet
	own.set_surface_override_material(0, china)
	own.set_surface_override_material(1, pink)
	own.layers = World.L_DYN
	own.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	own.position = Vector3(0.35, 0.0, -0.98)
	own.scale = Vector3(1.04, 1.02, 1.04)
	cups.add_child(own)
	pink.emission_enabled = true
	pink.emission = PINK
	pink.emission_energy_multiplier = 0.03
	var disc := CylinderMesh.new()
	disc.top_radius = 0.165
	disc.bottom_radius = 0.165
	disc.height = 0.012
	disc.radial_segments = 24
	disc.rings = 1
	var full := _part(cups, disc, Vector3(0.35, 0.432, -0.98), pink)
	full.scale = Vector3(0.95, 1.0, 1.25)
	var spill := CylinderMesh.new()
	spill.top_radius = 0.5
	spill.bottom_radius = 0.52
	spill.height = 0.008
	spill.radial_segments = 28
	spill.rings = 1
	_part(cups, spill, Vector3(0.35, 0.014, -0.70), pink).scale = Vector3(1.0, 1.0, 1.25)
	for k in 5:
		_part(cups, _tiny(Vector3(0.018 + 0.02 * rng.randf(), 0.40, 0.006)), Vector3(0.35 + (k - 2) * 0.055, 0.22, -0.735 + absf(k - 2) * 0.012), pink)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.036
	cm.bottom_radius = 0.027
	cm.height = 0.085
	cm.radial_segments = 14
	cm.rings = 1
	for k in 70:
		var side := rng.randf() < 0.5
		var at := Vector3(0.35 + (rng.randf_range(-0.58, -0.30) if side else rng.randf_range(0.30, 0.58)), 0.045, rng.randf_range(-1.40, -0.12))
		var up := int(rng.randf() * 5.0) if absf(at.x - 0.35) > 0.36 else 0
		var c := _part(cups, cm, at + Vector3(0, up * 0.075, 0), paper)
		if up == 0 and rng.randf() < 0.45:
			c.rotation = Vector3(PI / 2.0, rng.randf() * TAU, 0)
			c.position.y = 0.034
		elif up == 0 or rng.randf() < 0.4:
			var top := CylinderMesh.new()
			top.top_radius = 0.033
			top.bottom_radius = 0.033
			top.height = 0.004
			top.radial_segments = 14
			top.rings = 1
			_part(c, top, Vector3(0, 0.041, 0), pink)
	for k in 9:
		_part(cups, cm, Vector3(0.35 + rng.randf_range(-0.17, 0.17), 0.858 + 0.085 * int(k / 5), -1.40 + rng.randf_range(-0.05, 0.05)), paper)
	cups.visible = false
	# a television on the toilet. it is showing you
	telly = Node3D.new()
	grp().add_child(telly)
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color(0.09, 0.06, 0.04)
	shell.roughness = 0.45
	_part(telly, _tiny(Vector3(0.62, 0.50, 0.46)), Vector3(0.35, 0.70, -1.02), shell)
	telly_mat = ShaderMaterial.new()
	telly_mat.shader = load("res://native/shaders/crt.gdshader")
	telly_mat.set_shader_parameter("gain", 0.34)
	var scr: MeshInstance3D = Clues.quad(0.46, 0.36, telly_mat)
	scr.position = Vector3(0.31, 0.71, -0.786)
	telly.add_child(scr)
	for q in [[0.60, 0.82], [0.60, 0.72]]:
		var knob := CylinderMesh.new()
		knob.top_radius = 0.022
		knob.bottom_radius = 0.024
		knob.height = 0.02
		_part(telly, knob, Vector3(q[0], q[1], -0.78), paper).rotation.x = PI / 2.0
	telly.visible = false
	# and what should have stayed behind the door
	burst = Node3D.new()
	grp().add_child(burst)
	var pile_m := w.live_material("pile", Color(0.115, 0.066, 0.024), 0.0, 0.24, { "detail": Vector4(0.5, 0.25, 0.010, 16) })
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	for k in 26:
		var at := Vector3(0.35 + rng.randf_range(-0.30, 0.30), 0.0, rng.randf_range(-1.2, 0.55))
		var r := rng.randf_range(0.10, 0.24)
		var b := _part(burst, ball, at + Vector3(0, 0.02 + maxf(0.0, -at.z - 0.2) * 0.45 * rng.randf(), 0), pile_m)
		b.scale = Vector3(r, r * rng.randf_range(0.35, 0.7), r)
	burst.visible = false


func _build_portal() -> void:
	# the doorway that should not be there: what is behind the last door, seen by a second camera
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
	grp().add_child(portal_quad)


func clear_portal() -> void:
	portal.on(false)
	portal_quad.visible = false
	portal_at = null


# --------------------------------------------------------------------------------------------- the grid
## Lay the cells out round the player, and hang the few doors there are.
func layout(force: bool) -> void:
	var p = g.player
	var i0 := roundi((p.x - ax) / px)
	var j0 := roundi((az - p.z) / pz)
	if not force and i0 == ci and j0 == cj:
		return
	ci = i0
	cj = j0
	var spots := []
	spots.resize((2 * ni + 1) * (2 * nj + 1))
	for i in range(ci - ni, ci + ni + 1):
		for j in range(cj - nj, cj + nj + 1):
			if not (half and i > 0):
				spots[posmod(i, 2 * ni + 1) * (2 * nj + 1) + posmod(j, 2 * nj + 1)] = [b_x(i), b_z(j)]
	var near := []
	g.colliders.resize(base)
	for i in range(ci - 1, ci + 2):
		for j in range(cj - 1, cj + 2):
			if not (half and i > 0):
				near.append([b_x(i), b_z(j)])
				g.add_colliders(st.zone("bath").def.colliders, b_x(i), b_z(j))
	w.place_cells(cells, spots, near, Vector2(b_x(mini(ci, 0) if half else ci), b_z(cj)))
	pool.position = Vector3(b_x(ci) if not half else b_x(mini(ci, 0)) - 45.0 + px * 0.5, pool.position.y, b_z(cj))
	shell.visible = not half
	shell.position = Vector3(b_x(ci), H * 0.5, b_z(cj))
	var used := 0
	live.clear()
	for i in range(ci - 3, ci + 4):
		for j in range(cj - 2, cj + 3):
			if half and i > 0:
				continue
			for k in n:
				var key := "%d,%d,%d" % [i, j, k]
				var is_right := key == target
				if used >= stalls.size() or (not is_right and hash3(i + seed_n * 17, j, k) > 0.11):
					continue
				var d := stalls[used]
				used += 1
				d.key = key
				d.i = i
				d.j = j
				d.k = k
				d.x = b_x(i) + x0 + k * sw + 0.3
				d.z = b_z(j) - A
				d.node.position = Vector3(d.x, 0.2, d.z)
				d.node.visible = true
				d.open = 1.0 if key == opened or tried.get(key, "") in ["burst", "sitter"] else 0.0
				d.node.rotation.y = -1.45 * d.open
				d.shoes.visible = not is_right and what_is(d) == "occupied"
				var sym: int = g.stages.clues.deck[CARD]
				if not is_right:
					sym = (sym + 1 + int(hash3(i, j + 31, k + seed_n) * 4.0)) % 5
				d.ink.material_override = _scratched(sym)
				live.append(d)
	while used < stalls.size():
		stalls[used].node.visible = false
		used += 1


var _inks := {}

func _scratched(symbol: int) -> StandardMaterial3D:
	if not _inks.has(symbol):
		_inks[symbol] = g.stages.clues.ink(symbol, Color(0.05, 0.03, 0.02))
	return _inks[symbol]


## What is behind a wrong door (always the same thing behind the same door).
func what_is(d: Stall) -> String:
	var h := hash3(d.i * 3 + seed_n, d.j * 5 + 11, d.k + 97)
	return "occupied" if h < 0.36 else ("locked" if h < 0.56 else ("burst" if h < 0.82 else "sitter"))


## Choose the next right door: two or three rows and columns away.
func aim() -> void:
	var turns := [[2, 1], [1, 2], [-2, 1], [-1, 2], [2, -1], [1, -2], [-2, -1], [-1, -2]]
	var q: Array = turns[randi() % turns.size()]
	var i: int = roundi((g.player.x - ax) / px) + q[0]
	var j: int = roundi((az - g.player.z) / pz) + q[1]
	var k := 1 + randi() % (n - 1)
	target_ijk = [i, j, k]
	target = "%d,%d,%d" % [i, j, k]
	target_at = Vector3(b_x(i) + x0 + k * sw + 0.65, y + 1.0, b_z(j) - A)
	glow.position = Vector3(target_at.x - 0.35, 0.0, target_at.z)
	glow.visible = true
	lost = 0.0


# ----------------------------------------------------------------------------------------------- the stage
## Before you are in it: what you see from the staff hallway.
func peek(colliders: int) -> void:
	base = colliders
	half = true
	ci = 1 << 30
	level = 0.0
	level_to = 0.0
	wrong = 0
	target = ""
	opened = ""
	glow.visible = false
	grp().position = Vector3(0.0, y, 0.0)
	_show_level()


func enter(o: Dictionary) -> void:
	var p = g.player
	p.y = y
	if not o.get("keep", false):
		p.x = ax - 1.0
		p.z = az
		p.yaw = PI / 2.0
		p.pitch = 0.0
	grp().position = Vector3(0.0, y, 0.0)
	half = false
	base = 0
	seed_n = randi() % 1000 if not o.get("keep", false) else seed_n
	tried.clear()
	right = 0
	wrong = 0
	level = 0.0
	level_to = 0.0
	opened = ""
	dark = 0.0
	t = 0.0
	walked = 0.0
	ping_t = 2.5
	cups.visible = false
	telly.visible = false
	burst.visible = false
	_people()
	aim()
	_show_level()
	layout(true)


func leave() -> void:
	clear_portal()
	st.gain("light_dim", 1.0)
	st.gain("light_cool", 1.0)
	level = 0.0
	wrong = 0
	_show_level()
	_stain(0.0)
	glow.visible = false
	for q in folk:
		q.y = -60.0
	g.audio.mix({ "drips": 0.0, "flies": 0.0 })


## A few of the stalls are in use. Nobody in them minds you.
func _people() -> void:
	if folk.is_empty():
		for who in ["man_a", "woman_b", "man_b", "woman_a"]:
			var q = g.folk.spawn({ "who": who, "p": [ax, az], "k": "sit", "yaw": 0.0, "y": -60.0 }, st.zone("bath"))
			if q != null:
				q.bump = false
				folk.append(q)
				if q.scan:                             # it is dark in there
					for i in q.mesh.mesh.get_surface_count():
						(q.mesh.get_surface_override_material(i) as BaseMaterial3D).emission_energy_multiplier = 0.05
	for q in folk:
		q.posted = false
		q.seen = false
		_seat(q)


## Somewhere out of sight, on a toilet; or standing in front of one with their back to you.
func _seat(q) -> void:
	var p = g.player
	for tries in 12:
		var i: int = ci if absi(ci) < 1000 else 0
		var j: int = cj if absi(cj) < 1000 else 0
		i += randi() % 5 - 2
		j += randi() % 3 - 1
		var s := 1 if randf() < 0.5 else -1
		var k := randi() % n
		var x := b_x(i) + x0 + (k + 0.5) * sw
		var z := b_z(j) - s * (A + 1.5 - 0.56)
		var d: float = st.dist(x, z, p.x, p.z)
		var facing: float = ((x - p.x) * -sin(p.yaw) + (z - p.z) * -cos(p.yaw)) / maxf(d, 0.01)
		if d < 4.0 or d > 20.0 or (d < 14.0 and facing > 0.2) or (s > 0 and (hash3(i + seed_n * 17, j, k) <= 0.11 or "%d,%d,%d" % [i, j, k] == target)):
			continue
		q.x = x
		q.y = 0.0
		if randf() < 0.65:
			g.folk.play(q, "sit", 0.0)
			q.z = z
			q.yaw = 0.0 if s > 0 else PI
		else:
			g.folk.play(q, "idle", 0.0)
			q.z = z + s * 0.62
			q.yaw = PI if s > 0 else 0.0
		q.seen = false
		return


func knock(d: Stall) -> void:
	if d.key == target:
		_right_door(d)
		return
	var what := what_is(d)
	tried[d.key] = what
	wrong += 1
	match what:
		"occupied":
			g.audio.play("sfx_stall_rattle", 1.0)
			g.after(0.7, func() -> void: g.voice("\u201coccupied.\u201d", 2.4, "voice_occupied", 1.0))
		"locked":
			g.audio.play("sfx_stall_rattle", 1.0)
			g.audio.play("sfx_gurgle", 0.8, 1.0, 0.9)
		"burst":
			burst.position = Vector3(d.x, 0.0, d.z)
			burst.visible = true
			g.audio.play("sfx_stall_burst", 1.0)
			g.audio.play("sfx_gurgle", 0.9, 0.8, 1.1)
			g.fx.shake = 1.2
			g.after(0.5, func() -> void: g.fx.shake = 0.0)
			g.say_once("bath_burst", "you should not have opened that one.", 4.0)
		"sitter":
			g.audio.swing()
			var q = folk[0] if not folk.is_empty() else null
			for f in folk:
				if st.dist(f.x, f.z, g.player.x, g.player.z) > st.dist(q.x, q.z, g.player.x, g.player.z): q = f
			if q != null:
				q.x = d.x + 0.35
				q.z = d.z - 0.94
				q.y = 0.0
				q.yaw = 0.0
				q.seen = false
				q.look = 1
				g.folk.play(q, "sit", 0.0)
			g.say_once("bath_sitter", "they do not mind.", 3.5)


func _right_door(d: Stall) -> void:
	opened = d.key
	g.audio.swing()
	g.stages.clues.notice(CARD)
	if right < 2:
		var thing: Node3D = cups if right == 0 else telly
		thing.position = Vector3(d.x, 0.0, d.z)
		thing.visible = true
		if right == 1:
			var pics: Array = g.stages.pictures()
			telly_mat.set_shader_parameter("use_tex", 0.0 if pics.is_empty() else 1.0)
			if not pics.is_empty(): telly_mat.set_shader_parameter("tex", pics[-1].tex)
			g.say_once("bath_tv", "someone has left a television. it is showing you.", 4.5)
		return
	# behind the last: the hospital corridor, seen by a camera that stands as far into it as you stand from the door
	var h: Dictionary = w.data.hosp
	var mx: float = d.x + 0.35
	portal_off = Vector3(mx - h.entry[0], y, d.z - h.entry[2])
	for z in ["hosp", "airport"]:
		st.zone(z).group.position = Vector3.ZERO
		st.show(z, true)
	st.doors.hosp.open = 1.0
	st.doors.hosp.want = 1.0
	st.swing_door(st.doors.hosp, 0.0)
	portal_quad.position = Vector3(mx, 0.975, d.z)
	portal_quad.visible = true
	portal.on(true)
	portal_at = Vector2(mx, d.z)
	glow.visible = false
	g.say("behind this one there is a hospital.", 4.5)


## The lights go; when they are back, it has all come up.
func flush() -> void:
	g.audio.play("sfx_flush", 1.0)
	right += 1
	dark = 2.6
	g.fx.shake = 0.8
	g.after(0.9, func() -> void:
		if g.stage_name != "bath": return
		g.audio.play("sfx_lights_out", 1.0)
		g.fade(0.985, Color.BLACK, 60)
		cups.visible = false
		telly.visible = false
		burst.visible = false
		opened = ""
		tried.clear()
		seed_n = randi() % 1000
		aim()
		_dress_cells()
		layout(true)
		for q in folk: _seat(q))
	g.after(2.6, func() -> void:
		if g.stage_name != "bath": return
		level_to = float(right)
		g.fx.shake = 0.0
		g.fade(0.0, Color.BLACK, 160)
		g.audio.play("sfx_gurgle", 1.0, 0.85, 0.2)
		ping_t = 3.0
		g.say("it comes back up." if right == 1 else "all of it comes back up.", 4.0))


func update(dt: float, now: float, moved: float) -> void:
	var p = g.player
	t += dt
	walked += moved
	dark = maxf(0.0, dark - dt)
	layout(false)
	if walked > 6.0 and right == 0: g.say_once("bath2", "none of the toilets work. one of them is beeping.", 5.5)
	# how bad it is catches up with how bad it should be: you can watch it rise
	if absf(level - level_to) > 0.001 or fmod(t, 0.5) < dt:
		level = move_toward(level, level_to, dt * 0.35)
		_show_level()
	if absf(stain - (0.35 + 0.3 * level)) > 0.004: _stain(move_toward(stain, 0.35 + 0.3 * level, dt * 0.16))
	var grade: Dictionary = GRADES[clampi(roundi(level_to), 0, 2)]
	g.set_grade(grade)
	murk.albedo_color = murk.albedo_color.lerp(Color(grade.fog[0], grade.fog[1], grade.fog[2]).linear_to_srgb(), minf(1.0, dt))
	p.speed_k = 1.0 - 0.15 * level
	p.surface = "wet" if level > 0.25 or fmod(walked, 5.0) < 1.6 else "tile"
	sludge.set_shader_parameter("walker", Vector4(p.x, p.z, clampf(moved / maxf(dt, 0.001) / 3.0, 0.0, 1.0), 0.0))

	# the right door calls
	var far: float = st.dist(p.x, p.z, target_at.x, target_at.z)
	glow_k = maxf(0.0, glow_k - dt * 0.9)
	if portal_at == null and dark <= 0.0:
		ping_t -= dt
		if ping_t < 0.0:
			ping_t = 2.3 if opened == "" else 4.0
			glow_k = 1.0
			g.stages.clues.ping(target_at, TONES[mini(right, 2)], 0.34, 34.0)
		lost = lost + dt if far > 32.0 else 0.0
		if lost > 6.0 and opened == "": aim()          # wandered off: it is somewhere nearer now
	for m in glow_mats:
		var c: Color = PINK * (0.035 + 0.13 * glow_k) * float(m.get_meta("k"))
		m.albedo_color = Color(c.r, c.g, c.b, 1.0)
	glow_lamp.light_energy = 0.10 + 0.35 * glow_k

	var want := ""
	var act := Callable()
	for d in live:
		var gone: bool = d.key == opened or tried.get(d.key, "") in ["burst", "sitter"]
		if gone and d.open < 1.0:
			d.open = minf(1.0, d.open + dt * 1.4)
			d.node.rotation.y = -1.45 * d.open * d.open * (3.0 - 2.0 * d.open)
		if not gone or d.open < 0.6:
			if absf(d.x - p.x) < 6.0 and absf(d.z - p.z) < 6.0:
				g.dyn_colliders.append([d.x, d.z - 0.05, d.x + 0.7, d.z + 0.05])
		if dark <= 0.0 and p.z > d.z and st.dist(p.x, p.z, d.x + 0.35, d.z + 0.5) < 1.15:
			if d.key == opened and right < 2 and d.open > 0.8:
				want = "flush"
				act = flush
			elif opened == "" and not tried.has(d.key):
				want = "try the door"
				act = knock.bind(d)
	g.prompt(want, act)
	if portal_at != null:
		portal.fit(g.get_viewport(), g.cam)
		portal.follow(w.env)
		var hg: Dictionary = st.defs.hosp.grade
		portal.env.fog_light_color = Color(hg.fog[0], hg.fog[1], hg.fog[2]).linear_to_srgb()
		portal.env.fog_depth_end = 2.1 / hg.density
		portal.cam.global_transform = Transform3D(g.cam.global_basis, g.cam.global_position - portal_off)
		if p.z < portal_at.y + 0.09 and absf(p.x - portal_at.x) < 0.4:
			p.x -= portal_off.x
			p.z -= portal_off.z
			clear_portal()
			g.go_stage("hosp", { "keep": true })
			return
	_crowd()
	_insects(dt, now)
	# the lights are not well, and get worse
	var fl := 0.86 + 0.14 * sin(now * 50.0) * (1.0 if sin(now * 2.3) > 0.6 else 0.0)
	st.gain("light_dim", fl * (0.3 if sin(now * 0.9) > 0.92 - 0.3 * level else 1.0))
	st.gain("light_cool", 1.0 if level < 1.2 or sin(now * 1.7) * sin(now * 5.3) < 0.55 else 0.45)
	g.audio.mix({ "indoor": 0.2, "muzak": 0.0, "ocean": 0.0, "tones": 0.4, "hum": 0.7, "air": 0.15, "radio": 0.0, "clock": 0.0,
		"drips": 0.75 + 0.3 * level, "flies": _fly_k * (0.35 + 0.45 * level) })


const GRADES := [
	{ "exposure": 2.9, "fog": [0.10, 0.12, 0.07], "density": 0.056, "tint": [0.96, 1.0, 0.88], "sat": 0.78, "warp": 0.04 },
	{ "exposure": 3.2, "fog": [0.10, 0.085, 0.03], "density": 0.062, "tint": [1.04, 1.0, 0.80], "sat": 0.88, "warp": 0.10 },
	{ "exposure": 3.3, "fog": [0.10, 0.045, 0.035], "density": 0.070, "tint": [1.08, 0.95, 0.84], "sat": 0.98, "warp": 0.18 },
]


## Look at one of them, look away: they are using a different one.
func _crowd() -> void:
	var p = g.player
	var fx := -sin(p.yaw)
	var fz := -cos(p.yaw)
	for q in folk:
		var dx: float = q.x - p.x
		var dz: float = q.z - p.z
		var d := maxf(0.01, sqrt(dx * dx + dz * dz))
		var facing := (dx * fx + dz * fz) / d
		if facing > 0.75 and d < 11.0: q.seen = true
		q.look = 1 if level_to >= 2.0 or q.look == 1 and d < 5.0 else 0
		if (q.seen and facing < 0.0 and d > 3.0) or d > 24.0:
			q.look = 0
			_seat(q)


var _fly_k := 0.0

func _insects(_dt: float, now: float) -> void:
	var p = g.player
	# four swarms, each over a heap near you
	fly_at.clear()
	for q in [[0, 0, 1, 1], [0, 0, 4, -1], [1, 0, 2, 1], [-1, 1, 3, -1]]:
		fly_at.append(Vector3(b_x(ci + q[0]) + x0 + (q[2] + 0.5) * sw, 0.75, b_z(cj + q[1]) - q[3] * (A + 0.98)))
	if burst.visible: fly_at[2] = burst.position + Vector3(0.35, 0.7, -0.3)
	var nearest := 1e9
	for f in fly_at: nearest = minf(nearest, st.dist(p.x, p.z, f.x, f.z))
	_fly_k = clampf(1.15 - nearest / 5.0, 0.0, 1.0)
	var shown := 16 + int(24.0 * level)
	for i in flies.instance_count:
		if i >= shown:
			flies.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -50, 0)))
			continue
		var c := fly_at[i % 4]
		var a := float(i) * 1.7
		var at := c + Vector3(sin(now * (1.9 + a * 0.13) + a) * 0.34 + sin(now * 7.1 + a * 3.0) * 0.07, cos(now * (1.3 + a * 0.09) + a * 2.0) * 0.28 + sin(now * 9.3 + a) * 0.05, cos(now * (2.2 + a * 0.07) + a * 1.3) * 0.34)
		flies.set_instance_transform(i, Transform3D(Basis(Vector3.UP, now * 3.0 + a), at))
	for i in drips.instance_count:
		var period := 1.1 + hash3(i, 3, 1) * 2.4
		var f := fposmod(now / period + hash3(i, 5, 2), 1.0)
		var turn := int(now / period + hash3(i, 5, 2))
		var x := b_x(ci) + (hash3(i, turn, 7) - 0.5) * 11.0
		var z := b_z(cj) + (hash3(i, turn, 9) - 0.5) * 9.0
		var fall := H - 4.9 * pow(f * period, 2.0)
		drips.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x, fall if fall > 0.0 and i < 8 + int(9.0 * level) else -50.0, z)))


# --------------------------------------------------------------------------------------------- for test runs
## Bring the right door here, open it, and stand in front of it.
func to_door(open := true) -> void:
	for d in live:
		if d.key == target:
			_stand(d, open)
			return
	g.player.x = target_at.x
	g.player.z = target_at.z + 1.7
	layout(true)
	for d in live:
		if d.key == target: _stand(d, open)


func _stand(d: Stall, open: bool) -> void:
	g.player.x = d.x + 0.35
	g.player.z = d.z + 1.5
	g.player.yaw = 0.0
	g.player.pitch = -0.12
	if open: knock(d)


func make_bad(k: int, move := false) -> void:
	right = k
	level = float(k)
	level_to = level
	opened = ""
	cups.visible = false
	telly.visible = false
	if move:                                       # and look down an aisle at it
		g.player.x = b_x(ci) - 3.9
		g.player.z = b_z(cj)
		g.player.yaw = -PI / 2.0
		g.player.pitch = -0.08
		aim()
	_show_level()
	layout(true)


func to_person() -> void:
	var q = folk[0]
	q.x = b_x(ci) + x0 + 1.5 * sw
	q.z = b_z(cj) - (A + 1.5 - 0.56)
	q.y = 0.0
	q.yaw = 0.0
	g.folk.play(q, "sit", 0.0)
	g.player.x = q.x + 0.1
	g.player.z = b_z(cj) + 0.4
	g.player.yaw = 0.0
	g.player.pitch = -0.15
	layout(true)
