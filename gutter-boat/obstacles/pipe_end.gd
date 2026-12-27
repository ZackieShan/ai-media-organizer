class_name PipeEnd
extends RefCounted
## Where a stream ends: a round concrete pipe in a stone wall, under a
## gravel lane. The stream runs into it and is gone. Built for the
## StormDrain, which does the swallowing.

## How thick the pipe is, how far it sticks out of the wall, and how high the wall stands over it.
const THICK: float = 0.06
const STICKS_OUT: float = 0.12
const OVER: float = 0.28
## How far the wall runs either side of the pipe, and how thick it is.
const WALL: float = 0.6
const WALL_THICK: float = 0.22
const SIDES: int = 40


## Builds it under [param drain] and gives back the camera inside.
static func build(drain: StormDrain, street: Street, tuning: Tuning) -> Camera3D:
	var radius: float = tuning.end_pipe_radius
	var middle: float = tuning.channel_offset
	var from: float = street.drain_start()
	var to: float = street.length + 0.6
	# The middle of the pipe's round, a little of which is under the bed.
	var up: float = radius * 0.78
	var spot: Callable = func(distance: float, offset: float, height: float) -> Vector3:
		var at: float = clampf(distance, 0.0, street.length)
		return drain.to_local(street.to_world(at, offset, height - street.bed_offset(at)) + street.tangent_at(at) * (distance - at))
	var concrete: ShaderMaterial = ShaderMaterial.new()
	concrete.shader = preload("res://sewer/brick.gdshader")
	concrete.set_shader_parameter(&"bricks", 0.0)
	Textures.give(concrete, "grain", "concrete_wall_007")
	concrete.set_shader_parameter(&"grain_size", 1.2)
	concrete.set_shader_parameter(&"grain_mean", 0.226)

	# The pipe: its inside, its outside where it sticks out, and its rim.
	var pipe: SurfaceTool = SurfaceTool.new()
	pipe.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: int in SIDES:
		var a: Vector2 = Vector2.from_angle(TAU * float(side) / float(SIDES))
		var b: Vector2 = Vector2.from_angle(TAU * float(side + 1) / float(SIDES))
		var ring: Callable = func(way: Vector2, size: float, distance: float) -> Vector3:
			return spot.call(distance, middle + way.x * size, up + way.y * size)
		var stations: PackedFloat32Array = PackedFloat32Array([from - STICKS_OUT, from + 0.6, from + 1.4, to])
		for part: int in stations.size() - 1:
			_quad(pipe, ring.call(a, radius, stations[part]), ring.call(a, radius, stations[part + 1]), ring.call(b, radius, stations[part + 1]), ring.call(b, radius, stations[part]))
		_quad(pipe, ring.call(b, radius + THICK, from - STICKS_OUT), ring.call(b, radius + THICK, from + 0.1), ring.call(a, radius + THICK, from + 0.1), ring.call(a, radius + THICK, from - STICKS_OUT))
		_quad(pipe, ring.call(b, radius, from - STICKS_OUT), ring.call(b, radius + THICK, from - STICKS_OUT), ring.call(a, radius + THICK, from - STICKS_OUT), ring.call(a, radius, from - STICKS_OUT))
	pipe.generate_normals()
	pipe.set_material(concrete)
	_show(drain, pipe.commit())

	# The wall, with a round hole in it for the pipe.
	var wall: SurfaceTool = SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	wall.set_smooth_group(-1)
	var high: float = up + radius + OVER
	var left: float = -radius - WALL
	var right: float = radius + WALL
	for side: int in SIDES:
		var points: Array[Vector2] = []
		for turn: int in [side, side + 1]:
			var way: Vector2 = Vector2.from_angle(TAU * float(turn) / float(SIDES))
			points.append(way * (radius + THICK * 0.5))
			# Straight out from the pipe to the edge of the wall.
			var reach_x: float = (right if way.x > 0.0 else -left) / maxf(absf(way.x), 0.0001)
			var reach_y: float = ((radius + OVER) if way.y > 0.0 else (up + 0.4)) / maxf(absf(way.y), 0.0001)
			points.append(way * minf(reach_x, reach_y))
		_quad(wall, spot.call(from, middle + points[2].x, up + points[2].y), spot.call(from, middle + points[0].x, up + points[0].y), spot.call(from, middle + points[1].x, up + points[1].y), spot.call(from, middle + points[3].x, up + points[3].y))
	_quad(wall, spot.call(from, middle + left, high), spot.call(from, middle + right, high), spot.call(from + WALL_THICK, middle + right, high), spot.call(from + WALL_THICK, middle + left, high))
	for end: float in [left, right]:
		_quad(wall, spot.call(from, middle + end, high), spot.call(from + WALL_THICK, middle + end, high), spot.call(from + WALL_THICK, middle + end, -0.4), spot.call(from, middle + end, -0.4))
	wall.generate_normals()
	var stone: StandardMaterial3D = StandardMaterial3D.new()
	stone.albedo_texture = Textures.map("mossy_rock/diff")
	stone.normal_enabled = true
	stone.normal_texture = Textures.map("mossy_rock/nor")
	stone.albedo_color = Color(0.85, 0.84, 0.8)
	stone.uv1_triplanar = true
	stone.uv1_scale = Vector3.ONE * 0.9
	stone.roughness = 0.75
	stone.cull_mode = BaseMaterial3D.CULL_DISABLED
	wall.set_material(stone)
	_show(drain, wall.commit())

	_build_bank(drain, street, tuning, from, middle, high, radius)

	# Black where the pipe goes on.
	var dark: StandardMaterial3D = StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.006, 0.007, 0.008)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	var plug: SurfaceTool = SurfaceTool.new()
	plug.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(plug, spot.call(street.drain_end() + 0.17, middle - radius, up - radius), spot.call(street.drain_end() + 0.17, middle + radius, up - radius), spot.call(street.drain_end() + 0.17, middle + radius, up + radius), spot.call(street.drain_end() + 0.17, middle - radius, up + radius))
	plug.set_material(dark)
	_show(drain, plug.commit())

	# What daylight gets in.
	var day: OmniLight3D = OmniLight3D.new()
	day.light_color = Color(0.78, 0.86, 0.95)
	day.light_energy = 0.75
	day.light_specular = 0.3
	day.omni_range = 3.2
	day.omni_attenuation = 1.2
	day.shadow_enabled = false
	day.position = spot.call(from + 0.35, middle, up + radius * 0.35)
	drain.add_child(day)

	# From inside, looking back at the daylight the boat comes in out of.
	var inside: Camera3D = Camera3D.new()
	inside.fov = 74.0
	inside.near = 0.02
	inside.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	inside.add_to_group(Rain.UNDER_COVER)
	drain.add_child(inside)
	var eye: Vector3 = spot.call(street.drain_end() + 0.1, middle + radius * 0.4, up + radius * 0.2)
	var aim: Vector3 = spot.call(from, middle - radius * 0.1, up * 0.7)
	inside.transform = Transform3D(Basis.looking_at(aim - eye, Vector3.UP), eye)
	return inside


## The bank the pipe goes under, with a gravel lane along the top of it.
static func _build_bank(drain: StormDrain, street: Street, tuning: Tuning, from: float, middle: float, high: float, radius: float) -> void:
	var bed: StreamBed = street.stones as StreamBed
	if bed == null:
		return
	var alongs: PackedFloat32Array = PackedFloat32Array()
	for step: int in 34:
		alongs.append(-0.95 + 0.2 * float(step))
	var offsets: PackedFloat32Array = PackedFloat32Array()
	for step: int in 121:
		# Closer together near the wall.
		var out_to: float = (float(step) - 60.0) / 60.0
		offsets.append(middle + 12.0 * signf(out_to) * pow(absf(out_to), 1.7))
	var flat: Vector3 = street.tangent_at(from)
	flat = Vector3(flat.x, 0.0, flat.z).normalized()
	var out: Vector3 = street.road_dir_at(from)
	var base: Vector3 = street.to_world(from, 0.0)
	var points: PackedVector3Array = PackedVector3Array()
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for along: float in alongs:
		for offset: float in offsets:
			var side: float = absf(offset - middle)
			# Behind the wall it is held straight up. Either side it slopes.
			var held: float = 1.0 - smoothstep(radius + WALL * 0.5, radius + WALL * 1.1, side)
			var climb: float = lerpf(smoothstep(-0.7, 0.75, along), (1.0 if along >= 0.1 else 0.0), held)
			var ground: float = StreamBed.profile(tuning, offset) + (street.lawn_rise(maxf(side - 2.4, 0.0)) if side > 2.4 else 0.0) - 0.12
			var height: float = lerpf(ground, maxf(high - 0.03, ground + 0.2), climb) + 0.03 * sin(offset * 2.3 + along * 3.1) * climb * (1.0 - held)
			points.append(drain.to_local(base + flat * along + out * offset + Vector3.UP * height))
	var wide: int = offsets.size()
	for row: int in alongs.size() - 1:
		for column: int in wide - 1:
			# Nothing across the mouth of the pipe.
			var at_mouth: bool = absf((offsets[column] + offsets[column + 1]) * 0.5 - middle) < radius + WALL * 0.6 and alongs[row] < 0.15
			if at_mouth:
				continue
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var along: float = alongs[row + corner.x]
				# Gravel where the wheels go, grass either side.
				var lane: float = smoothstep(1.1, 1.4, along) * (1.0 - smoothstep(3.8, 4.1, along))
				surface.set_color(Color(1.0 - lane, 0.0, 0.0))
				surface.set_uv(Vector2(from + along, offsets[column + corner.y]))
				surface.add_vertex(points[(row + corner.x) * wide + column + corner.y])
	surface.generate_normals()
	surface.set_material(bed.look())
	_show(drain, surface.commit())


static func _show(on: Node3D, mesh: Mesh) -> void:
	var shown: MeshInstance3D = MeshInstance3D.new()
	shown.mesh = mesh
	on.add_child(shown)


static func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for corner: Vector3 in [a, b, c, a, c, d]:
		surface.add_vertex(corner)
