class_name RegattaSample
extends RefCounted
## Bilinear grid query in metres from the grid's lower corner. Reuse a
## sample across queries when the previous result is no longer needed.

var ground_y := 0.0
var surface_y := 0.0
var depth := 0.0
## Velocity (m/s) and surface slope (m/m) in grid axes.
var current := Vector2.ZERO
var gradient := Vector2.ZERO
## Horizontal curl of the resolved velocity field in 1/s.
var vorticity := 0.0
var foam := 0.0
var roughness := 0.0
var surface_range := 0.0
var column := 0


func read(water: PackedFloat32Array, bed: PackedFloat32Array, size: Vector2i,
		cell: Vector2, position: Vector2, wet_threshold: float = 0.0008) -> void:
	ground_y = 0.0
	surface_y = 0.0
	depth = 0.0
	current = Vector2.ZERO
	gradient = Vector2.ZERO
	vorticity = 0.0
	foam = 0.0
	roughness = 0.0
	surface_range = 0.0
	column = 0
	if size.x < 2 or size.y < 2 or cell.x <= 0.0 or cell.y <= 0.0 \
			or water.size() != size.x * size.y * 4 or bed.size() != water.size():
		push_error("Invalid sampling grid")
		return
	var x := clampf(position.x / cell.x - 0.5, 0.0, size.x - 1.0)
	var y := clampf(position.y / cell.y - 0.5, 0.0, size.y - 1.0)
	column = mini(int(x), size.x - 2)
	var row := mini(int(y), size.y - 2)
	var along := x - column
	var across := y - row
	var wet := 0.0
	var lowest := INF
	var highest := -INF
	var tops := Vector4.ZERO
	var u := Vector4.ZERO
	var v := Vector4.ZERO
	var wet_corners := 0
	var surface := 0.0
	# Blend all four bed heights but only wet surfaces and velocities.
	# Dry ground can cut off a sample without lifting the water up a bank.
	for corner: int in 4:
		var dx := corner & 1
		var dy := corner >> 1
		var i := ((row + dy) * size.x + column + dx) * 4
		var weight := (along if dx else 1.0 - along) * (across if dy else 1.0 - across)
		ground_y += weight * bed[i]
		var h := water[i]
		if h <= wet_threshold:
			continue
		wet += weight
		wet_corners += 1
		tops[corner] = bed[i] + h
		surface += weight * tops[corner]
		roughness += weight * bed[i + 1]
		u[corner] = water[i + 1] / h
		v[corner] = water[i + 2] / h
		current.x += u[corner] * weight
		current.y += v[corner] * weight
		foam += weight * water[i + 3]
		lowest = minf(lowest, tops[corner])
		highest = maxf(highest, tops[corner])
	surface_y = ground_y
	if wet < 0.02 or surface / wet <= ground_y:
		current = Vector2.ZERO
		foam = 0.0
		roughness = 0.0
		return
	current /= wet
	roughness /= wet
	foam /= wet
	surface_y = surface / wet
	depth = surface_y - ground_y
	surface_range = highest - lowest
	if wet_corners == 4:
		gradient.x = lerpf(tops.y - tops.x, tops.w - tops.z, across) / cell.x
		gradient.y = lerpf(tops.z - tops.x, tops.w - tops.y, along) / cell.y

		var dv_dx := lerpf(v.y - v.x, v.w - v.z, across) / cell.x
		var du_dy := lerpf(u.z - u.x, u.w - u.y, along) / cell.y
		vorticity = dv_dx - du_dy


## A shared stream function produces circulating subgrid motion instead
## of two unrelated velocity samples. The 1.6 aspect ratio stretches
## vortices downstream. RMS gain assumes two-octave smooth simplex noise.
static func eddy(noise: FastNoiseLite, pos: Vector3) -> Vector2:
	const X := Vector3(0.16, 0.0, 0.0)
	const Y := Vector3(0.0, 0.16, 0.0)
	var dx := noise.get_noise_3dv(pos + X) - noise.get_noise_3dv(pos - X)
	var dy := noise.get_noise_3dv(pos + Y) - noise.get_noise_3dv(pos - Y)
	return Vector2(dy, -dx / 1.6) * 3.0
