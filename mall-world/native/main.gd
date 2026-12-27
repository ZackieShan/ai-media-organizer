extends Node
## THE MALL WORLD
## A walk through a dream of a shopping mall, in the order the dream goes.
## The places come from Blender (blender/build_mall.py); world.gd puts them together and lights them;
## people.gd fills them with people who have no faces; stages.gd is the dream itself. This file is the dreamer.

const Stages := preload("res://native/stages.gd")
const Folk := preload("res://native/people.gd")
const DreamAudio := preload("res://native/audio.gd")
const Mirror := preload("res://native/mirror.gd")
const Signs := preload("res://native/signs.gd")
const Art := preload("res://native/art.gd")

## How much is asked of the graphics card. This was made for a fast one, so "ultra" is where it starts.
const QUALITY := {
	"ultra": { "shadow": 8192, "soft": RenderingServer.SHADOW_QUALITY_SOFT_ULTRA, "ssao": RenderingServer.ENV_SSAO_QUALITY_ULTRA, "ssao_half": false,
		"ssil": RenderingServer.ENV_SSIL_QUALITY_HIGH, "ssr": true, "ssr_half": false, "fog": 160, "sss": RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH, "taa": true, "mirror": 1.0 },
	"high": { "shadow": 4096, "soft": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "ssao": RenderingServer.ENV_SSAO_QUALITY_HIGH, "ssao_half": true,
		"ssil": RenderingServer.ENV_SSIL_QUALITY_MEDIUM, "ssr": true, "ssr_half": true, "fog": 96, "sss": RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM, "taa": true, "mirror": 0.75 },
	"medium": { "shadow": 2048, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "ssao": RenderingServer.ENV_SSAO_QUALITY_MEDIUM, "ssao_half": true,
		"ssil": -1, "ssr": true, "ssr_half": true, "fog": 64, "sss": RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_LOW, "taa": true, "mirror": 0.5 },
	"low": { "shadow": 1024, "soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, "ssao": -1, "ssao_half": true,
		"ssil": -1, "ssr": false, "ssr_half": true, "fog": 0, "sss": RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED, "taa": false, "mirror": 0.5 },
}
const SETTINGS := "user://mall_world.cfg"
const SAVE := "user://mall_world_save.json"
## The places the dream can be picked up from again (the lift is only on the way to one).
const SAVED := ["mall", "hall", "upper", "bath", "hosp", "beach", "school", "office"]
const ENDINGS := 4

class Player:
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var yaw := 0.0
	var pitch := 0.0
	var vx := 0.0
	var vz := 0.0
	var bob := 0.0
	var stride := 0.0
	var r := 0.3
	var eye := 1.62
	var surface := "tile"
	var speed_k := 1.0

class CamFx:
	var roll := 0.0
	var lift := 0.0
	var shake := 0.0

var world: World
var ui: DreamUI
var audio: DreamAudio
var folk: Folk
var stages: Stages
var mirror: Mirror
var signs: Signs
var cam: Camera3D
var bot                             # plays the game by itself (test runs: --bot=pass|fail|refuse|watch)
var args := {}
var quality := "ultra"
## What the player has set (the Options window): how loud, how fast the mouse turns you, how wide you see, up for down,
## and whether sounds that point the way are also written down.
var opts := { "volume": 1.0, "mouse": 1.0, "fov": 72.0, "invert": false, "cues": true }
## Which time through the dream this is, how the last one ended ("", "fail", "pass", "refuse", "watch"), and all the ways it has.
var dream := 1
var last := ""
var endings := {}

# state
var mode := "load"                 # load | title | play | end
var stage_name := ""
var stage := {}
var seen := {}
var time := 0.0
var started_at := 0.0
var lock_move := false
var lock_look := false
var free_mouse := false              # the pointer is loose (the tests): a click answers a form, it does not look around
var paused := false
var player := Player.new()
var fx := CamFx.new()
var colliders: Array = []
var dyn_colliders: Array = []
var move := Vector2.ZERO           # what the keys and the stick ask for: x right, y back
var test_move := Vector2.ZERO      # test runs walk with this
var want_run := false
var forward_held := false

var _look := Vector2.ZERO
var _msg_queue: Array = []
var _msg_until := 0.0
var _msg_gap := 0.0
var _cue_until := 0.0
var _voice_until := 0.0
var _prompt_text := ""
var _prompt_action := Callable()
var _fade_v := 1.0
var _fade_target := 1.0
var _fade_rate := 1.0
var _fade_color := Color.BLACK
## The picture is clean: what grain is left only breaks up banding in the dark. (The stages still say how grainy each
## place was meant to be; this scales them all.)
const GRAIN := 0.10
var _grade := { "exposure": 1.0, "fog": Color(0.5, 0.5, 0.5), "density": 0.004, "tint": Color(1, 1, 1), "bloom": 0.55, "grain": 0.055, "sat": 0.92, "warp": 0.0, "haze": 1.0 }
var _now := { "exposure": 1.0, "density": 0.004, "bloom": 0.55, "grain": 0.055, "sat": 0.92, "warp": 0.0, "haze": 1.0, "fog": Color(0.5, 0.5, 0.5), "tint": Color(1, 1, 1) }
var _mem_at := 0.0
var _shots: Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for k in String(args.get("lite", "")).split(",", false):
		World.lite[k] = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		quality = cfg.get_value("picture", "quality", quality)
		for k in opts:
			opts[k] = cfg.get_value("play", k, opts[k])
	quality = args.get("quality", "low" if args.has("lite") else quality)      # test runs without a graphics card ask for little
	if not QUALITY.has(quality):
		quality = "ultra"
	if args.has("scale"):
		get_viewport().scaling_3d_scale = float(args.scale)

	ui = DreamUI.new()
	add_child(ui)
	ui.enter_pressed.connect(begin)
	ui.again_pressed.connect(dream_again)
	ui.resume_pressed.connect(func() -> void: set_paused(false))
	ui.quit_pressed.connect(func() -> void: get_tree().quit())
	ui.use_pressed.connect(do_use)
	ui.quality_picked.connect(func(q: String) -> void:
		set_quality(q)
		save_options())
	ui.option_changed.connect(func(key: String, value: Variant) -> void:
		opts[key] = value
		apply_options()
		save_options())
	ui.continue_pressed.connect(resume_dream)
	ui.restart_pressed.connect(restart_place)
	ui.show_quality(quality)
	ui.set_options(opts)

	world = World.new()
	world.name = "World"
	add_child(world)
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.06
	cam.far = 5000.0
	cam.cull_mask = World.SEEN
	add_child(cam)
	cam.current = true
	audio = DreamAudio.new()
	add_child(audio)
	folk = Folk.new()
	folk.game = self
	add_child(folk)
	mirror = Mirror.new()
	mirror.game = self
	add_child(mirror)
	signs = Signs.new()
	signs.game = self
	add_child(signs)

	fade(1.0, Color.BLACK, 0)
	await get_tree().process_frame
	await world.load_all(func(f: float) -> void: ui.set_progress(f * 0.9))
	set_quality(quality)
	await signs.build()
	var art := Art.new()
	art.game = self
	add_child(art)
	art.build()
	folk.load_all()
	folk.populate()
	stages = Stages.new(self)
	stages.init()
	apply_options()
	_show_stage_zones(stages.defs.mall)
	set_grade(stages.defs.mall.grade, true)
	_apply_stage_sky(stages.defs.mall)
	fade(0.0, Color.BLACK, 2200)
	var kept := _read_save()
	ui.set_ready("" if kept.is_empty() else ("Dream %d - %s" % [int(kept.get("dream", 1)), ui.PLACES.get(kept.get("stage", ""), "the mall")]))
	mode = "title"
	if args.has("bot"):
		bot = load("res://native/bot.gd").new(self, String(args.bot))
		if args.has("continue"): resume_dream()
		else: begin()
	elif args.has("continue"):
		resume_dream()
	elif args.has("auto") or args.has("stage"):
		begin()
	if args.has("shot"):
		_run_shots()


# ------------------------------------------------------------------------------------------ picture
func set_quality(level: String) -> void:
	quality = level
	var q: Dictionary = QUALITY[level]
	var lite := World.lite
	var vp := get_viewport()
	vp.use_taa = q.taa and not args.has("notaa")
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if vp.use_taa else Viewport.SCREEN_SPACE_AA_FXAA
	RenderingServer.directional_shadow_atlas_set_size(q.shadow, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(q.soft)
	RenderingServer.environment_set_ssao_quality(maxi(q.ssao, 0), q.ssao_half, 0.7, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(maxi(q.ssil, 0), true, 0.6, 4, 50.0, 300.0)
	RenderingServer.environment_set_ssr_half_size(q.ssr_half)
	if q.fog > 0:
		RenderingServer.environment_set_volumetric_fog_volume_size(q.fog, q.fog if q.fog < 128 else 128)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	RenderingServer.environment_glow_set_use_bicubic_upscale(level != "low")
	RenderingServer.sub_surface_scattering_set_quality(q.sss)
	mirror.view.scale = q.mirror
	var e := world.env
	if e != null:
		e.ssao_enabled = q.ssao >= 0 and not lite.has("nossao")
		e.ssil_enabled = q.ssil >= 0 and not lite.has("nossil")
		e.ssr_enabled = q.ssr and not lite.has("nossr")
		e.volumetric_fog_enabled = q.fog > 0 and not lite.has("nofog")


# ----------------------------------------------------------------------------------------- options
func apply_options() -> void:
	audio.volume = opts.volume
	cam.fov = opts.fov


func save_options() -> void:
	if testing():
		return
	var c := ConfigFile.new()
	c.set_value("picture", "quality", quality)
	for k in opts:
		c.set_value("play", k, opts[k])
	c.save(SETTINGS)


## A run made to test something: it leaves the player's own files alone.
func testing() -> bool:
	return not args.has("save") and (args.has("shot") or args.has("auto") or args.has("stage") or args.has("bot") or args.has("lite"))


# -------------------------------------------------------------------------------------- saving the dream
func save_dream(at: String) -> void:
	if testing():
		return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({ "v": 1, "stage": at, "dream": dream, "last": last, "endings": endings.keys(), "seen": seen.keys(),
		"deck": stages.clues.deck, "pattern": stages.clues.pattern, "found": stages.clues.found.keys(), "asleep": _asleep(),
		"memories": [] if at == "mall" else stages.keep_memories() }))


func _read_save() -> Dictionary:
	if testing() or not FileAccess.file_exists(SAVE):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	return d if d is Dictionary and d.has("stage") and d.has("deck") and (d.deck as Array).size() == 7 else {}


## "Continue": back into the dream where it was left.
func resume_dream() -> void:
	var d := _read_save()
	if mode != "title" or d.is_empty():
		return
	dream = int(d.get("dream", 1))
	last = String(d.get("last", ""))
	for e in d.get("endings", []): endings[e] = true
	for k in d.get("seen", []): seen[k] = true
	var c = stages.clues
	c.deck = (d.deck as Array).map(func(v) -> int: return int(v))
	c.pattern = (d.pattern as Array).map(func(v) -> int: return int(v))
	for k in d.get("found", []): c.found[k if k is String else int(k)] = true
	c.redraw()
	stages.recall(d.get("memories", []))
	_before = float(d.get("asleep", 0.0))
	begin(String(d.stage))


var _before := 0.0                  # seconds asleep before this sitting

func _asleep() -> float:
	return _before + ((Time.get_ticks_msec() - started_at) / 1000.0 if started_at > 0.0 else 0.0)


## From the pause box: this place again, from its start.
func restart_place() -> void:
	if mode != "play":
		return
	set_paused(false)
	clear_messages()
	fade(1.0, Color.BLACK, 0)
	go_stage("mall" if stage_name == "ride" else stage_name, { "instant": true, "again": true })
	sync()
	fade(0.0, Color.BLACK, 1200)


# ----------------------------------------------------------------------------------------- messages
## A caption. One that has waited too long to be about what is happening is never shown.
var said := 0            # captions shown so far

func say(text: String, hold := 4.4) -> void:
	_msg_queue.append([text, hold, time])


## A sound that points the way, written down as well (Options: "Write sounds down").
func cue(text: String) -> void:
	if opts.cues:
		ui.cue(text)
		_cue_until = time + 1.6


func say_once(key: String, text: String, hold := 4.4) -> bool:
	if seen.has(key):
		return false
	seen[key] = true
	say(text, hold)
	return true


func clear_messages() -> void:
	_msg_queue.clear()
	ui.caption("")
	_msg_until = 0.0


func _update_messages(t: float) -> void:
	if _msg_until > 0.0 and t > _msg_until:
		ui.caption("")
		_msg_until = 0.0
		_msg_gap = t + 0.5
	if _msg_until == 0.0 and t > _msg_gap and not _msg_queue.is_empty():
		var m: Array = _msg_queue.pop_front()
		if t - m[2] < 7.0:
			ui.caption(m[0])
			said += 1
			_msg_until = t + m[1]
	if _cue_until > 0.0 and t > _cue_until:
		ui.cue("")
		_cue_until = 0.0
	if _voice_until > 0.0 and t > _voice_until:
		ui.voice("")
		_voice_until = 0.0


## Something said out loud by someone in the dream: sits higher, in quotes.
func voice(text: String, hold := 2.6, sound := "", vol := 0.7) -> void:
	ui.voice(text)
	_voice_until = time + hold
	if sound != "":
		audio.play(sound, vol)                     # the teacher's lines are spoken (assets/audio/voice_*.wav)


## A thing you can do: shown as a small button, done with E, Enter or a click.
func prompt(text: String, action := Callable()) -> void:
	if text == _prompt_text:
		_prompt_action = action
		return
	_prompt_text = text
	_prompt_action = action
	ui.prompt(text)


func do_use() -> void:
	if _prompt_action.is_valid() and _prompt_text != "":
		var a := _prompt_action
		prompt("")
		a.call()


## Fades are done in the last shader pass, so they sit under the grain.
func fade(to: float, color := Color.BLACK, ms := 1400.0) -> void:
	_fade_color = color
	_fade_target = to
	_fade_rate = 1e9 if ms <= 0.0 else 1000.0 / ms
	if ms <= 0.0:
		_fade_v = to


func after(seconds: float, what: Callable) -> void:
	get_tree().create_timer(seconds, false).timeout.connect(what)


# ------------------------------------------------------------------------------------ grade and fog
func set_grade(g: Dictionary, instant := false) -> void:
	for k in g:
		var v = g[k]
		if v is Array:
			v = Color(v[0], v[1], v[2])
		_grade[k] = v
	if instant:
		for k in _now:
			_now[k] = _grade[k]


func _update_grade(dt: float) -> void:
	var k := minf(1.0, dt * 1.6)
	for key in ["exposure", "density", "bloom", "grain", "sat", "warp", "haze"]:
		_now[key] += (_grade[key] - _now[key]) * k
	_now.fog = (_now.fog as Color).lerp(_grade.fog, k)
	_now.tint = (_now.tint as Color).lerp(_grade.tint, k)
	_fade_v += signf(_fade_target - _fade_v) * minf(absf(_fade_target - _fade_v), _fade_rate * dt)
	var e := world.env
	var fog: Color = _now.fog
	var dens: float = maxf(_now.density, 0.00002)
	# the tone curve here takes a little more light than the browser version's did for the same exposure
	e.tonemap_exposure = _now.exposure * 0.926
	# far haze: all there by the distance at which the browser version's fog was
	e.fog_light_color = fog.linear_to_srgb()
	e.fog_depth_end = 2.1 / dens
	# near haze: lit by the lamps you walk under
	e.volumetric_fog_density = dens * 0.5 * _now.haze
	e.volumetric_fog_albedo = Color(0.9, 0.9, 0.88)
	e.volumetric_fog_emission = fog.linear_to_srgb()
	e.volumetric_fog_emission_energy = 0.6
	e.glow_intensity = _now.bloom * 0.42
	e.glow_hdr_threshold = 1.1 / maxf(_now.exposure, 0.05)
	if World.lite.has("clay"):
		# a measuring picture: light in, light out, nothing in between
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		e.tonemap_exposure = float(args.get("ev", "1.0"))
		e.glow_enabled = false
		e.fog_enabled = false
		_now.grain = 0.0
		_now.sat = 1.0
		_now.warp = 0.0
		_now.tint = Color.WHITE
		ui.post.set_shader_parameter("vignette", 0.0)
		ui.post.set_shader_parameter("lift", Vector3.ZERO)
		ui.post.set_shader_parameter("ca", 0.0)
		ui.post.set_shader_parameter("distort", 0.0)
	mirror.sync_env(e)
	var p := ui.post
	var tint: Color = _now.tint
	p.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	p.set_shader_parameter("sat", _now.sat)
	p.set_shader_parameter("grain", _now.grain * GRAIN)
	p.set_shader_parameter("warp", _now.warp)
	p.set_shader_parameter("fade", Color(_fade_color.r, _fade_color.g, _fade_color.b, _fade_v))
	p.set_shader_parameter("time", time)


# --------------------------------------------------------------------------------------- collisions
func show_zones(names: Array, solid: Array = []) -> void:
	world.show_zones(names)
	colliders.clear()
	for n in names:
		if not world.zones.has(n):
			continue
		var z: World.Zone = world.zones[n]
		if z.def.kind == "static" and (solid.is_empty() or solid.has(n)):
			for c in z.def.colliders:
				colliders.append(c)


func add_colliders(list: Array, ox := 0.0, oz := 0.0) -> void:
	for c in list:
		colliders.append([c[0] + ox, c[1] + oz, c[2] + ox, c[3] + oz])


## Keep a circle out of every box: twice over, so a corner between two boxes holds.
func collide(p: Player, r: float) -> void:
	for pass_i in 2:
		for boxes in [colliders, dyn_colliders]:
			for c in boxes:
				if p.x < c[0] - r or p.x > c[2] + r or p.z < c[1] - r or p.z > c[3] + r:
					continue
				var nx := clampf(p.x, c[0], c[2])
				var nz := clampf(p.z, c[1], c[3])
				var dx := p.x - nx
				var dz := p.z - nz
				var d2 := dx * dx + dz * dz
				if d2 >= r * r:
					continue
				if d2 > 1e-9:
					var d := sqrt(d2)
					p.x = nx + dx / d * r
					p.z = nz + dz / d * r
				else:
					# the centre is inside the box: out through the nearest side
					var l: float = p.x - c[0]
					var rr: float = c[2] - p.x
					var tt: float = p.z - c[1]
					var b: float = c[3] - p.z
					var m := minf(minf(l, rr), minf(tt, b))
					if m == l: p.x = c[0] - r
					elif m == rr: p.x = c[2] + r
					elif m == tt: p.z = c[1] - r
					else: p.z = c[3] + r


static func in_rect(r: Array, x: float, z: float, pad := 0.0) -> bool:
	return x > r[0] - pad and x < r[2] + pad and z > r[1] - pad and z < r[3] + pad


# -------------------------------------------------------------------------------------------- input
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and mode == "play" and not paused and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look += ev.relative
	elif ev is InputEventMouseButton and ev.pressed and mode == "play" and not paused:
		if free_mouse:
			pass
		elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			do_use()
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		if mode == "play" and not paused and stages.tests.key(ev.physical_keycode):
			return
		match ev.physical_keycode:
			KEY_ESCAPE:
				if ui.options_open():
					ui.show_options(false)
				elif mode == "play":
					set_paused(not paused)
			KEY_E, KEY_ENTER, KEY_KP_ENTER:
				if mode == "play" and not paused:
					do_use()
			KEY_F11:
				var w := get_window()
				w.mode = Window.MODE_WINDOWED if w.mode != Window.MODE_WINDOWED else Window.MODE_EXCLUSIVE_FULLSCREEN
	elif ev is InputEventJoypadButton and ev.pressed:
		if mode == "play" and not paused and stages.tests.pad(ev.button_index):
			pass
		elif ev.button_index == JOY_BUTTON_A and mode == "play" and not paused:
			do_use()
		elif ev.button_index == JOY_BUTTON_START and mode == "play":
			set_paused(not paused)


func set_paused(on: bool) -> void:
	if mode != "play":
		return
	paused = on
	ui.show_options(false)
	ui.show_pause(on)
	get_tree().paused = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on or free_mouse else Input.MOUSE_MODE_CAPTURED
	audio.hush(on)


## Let the pointer loose to answer a form, or take it back to look around with.
func set_free_mouse(on: bool) -> void:
	free_mouse = on
	if mode == "play" and not paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and mode == "play" and not paused and not args.has("shot"):
		set_paused(true)


func _read_input(dt: float) -> void:
	var k := func(code: Key) -> float: return 1.0 if Input.is_physical_key_pressed(code) else 0.0
	var mx: float = k.call(KEY_D) - k.call(KEY_A) + Input.get_joy_axis(0, JOY_AXIS_LEFT_X) * (1.0 if absf(Input.get_joy_axis(0, JOY_AXIS_LEFT_X)) > 0.18 else 0.0)
	var mz: float = maxf(k.call(KEY_S), k.call(KEY_DOWN)) - maxf(k.call(KEY_W), k.call(KEY_UP)) + Input.get_joy_axis(0, JOY_AXIS_LEFT_Y) * (1.0 if absf(Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)) > 0.18 else 0.0)
	move = Vector2(mx, mz) + test_move
	if move.length() > 1.0:
		move = move.normalized()
	forward_held = mz < -0.3
	want_run = Input.is_physical_key_pressed(KEY_SHIFT) or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.4 or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_STICK)
	if not lock_look:
		var sens: float = 0.0022 * opts.mouse
		var up := -1.0 if opts.invert else 1.0
		player.yaw -= _look.x * sens
		player.pitch -= _look.y * sens * up
		var turn: float = maxf(k.call(KEY_LEFT), k.call(KEY_Q)) - k.call(KEY_RIGHT)
		var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
		var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		if absf(rx) > 0.15: turn -= rx * 1.3
		if absf(ry) > 0.15: player.pitch -= ry * 1.7 * dt * up
		player.yaw += turn * 1.9 * dt
		player.pitch = clampf(player.pitch, -1.35, 1.35)
	_look = Vector2.ZERO


# ------------------------------------------------------------------------------------------- player
func _update_player(dt: float, t: float) -> float:
	_read_input(dt)
	var moved := 0.0
	if not lock_move:
		var speed := (5.4 if want_run else 3.1) * player.speed_k
		var s := sin(player.yaw)
		var c := cos(player.yaw)
		var tx := (move.x * c + move.y * s) * speed
		var tz := (-move.x * s + move.y * c) * speed
		var k := 1.0 - exp(-dt * 10.0)
		player.vx += (tx - player.vx) * k
		player.vz += (tz - player.vz) * k
		var ox := player.x
		var oz := player.z
		var steps := maxi(1, ceili(dt / 0.02))          # small steps, so a slow frame cannot skip through a wall
		for i in steps:
			player.x += player.vx * dt / steps
			player.z += player.vz * dt / steps
			collide(player, player.r)
		moved = Vector2(player.x - ox, player.z - oz).length()
		player.stride += moved
		if player.stride > (1.05 if want_run else 0.78):
			player.stride = 0.0
			audio.step(player.surface)
		player.bob += moved * 2.0
	else:
		player.vx = 0.0
		player.vz = 0.0
	sync(t)
	return moved


## Put the camera where the player is (stages that carry the player call this again after moving them).
func sync(t := -1.0) -> void:
	if t < 0.0:
		t = time
	var sh := (sin(t * 47.0) + sin(t * 31.7)) * 0.5 * fx.shake if fx.shake != 0.0 else 0.0
	cam.position = Vector3(player.x, player.y + player.eye + sin(player.bob * 2.0) * 0.03 + fx.lift + sh * 0.02, player.z)
	cam.rotation = Vector3(player.pitch + sh * 0.004, player.yaw, fx.roll)


# ------------------------------------------------------------------------------------------- stages
func go_stage(sname: String, o := {}) -> void:
	if not stage.is_empty() and stage.has("exit"):
		stage.exit.call()
	prompt("")
	_msg_queue.clear()                  # what was still waiting to be said was about the last place
	_msg_until = minf(_msg_until, time + 1.0)
	dyn_colliders.clear()
	lock_move = false
	lock_look = false
	if free_mouse:
		set_free_mouse(false)
	fx.roll = 0.0
	fx.lift = 0.0
	fx.shake = 0.0
	player.speed_k = 1.0
	stage_name = sname
	stage = stages.defs[sname]
	_show_stage_zones(stage)
	_apply_stage_sky(stage)
	if stage.has("grade"):
		set_grade(stage.grade, o.get("instant", false))
	player.y = stage.get("floor_y", 0.0)
	player.surface = stage.get("surface", "tile")
	if stage.has("enter"):
		stage.enter.call(o)
	stages.entered(sname)
	if sname in SAVED and mode == "play" and not o.has("again") and not o.has("wake"):
		save_dream(sname)


func _show_stage_zones(st: Dictionary) -> void:
	show_zones(st.get("zones", []), st.get("solid", []))


func _apply_stage_sky(st: Dictionary) -> void:
	var outdoors: bool = st.get("shadows", false)
	world.sun.visible = outdoors or st.get("mirror", "") == "sea"
	world.set_sky_gain(1.25 * st.get("sky_gain", 1.0))
	# indoors the sky lights nothing: the room's own probe is all the light there is on what moves
	world.env.ambient_light_energy = 1.0 if world.sun.visible else 0.0
	world.env.ambient_light_sky_contribution = 1.0 if world.sun.visible else 0.0
	world.env.ambient_light_color = Color.BLACK
	world.env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if world.sun.visible else Environment.REFLECTION_SOURCE_DISABLED
	world.env.background_energy_multiplier = 1.0 if st.get("sky", false) else 0.0
	mirror.set_plane(world.data.shore.sea.level if st.get("mirror", "") == "sea" else null)
	set_grade({ "haze": st.get("haze", 1.0) })


func begin(from := "") -> void:
	if mode != "title":
		return
	if from == "":                      # from the start (a dream left part way is let go)
		dream = 1
		last = ""
		for e in _read_save().get("endings", []): endings[e] = true
		if args.has("dream"): dream = int(args.dream)
		if args.has("last"): last = String(args.last)
	audio.start()
	ui.show_title(false)
	fade(1.0, Color.BLACK, 0)
	mode = "play"
	started_at = Time.get_ticks_msec()
	if not args.has("shot"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var first: String = args.get("stage", from if from != "" else "mall")
	var o := { "instant": true }
	for k in args:
		if String(k).begins_with("o."):
			o[String(k).substr(2)] = args[k]
	go_stage(first if stages.defs.has(first) else "mall", o)
	sync()
	after(0.06, func() -> void: fade(0.0, Color.BLACK, 2600))


func dream_again() -> void:
	ui.show_end(false)
	clear_messages()
	seen.clear()
	stages.reset()
	mode = "play"
	_before = 0.0
	started_at = Time.get_ticks_msec()
	audio.start()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	go_stage("mall", { "instant": true })
	fade(0.0, Color.BLACK, 2600)


## However it ended, there is another one after it, and it knows how this one went.
func end_dream(how := "fail") -> void:
	if mode != "play":
		return
	mode = "end"
	var mins := maxi(1, roundi(_asleep() / 60.0))
	var marks: String = stages.tests.result_line() if how != "refuse" and how != "watch" else ""
	if bot != null: bot.finish(how)
	last = how
	endings[how] = true
	print("the dream ended: ", how, "  ", marks)
	dream += 1
	stages.clues.deal()
	var was := seen
	seen = {}
	_before = 0.0
	started_at = Time.get_ticks_msec()
	save_dream("mall")
	seen = was
	ui.show_end(true, how, "%d minute%s asleep%s\nEndings: %d of %d" % [mins, "" if mins == 1 else "s", "" if marks == "" else " · " + marks, endings.size(), ENDINGS])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	audio.fade_out()


# --------------------------------------------------------------------------------------------- loop
func _process(delta: float) -> void:
	if mode == "load" or paused:
		return
	var dt := minf(0.1, delta)
	time += dt
	var t := time
	RenderingServer.global_shader_parameter_set("dream_time", t)
	_update_messages(t)
	if bot != null and mode == "play":
		bot.tick(dt)
	if mode == "play" and not stage.is_empty():
		var moved := _update_player(dt, t)
		dyn_colliders.clear()
		folk.update(dt, t, true)
		if stage.has("update"):
			stage.update.call(dt, t, moved)
		stages.clues.update(dt)
		if moved > 0.01 and t > _mem_at and _fade_v < 0.2:
			_mem_at = t + 1.0
			stages.remember()
	else:
		folk.update(dt, t, false)
		if mode == "title":
			var sp: Array = world.data.mall.spawn
			cam.position = Vector3(sp[0] + 3.0 + sin(t * 0.07) * 3.0, 1.62, sp[2] + 1.0)
			cam.rotation = Vector3(0.02, sp[3] + sin(t * 0.11) * 0.25, 0.0)
	stages.always(dt, t)
	signs.update(dt)
	# the screens in the arcade never settle
	for i in world.screens.size():
		var m := world.screens[i]
		var f := 0.75 + 0.35 * sin(t * (2.1 + i * 0.7) + i * 2.0) * sin(t * 0.37 + i)
		m.set_shader_parameter("gain", f)
	_update_grade(dt)
	mirror.update()


# ---------------------------------------------------------------------------------- test screenshots
## --shot=path.png [--stage=name --o.key=value --go=x,z,yaw[,pitch] --wait=seconds --frames=n --ui]
## A grey card on the floor and a grey ball above it, lit like a person would be: for checking the lamps against the bake.
func _test_card(at: Array) -> void:
	for c in get_tree().get_nodes_in_group("test_card"):
		c.queue_free()
	var mat := world.live_material("test_card", World.CLAY, 0.0, 1.0)
	var quad := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.0, 1.0)
	quad.mesh = pm
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.3
	sm.height = 0.6
	ball.mesh = sm
	var i := 0
	for n in [quad, ball]:
		n.material_override = mat
		n.layers = World.L_DYN
		n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_to_group("test_card")
		world.add_child(n)
		n.global_position = Vector3(at[0], float(at[1]) + (0.02 if i == 0 else 1.3), at[2])
		i += 1
	ball.global_position += Vector3(0.9, 0.0, 0.0)
	var mirror_ball := MeshInstance3D.new()
	mirror_ball.mesh = sm
	mirror_ball.material_override = world.live_material("test_mirror", Color.WHITE, 1.0, 0.0)
	mirror_ball.layers = World.L_DYN
	mirror_ball.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mirror_ball.add_to_group("test_card")
	world.add_child(mirror_ball)
	mirror_ball.global_position = Vector3(at[0] - 0.9, float(at[1]) + 1.3, at[2])


func _run_shots() -> void:
	var t0 := Time.get_ticks_msec()
	var path: String = args.shot
	var wait := float(args.get("wait", "0.5"))
	var steps: Array = []
	if args.has("steps"):
		steps = JSON.parse_string(FileAccess.get_file_as_string(args.steps))
	else:
		steps = [{ "name": "", "go": args.get("go", ""), "wait": wait }]
	await get_tree().process_frame
	for st in steps:
		if st.has("stage"):
			go_stage(st.stage, st.get("o", {}).merged({ "instant": true }))
			sync()
			if not st.get("fade", false):
				fade(0.0, Color.BLACK, 0)          # a picture of the place, not of the way in
		if st.has("call"):
			stages.debug(st.call)
		if st.has("card"):
			if st.card == null:
				for c in get_tree().get_nodes_in_group("test_card"):
					c.queue_free()
			else:
				_test_card(st.card)
		match st.get("ui", ""):
			"options": ui.show_options(true)
			"options_off": ui.show_options(false)
			"pause": set_paused(true)
			"resume": set_paused(false)
			"end": end_dream(st.get("how", "fail"))
			"again": dream_again()
		var go: String = st.get("go", "")
		if go != "":
			var g := go.split(",")
			player.x = float(g[0])
			player.z = float(g[1])
			if g.size() > 2: player.yaw = float(g[2])
			if g.size() > 3: player.pitch = float(g[3])
			if g.size() > 4: player.y = float(g[4])
		if st.has("grade"):
			set_grade(st.grade, true)
		var wk: Array = st.get("walk", [0, 0])
		test_move = Vector2(wk[0], wk[1])
		var until := time + float(st.get("wait", wait))
		var n := 0
		# nothing is drawn while it waits: without a graphics card that is nearly all of the time a picture takes.
		# then a few frames are, for the probes and anything seen by a second camera to catch up
		RenderingServer.render_loop_enabled = args.has("draw")
		while time < until and not paused and mode != st.get("until", ""):
			await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		while n < int(st.get("frames", args.get("frames", "8"))):
			await get_tree().process_frame
			n += 1
		await RenderingServer.frame_post_draw
		var out := path if st.get("name", "") == "" else path.replace(".png", "_%s.png" % st.name)
		get_viewport().get_texture().get_image().save_png(out)
		print("shot ", out, " at ", Time.get_ticks_msec() - t0, " ms  player ", [player.x, player.y, player.z, player.yaw], " stage ", stage_name,
			"  sky light ", world.env.ambient_light_energy, " sun ", world.sun.visible)
	if args.has("orphans"):
		Node.print_orphan_nodes()
	get_tree().quit()
