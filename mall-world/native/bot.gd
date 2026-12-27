extends RefCounted
## Plays the whole game by itself, for testing: --bot=pass, fail, refuse or watch (watch plays a second dream).
## It uses only what a player has: it walks (main.gd, test_move), looks, and presses the button when there is one.
## Run it without a window:  godot --headless --fixed-fps 30 --path . -- --bot=pass
## --until=<stage> stops there; --save keeps the dream as a player's would be; --continue goes on from the one that was kept.

var g
var how := "pass"
var was := ""
var t := 0.0
var total := 0.0
var step := 0
var used := 0.0
var stuck := 0.0
var at := Vector2.ZERO
var side := 1.0
var times: Array = []


func _init(game, want: String) -> void:
	g = game
	how = want
	if how == "watch": g.args["dream"] = "2"
	Engine.print_error_messages = true
	print("bot: playing for the ending '%s'" % how)


func say(what: String) -> void:
	print("bot %6.1f  %-7s %s" % [total, g.stage_name, what])


## Walk towards a point; true when within `near` of it. Sidesteps when something is in the way.
func to(x: float, z: float, near := 0.6, run := false) -> bool:
	var p = g.player
	var dx: float = x - p.x
	var dz: float = z - p.z
	var d := sqrt(dx * dx + dz * dz)
	if d < near:
		g.test_move = Vector2.ZERO
		return true
	var want := atan2(-dx, -dz)
	p.yaw += angle_difference(p.yaw, want) * 0.25
	p.pitch *= 0.8
	g.test_move = Vector2(0, -1) if stuck < 0.5 else Vector2(side, -0.35)
	if run: g.test_move *= 1.0
	return false


func use(like: String) -> bool:
	if String(g._prompt_text).contains(like):
		say("button: " + g._prompt_text)
		g.do_use()
		return true
	return false


func path(pts: Array) -> bool:
	if step < pts.size() and to(pts[step][0], pts[step][1], pts[step][2] if pts[step].size() > 2 else 0.8): step += 1
	return step >= pts.size()


func tick(dt: float) -> void:
	var p = g.player
	var st = g.stages
	total += dt
	t += dt
	if g.stage_name != was:
		if was != "": times.append([was, t])
		say("arrived (left %s after %.0f s)" % [was, t])
		was = g.stage_name
		t = 0.0
		step = 0
		stuck = 0.0
		g.test_move = Vector2.ZERO
		if g.args.get("until", "") == was:
			print("bot: stopping at %s; clues %s, deck %s, dream %d, %d memories, %.0f s asleep" % [was, g.stages.clues.found.keys(), g.stages.clues.deck, g.dream, g.stages.memories.size(), g._asleep()])
			g.get_tree().quit(0)
			return
	# standing against something: go round it
	var here := Vector2(p.x, p.z)
	if g.test_move != Vector2.ZERO and not g.lock_move and here.distance_to(at) < 0.012 * dt * 30.0: stuck += dt
	else: stuck = maxf(0.0, stuck - dt * 0.7)
	if stuck > 1.6:
		stuck = 0.6
		side = -side
	at = here
	if t > 420.0:
		say("STUCK at %.1f %.1f, step %d, prompt '%s'" % [p.x, p.z, step, g._prompt_text])
		g.get_tree().quit(1)
		return
	match g.stage_name:
		"mall":
			if not g.seen.has("family"):
				if path([[-4.0, 3.0], [-3.5, -10.0], [-2.6, -18.0], [-4.2, -25.0]]): to(-4.5, -28.5, 2.4)
			else:
				if step < 10: step = 10
				if step == 10 and to(-2.7, -22.0): step = 11
				elif step == 11 and to(-3.0, -8.0): step = 12
				elif step == 12 and to(-3.6, 3.0): step = 13
				elif step == 13 and to(st.lift_x, st.lift_z - 3.0, 0.4): step = 14
				elif step == 14 and st.lift_open > 0.9: to(st.lift_x, st.lift_z + 0.1, 0.3)
				if use("button"): pass
		"ride":
			g.test_move = Vector2.ZERO
		"hall":
			if st.H.has("ride"): g.test_move = Vector2(0, -1)
			elif st.lift_open > 0.8 or p.z < st.hall_cap_z - 1.0:
				# down the middle, a little to one side of the benches; at the escalator, dead centre
				var ez: float = st.esc_z if st.hall_k < (1 << 30) else -1e9
				if p.z - ez < 9.0: to(st.hall_x, ez - 1.2, 0.1)
				elif p.z > st.hall_cap_z - 1.0: to(st.hall_x, st.hall_cap_z - 2.0, 0.4)
				else: to(st.hall_x + 1.5, p.z - 4.0)
		"upper":
			var u: Dictionary = g.world.data.upper
			var bd: Dictionary = u.hall.bath_door
			if p.z > u.dept.rect[1] and p.z > u.dept.back.hinge[1] - 0.2 and step < 20:
				if p.z > u.dept.rect[3] - 1.0: to(0.0, u.dept.rect[3] - 2.0, 0.3)
				elif step < 3: path([[0.0, u.dept.rect[3] - 4.0], [0.6, (u.dept.rect[1] + u.dept.rect[3]) * 0.5], [u.dept.back.hinge[0] + 0.55, u.dept.back.hinge[1] + 1.4, 0.5]])
				elif use("back"): used = t
				elif t > used + 1.5: to(u.dept.back.hinge[0] + 0.55, u.dept.back.hinge[1] - 1.0, 0.3)
			else:
				if step < 20: step = 20
				var hz: float = (u.hall.rect[1] + u.hall.rect[3]) * 0.5
				if how == "watch" and step == 20:
					if to(-16.5, hz, 0.4): use("go in")
				elif st.doors.bath.want == 0.0:
					if to(bd.p[0] + 1.2, bd.p[2], 0.5): use("open the door")
				elif step == 20:
					if to(bd.p[0] - 3.0, bd.p[2], 0.6): step = 21
				else: to(bd.p[0] - 9.0, bd.p[2], 0.6)
		"bath": _bath(dt)
		"hosp":
			var hp: Dictionary = st.HP
			if p.z > 137.0: to(-300.0, 134.0, 0.5)
			elif hp.step == "ticket":
				if to(-298.2, 131.5, 0.5): use("ticket")
			elif hp.step == "gate":
				# up the middle, then across to the gate with the right mark on it
				var gz: float = st.GATES[hp.gate]
				if p.x < -296.0 and absf(p.z - gz - 3.4) > 0.8: to(-299.5, gz + 3.4, 0.6)
				elif p.x < -285.0: to(-284.4, gz + 3.4, 0.5)
				elif to(-283.9, gz + 1.5, 0.5): use("show")
			else:
				if p.x > -290.0 and p.z > 90.0 and step < 1:
					if to(-289.0, clampf(p.z, 104.0, 107.0) if p.z > 104.0 else 92.6, 1.0): step = 1
				elif step == 1:
					if to(-299.8, clampf(p.z, 88.0, 106.0), 0.7): step = 2
				elif to(-300.0, 85.6, 0.4): use("open")
		"beach":
			match st.tro.state:
				"away":
					if not st.BE.now and to(5.0, 612.6, 0.8): use("bell")
				"arriving": to(st.tro.x, 613.6, 1.0)
				"stopped":
					if to(st.tro.x, st.tro.z + 2.0, 0.6): use("get on")
				"riding", "boarding": g.test_move = Vector2.ZERO
				_: to(49.0, 555.0, 0.4)
		"school":
			if st.SC.get("wake", false): to(48.5, 555.0, 0.4)
			elif to(31.1, 555.2, 0.5): use("go in")
		"office": _office()
		"watch":
			if st.watch.sat < 0.0 and to(st.watch.AT.x, st.watch.AT.z + 0.5, 0.35): use("sit")


## Follow the tone, from the side the doors are on: along a cross corridor to the right row, then along the row.
func _bath(_dt: float) -> void:
	var p = g.player
	var b = g.stages.bath
	if b.dark > 0.0:
		g.test_move = Vector2.ZERO
		return
	if b.portal_at != null:
		to(b.portal_at.x, b.portal_at.y - 1.0, 0.1)
		return
	var row: float = b.target_at.z + b.A             # the aisle the right door is on
	var dx: float = b.target_at.x - p.x
	if absf(p.z - row) > 0.7:
		var cross: float = b.b_x(roundi((p.x - b.ax) / b.px)) - 3.9
		if absf(p.x - cross) > 0.35: to(cross, p.z, 0.2)
		else: to(cross, row, 0.3)
	elif absf(dx) > 0.25: to(b.target_at.x, row, 0.2)
	elif to(b.target_at.x, b.target_at.z + 0.75, 0.3):
		p.yaw += angle_difference(p.yaw, 0.0) * 0.3
		if b.opened == "" and use("try"): pass
		elif b.opened != "": use("flush")


func _office() -> void:
	var tests = g.stages.tests
	if tests.phase == "wait":
		if to(tests.seat.x + 0.0, tests.seat.z + 0.7, 0.5) or t > 12.0: use("sit")
		return
	if not tests.auto and tests.phase != "loop":
		tests.auto = true
		tests.auto_how = how if how in ["fail", "refuse"] else "pass"
		say("the tests begin")
	if tests.phase == "leave":
		g.test_move = Vector2.ZERO


func finish(ended: String) -> void:
	for q in times: print("bot         %-7s %5.0f s" % q)
	print("bot: %d captions" % g.said)
	print("bot: ended '%s' after %.1f minutes, %d of 7 clues noticed%s, %d pictures kept%s" % [ended, total / 60.0, g.stages.clues.found.keys().filter(func(k) -> bool: return k is int).size(),
		" and the lights" if g.stages.clues.found.has("lights") else "", g.stages.memories.size(), "" if ended == how else "   (WANTED %s)" % how])
	g.get_tree().quit(0 if ended == how else 1)
