extends SceneTree
## Independent regression checks. Run with a rendering device, or pass
## -- wind-only to check the atmosphere on a headless machine.

const SIZE := Vector2i(65, 17) # Partial workgroups along both axes.
const CELL := Vector2(0.04, 0.025)
const CENTRE := (8 * SIZE.x + 32) * 4
const DT := 0.001
var _solver := ShallowWater.new()
var _failures := 0


func _initialize() -> void:
	_wind()
	_sample()
	_curl()
	if not OS.get_cmdline_user_args().has("wind-only"):
		var shader := load("res://addons/regatta_water/shallow_water.glsl") as RDShaderFile
		if not _solver.start(SIZE.x, SIZE.y, shader, Vector2i(2, 1)):
			push_error("A rendering device is required for the water checks")
			quit(2)
			return
		_water()
		_wave()
		_shear_layer()
		_wash()
		_solver.stop()
		_expect(_solver.start(SIZE.x, SIZE.y, shader), "restart after release")
		_solver.stop()
		_solver.stop()
	print("Failures: ", _failures)
	quit(1 if _failures else 0)


func _expect(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL ", label)
	else:
		print("PASS ", label)


func _wind() -> void:
	var wind := RegattaWind.new()
	wind.gustiness = 0.0
	wind.gust(Vector3.ZERO, Vector3.RIGHT * 5.0, 4.0)
	wind.advance(1.0)
	var early := wind.overhead(Vector3.LEFT * 5.0).x
	_expect(early > wind.overhead(Vector3.ZERO).x and is_equal_approx(early, 5.0), "front travels downwind")
	wind.advance(1.0)
	_expect(is_equal_approx(wind.overhead(Vector3.ZERO).x, early), "gust timing")
	wind.advance(2.0)
	_expect(wind.overhead(Vector3.ZERO).is_zero_approx(), "gust expires")
	_expect(is_equal_approx(RegattaWind.height_factor(2.0, 0.002), 1.0)
			and RegattaWind.height_factor(0.0, 0.002) == 0.0, "log profile")
	var lee := RegattaWind.shelter_factor(5.0, 0.1, 0.04, 0.15, 7.0, 0.25)
	_expect(lee < 0.3 and RegattaWind.shelter_factor(5.0, 1.2, 0.04, 0.15, 7.0, 0.25) == 1.0, "wall shelter")
	var other := RegattaWind.new()
	wind.gustiness = other.gustiness
	other.advance(4.0)
	wind.steady = Vector3.RIGHT
	other.steady = wind.steady
	for i: int in 120:
		wind.overhead(Vector3(i, 0, i))
		wind.advance(1.0 / 120.0)
		other.advance(1.0 / 120.0)
	_expect(wind.overhead(Vector3.ZERO) == other.overhead(Vector3.ZERO), "query-independent advection")


func _sample() -> void:
	var query := RegattaSample.new()
	var bed := _grid()
	var state := _grid(0.04)
	state[1] = 0.04
	state[4] = 0.08
	state[5] = 0.16
	query.read(state, bed, SIZE, CELL, Vector2(CELL.x, CELL.y * 0.5))
	_expect(is_equal_approx(query.depth, 0.06) and is_equal_approx(query.current.x, 1.5)
			and is_equal_approx(query.gradient.x, 1.0), "depth, velocity and slope at a face")
	bed[4] = 0.12
	state[4] = 0.0
	query.read(state, bed, SIZE, CELL, Vector2(CELL.x * 0.6, CELL.y * 0.5))
	_expect(is_equal_approx(query.surface_y, 0.04) and is_equal_approx(query.current.x, 1.0),
			"dry bank does not lift the surface")
	query.read(state, bed, SIZE, CELL, Vector2(CELL.x * 1.5, CELL.y * 0.5))
	_expect(query.depth == 0.0 and query.current == Vector2.ZERO, "dry sample clears previous velocity")


func _curl() -> void:
	var query := RegattaSample.new()
	var state := _grid(0.04)
	# Solid rotation at 2 radians per second on rectangular cells.
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			var i := (y * SIZE.x + x) * 4
			state[i + 1] = -2.0 * y * CELL.y * state[i]
			state[i + 2] = 2.0 * x * CELL.x * state[i]
	query.read(state, _grid(), SIZE, CELL, Vector2(0.25, 0.11))
	_expect(is_equal_approx(query.vorticity, 4.0), "solid rotation curl")
	var noise := FastNoiseLite.new()
	noise.frequency = 1.0
	var x_step := Vector3(0.16, 0, 0)
	var y_step := Vector3(0, 0.16, 0)
	var peak := 0.0
	var divergence := 0.0
	for i: int in 30:
		var pos := Vector3(i * 0.13, i * 0.24, 1.7)
		var du := RegattaSample.eddy(noise, pos + x_step).x - RegattaSample.eddy(noise, pos - x_step).x
		var dv := RegattaSample.eddy(noise, pos + y_step).y - RegattaSample.eddy(noise, pos - y_step).y
		peak = maxf(peak, absf(du))
		divergence = maxf(divergence, absf(du / 1.6 + dv))
	_expect(peak > 0.01 and divergence < 1e-5, "eddy stencil has zero discrete divergence")


func _grid(depth := 0.0) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.resize(SIZE.x * SIZE.y * 4)
	for i: int in range(0, data.size(), 4):
		data[i] = depth
	return data


func _run(state: PackedFloat32Array, params: PackedFloat32Array, steps: int) -> PackedFloat32Array:
	_solver.set_water(state)
	var result := _solver.step(params, steps).to_float32_array()
	if result.size() != state.size():
		_expect(false, "readback size")
		return state
	for i: int in range(0, result.size(), 4):
		var cell := Vector4(result[i], result[i + 1], result[i + 2], result[i + 3])
		if not cell.is_finite() or cell.x < 0.0 or cell.w < 0.0 or cell.w > 1.0:
			_expect(false, "invalid cell %d: %s" % [i, cell])
			break
	return result


func _sum(state: PackedFloat32Array) -> float:
	var total := 0.0
	for i: int in range(0, state.size(), 4):
		total += state[i]
	return total


func _water() -> void:
	var params := ShallowWater.parameters(CELL, DT)
	var bed := _grid()
	var state := _grid()
	for i: int in range(0, bed.size(), 4):
		bed[i] = 0.012 * sin(i * 0.07) + (0.1 if i % 28 == 0 else 0.0)
		state[i] = maxf(0.04 - bed[i], 0.0)
	_solver.set_maps(bed, _grid())
	var lake := _run(state, params, 400)
	var drift := 0.0
	for i: int in lake.size():
		drift = maxf(drift, absf(lake[i] - state[i]))
	_expect(drift < 1e-6, "lake at rest with dry islands, max change %.9f" % drift)

	_solver.set_maps(_grid(), _grid())
	state = _grid(0.00001)
	var film := _run(state, params, 10)
	_expect(absf(_sum(film) - _sum(state)) < 1e-8, "thin film retained")
	for i: int in range(0, state.size(), 4):
		state[i] = 0.075 if (i >> 2) % SIZE.x < 24 else 0.0
	var dam := _run(state, params, 800)
	var loss := absf(_sum(dam) / _sum(state) - 1.0)
	_expect(loss < 1e-5 and dam[CENTRE] > 0.001, "dam break, relative mass error %.9f" % loss)

	state = _grid(0.04)
	_solver.set_air(PackedFloat32Array([8, 0, 1, 0, -8, 0, 1, 0]))
	params[ShallowWater.OPTIONS + 1] = 1.0
	var response := _run(state, params, 50)
	_expect(response[CENTRE - 96 + 1] > 0.0 and response[CENTRE + 96 + 1] < 0.0, "opposing wind stresses")
	params[ShallowWater.OPTIONS + 1] = 0.0
	params[ShallowWater.WIND] = 2.0
	for i: int in range(1, state.size(), 4):
		state[i] = 0.08
	var matched := _run(state, params, 5)
	_expect(absf(matched[CENTRE + 1] - state[CENTRE + 1]) < 1e-8, "co-moving wind and water")
	params[ShallowWater.WIND] = -8.0
	var opposed := _run(state, params, 5)
	_expect(opposed[CENTRE + 1] < matched[CENTRE + 1], "headwind slows current")

	params = ShallowWater.parameters(CELL, DT)
	params[ShallowWater.WIND + 2] = 1.0
	params[ShallowWater.PADDLE_BOX + 2] = 3.0
	params[ShallowWater.PADDLE_BOX + 3] = 1.0
	var patch := Vector4(32.5 * CELL.x, 8.5 * CELL.y, 0.12, 0.08)
	for k: int in 4:
		params[ShallowWater.PADDLE_PLACE + k] = patch[k]
	params[ShallowWater.PADDLE_PUSH + 3] = 0.005
	state = _grid(0.04)
	var hull := _run(state, params, 150)
	_expect(hull[CENTRE] < 0.038 and absf(_sum(hull) / _sum(state) - 1.0) < 1e-5, "hull pressure displaces water and conserves mass")
	var aux := _grid()
	for i: int in range(2, aux.size(), 4):
		aux[i] = 1.5
	_solver.set_maps(_grid(), aux)
	var drained := _run(state, ShallowWater.parameters(CELL, DT), 200)
	_expect(absf(_sum(drained) / _sum(state) - exp(-1.5 * DT * 200.0)) < 1e-5, "exponential drainage")


## A small Gaussian surface perturbation and matching discharge make a
## right-going wave. Measure its centroid before it reaches the far wall.
func _wave() -> void:
	const H := 0.04
	const PULSE := 0.0004
	const START := 0.7
	const WIDTH := 0.105
	const STEPS := 1200
	var c := sqrt(9.81 * H)
	var state := _grid(H)
	for i: int in range(0, state.size(), 4):
		var x := ((i >> 2) % SIZE.x + 0.5) * CELL.x
		var excess := PULSE * exp(-0.5 * pow((x - START) / WIDTH, 2))
		state[i] += excess
		state[i + 1] = c * excess
	_solver.set_maps(_grid(), _grid())
	var params := ShallowWater.parameters(CELL, DT)
	params[ShallowWater.WIND + 3] = 0.0
	var wave := _run(state, params, STEPS)
	params[ShallowWater.OPTIONS + 2] = 0.0
	var reference := _run(state, params, STEPS)
	var mass := 0.0
	var moment := 0.0
	var crest := 0.0
	var original := 0.0
	for x: int in SIZE.x:
		var i := (8 * SIZE.x + x) * 4
		var excess := maxf(0.0, wave[i] - H)
		crest = maxf(crest, excess)
		original = maxf(original, reference[i] - H)
		mass += excess
		moment += excess * (x + 0.5) * CELL.x
	var speed := (moment / maxf(1e-12, mass) - START) / (STEPS * DT)
	_expect(absf(speed - c) < c * 0.04, "wave speed %.4f m/s, expected %.4f" % [speed, c])
	_expect(crest > original * 1.1 and crest < PULSE * 1.01,
			"pulse retention %.1f%% vs %.1f%% with correction off" % [100 * crest / PULSE, 100 * original / PULSE])


func _shear_layer() -> void:
	var state := _grid(0.04)
	for i: int in range(0, state.size(), 4):
		state[i + 1] = 0.02 if i < 8 * SIZE.x * 4 else -0.02
	var params := ShallowWater.parameters(CELL, DT)
	params[ShallowWater.WIND + 3] = 0.0
	var mixed := _run(state, params, 40)
	var north := mixed[CENTRE + 1]
	var south := mixed[CENTRE - SIZE.x * 4 + 1]
	_expect(north > -0.02 and north < 0.0 and absf(north + south) < 1e-6,
			"shear layer exchanges equal and opposite momentum")


func _wash() -> void:
	# A tyre shoves the water already there. No feed from outside.
	var params := ShallowWater.parameters(CELL, DT)
	params[10] = 1.0
	var brush := Vector4(32.5 * CELL.x, 8.5 * CELL.y, 0.3, 0.14)
	for k: int in 4:
		params[ShallowWater.BRUSH_PLACE + k] = brush[k]
	params[ShallowWater.BRUSH_PUSH + 2] = -3.8
	params[ShallowWater.BRUSH_PUSH + 3] = 30.0
	var state := _grid(0.04)
	var wash := _run(state, params, 20)
	_expect(wash[CENTRE + 2] < -0.01 and absf(_sum(wash) / _sum(state) - 1.0) < 1e-5,
			"momentum brush drives a surge without adding water")
	_expect(_sum(_run(_grid(), params, 20)) == 0.0, "dry brush leaves the bed dry")
