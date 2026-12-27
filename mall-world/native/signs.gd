extends Node
## Every sign in the mall. None of them can be read (see shaders/sign.gdshader).

const LETTERS := "ABCDEFGHJKLMNPRSTUVXYZ"
const KINDS := { "shop": 0.0, "exit": 1.0, "small": 2.0, "menu": 3.0, "board": 4.0 }

class Rec:
	var node: MeshInstance3D
	var n := Vector3.FORWARD
	var far := 9.0
	var hold := 0.0
	var mix := 0.0

## The sheet of glyphs: drawn once with the system's sans-serif, then kept as a picture.
class Sheet extends Control:
	var font: Font
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 768, 512), Color.BLACK)
		for i in 28:
			var c := Vector2((i % 8) * 96 + 48, (i / 8) * 128 + 64)
			if i < 22:
				var ch := "ABCDEFGHJKLMNPRSTUVXYZ"[i]
				var w := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
				draw_string(font, c + Vector2(-w * 0.5, (font.get_ascent(100) - font.get_descent(100)) * 0.5 - 4.0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 100, Color.WHITE)
				continue
			var s := 33.0
			var col := Color.WHITE
			var lw := 10.0
			match i - 22:
				0:
					draw_arc(c, s, 0.0, TAU, 48, col, lw, true)
				1:
					draw_rect(Rect2(c - Vector2(s, s), Vector2(s, s) * 2.0), col, false, lw)
				2:
					draw_line(c - Vector2(s, s), c + Vector2(s, s), col, lw, true)
					draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, lw, true)
				3:
					for dx in [-0.7, 0.0, 0.7]:
						var pts := PackedVector2Array()
						var a: Vector2 = c + Vector2(dx * s - s * 0.12, -s)
						var b: Vector2 = c + Vector2(dx * s + s * 0.5, -s * 0.4)
						var d: Vector2 = c + Vector2(dx * s - s * 0.7, s * 0.4)
						var e: Vector2 = c + Vector2(dx * s + s * 0.12, s)
						for k in 17:
							pts.append(a.bezier_interpolate(b, d, e, k / 16.0))
						draw_polyline(pts, col, lw, true)
				4:
					var pts := PackedVector2Array()
					for k in 11:
						var ang := -PI / 2.0 + k * PI / 5.0
						pts.append(c + Vector2(cos(ang), sin(ang)) * (s * 0.45 if k % 2 == 1 else s * 1.1))
					draw_polyline(pts, col, lw, true)
				5:
					draw_polyline(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, s * 0.85), c + Vector2(-s, s * 0.85), c + Vector2(0, -s)]), col, lw, true)

var game
var material: ShaderMaterial
var quad: QuadMesh
var recs: Array[Rec] = []
var _seed := 1


func build() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(768, 512)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var sheet := Sheet.new()
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Helvetica Neue", "Helvetica", "Arial", "Segoe UI", "Liberation Sans", "DejaVu Sans"])
	f.font_weight = 700
	sheet.font = f
	sheet.size = Vector2(768, 512)
	vp.add_child(sheet)
	add_child(vp)
	var img: Image = null
	if DisplayServer.get_name() != "headless":          # (a test run without a window draws nothing, and would wait for ever)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		img = vp.get_texture().get_image()
	if img == null:
		img = Image.create(768, 512, false, Image.FORMAT_R8)
	img.convert(Image.FORMAT_R8)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	vp.queue_free()
	material = ShaderMaterial.new()
	material.shader = load("res://native/shaders/sign.gdshader")
	material.set_shader_parameter("atlas", tex)
	material.render_priority = 3
	quad = QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	for zname in game.world.zones:
		var z: World.Zone = game.world.zones[zname]
		if z.def.kind != "cell":
			add_to(z.def.get("signs", []), z.group)


## Put up a zone's signs under a node (each copy of a repeated cell gets its own, so no two say the same nothing).
func add_to(defs: Array, parent: Node3D) -> Array[Rec]:
	var out: Array[Rec] = []
	for s in defs:
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.scale = Vector3(s.w, s.h, 1.0)
		var n := Vector3(sin(s.yaw), 0.0, cos(s.yaw))
		mi.position = Vector3(s.p[0], s.p[1], s.p[2]) + n * 0.03
		mi.rotation.y = s.yaw
		mi.layers = World.L_FX
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.set_instance_shader_parameter("tint", Vector3(s.c[0], s.c[1], s.c[2]))
		mi.set_instance_shader_parameter("shape", Vector4(s.w, s.h, KINDS.get(s.k, 0.0), float(_seed)))
		mi.set_instance_shader_parameter("mix_k", 0.0)
		_seed += 1
		parent.add_child(mi)
		var r := Rec.new()
		r.node = mi
		r.n = n
		r.far = maxf(9.0, s.w * 3.2)
		recs.append(r)
		out.append(r)
	return out


func update(dt: float) -> void:
	var cam: Camera3D = game.cam
	var cp := cam.global_position
	var fwd := -cam.global_basis.z
	for s in recs:
		if not s.node.is_visible_in_tree():
			continue
		var v := s.node.global_position - cp
		var dist := v.length()
		if dist > 60.0:
			continue
		var facing := -v.dot(s.n) / dist                 # are we in front of it
		var gaze := (v / dist).dot(fwd)
		if dist < s.far and facing > 0.25 and gaze > 0.985:
			s.hold += dt
		else:
			s.hold = maxf(0.0, s.hold - dt * 0.35)
		var target := 1.0 if s.hold > 0.5 else 0.0
		if target > 0.0 and s.mix < 0.05 and game.mode == "play":
			game.say_once("signs", "you try to read it. the letters slide apart into shapes.", 5.0)
		if absf(target - s.mix) > 0.001:
			s.mix += (target - s.mix) * minf(1.0, dt * 2.2)
			s.node.set_instance_shader_parameter("mix_k", s.mix)
