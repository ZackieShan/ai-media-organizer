class_name StormDrain
extends FlowObstacle
## The storm drain at the end of the block: an opening in the curb that
## swallows the water, and any boat that reaches it. The bed falls away into
## the opening, so the water turns in and pours down it, and this reports
## what goes down with it.
##
## Behind the opening is the real thing, built here: a cast iron hood over
## the mouth, a concrete lip the water pours off, and under the sidewalk a
## brick catch basin with water standing in it and a pipe that carries it
## away to the creek. An iron lid in the sidewalk covers the way down, and
## words painted on the curb say where the water goes. When a boat is
## swallowed the game looks on from inside the basin.
##
## A gutter can end in two other ways (Tuning.ending). In a valley gutter it
## is a hole in the bottom of the V, under a folded grate that has lost its
## middle bars, with the same basin below. A stream runs away into a pipe
## (see PipeEnd).

## A floating body has reached the opening.
signal swallowed(body: Node3D)

## How far back under the sidewalk the concrete lip runs before the drop.
const LIP: float = 0.13
## The catch basin: how far it runs back from the lip, and how deep its floor and its water lie.
const BASIN_BACK: float = 0.62
const BASIN_FLOOR: float = 0.78
const BASIN_WATER: float = 0.6
## Radius of the pipe that leads away.
const PIPE: float = 0.16

const BRICK: Shader = preload("res://sewer/brick.gdshader")
const IRON: Shader = preload("res://sewer/iron.gdshader")

var _inside: Camera3D = null
var _fall: ShaderMaterial = null
var _drops: GPUParticles3D = null
var _haze: GPUParticles3D = null
## Corners of the basin in the drain's own space.
var _from: float = 0.0
var _to: float = 0.0
var _roof: float = 0.0
## How far out from the curb the edge the water pours over is, how far the
## lip runs back from it, and how far back the basin goes from there.
var _edge: float = 0.0
var _lip: float = LIP
var _basin: float = BASIN_BACK

@onready var _mouth: Area3D = $Mouth
@onready var _mouth_shape: CollisionShape3D = $Mouth/Shape


func _ready() -> void:
	var span: float = street.drain_end() - street.drain_start()
	var middle_distance: float = street.drain_start() + span * 0.5
	var along: Vector3 = street.tangent_at(middle_distance)
	var across: Vector3 = street.road_dir_at(middle_distance)
	var middle: Vector3 = street.to_world(middle_distance, tuning.drain_catch_width * 0.5, 0.15)
	global_transform = Transform3D(Basis(across, Vector3.UP, -along), middle)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(tuning.drain_catch_width, 0.4, span * 0.9)
	_mouth_shape.shape = box
	if tuning.ending != "curb":
		_mouth.position.x = tuning.channel_offset - tuning.drain_catch_width * 0.5
		# From the very edge: the water is gone there, and a boat would sit on the lip.
		box.size.z = span
	if tuning.ending == "pipe":
		# Well in under the pipe's lip.
		_mouth.position.z = -span * 0.1
		box.size.z = span * 0.5
		box.size.x = tuning.end_pipe_radius * 1.8
	_mouth.body_entered.connect(_on_mouth_body_entered)
	if tuning.ending == "pipe":
		_inside = PipeEnd.build(self, street, tuning)
		return
	if tuning.ending == "grate":
		_edge = tuning.channel_offset + tuning.folded_half
		_lip = 0.0
		_basin = tuning.folded_half * 2.0 + 0.24
	_build()


## Where something swallowed by the drain ends up: inside the curb, out of sight.
func throat() -> Vector3:
	var middle_distance: float = (street.drain_start() + street.drain_end()) * 0.5
	match tuning.ending:
		"grate":
			return street.to_world(middle_distance, tuning.channel_offset, -0.14)
		"pipe":
			return street.to_world(street.drain_start() + 0.4, tuning.channel_offset, 0.05)
	return street.to_world(middle_distance, -0.3, 0.0)


## The way a boat goes once it is over the lip: down into the water in the
## basin, and along it to the pipe.
func way_down() -> PackedVector3Array:
	var middle_distance: float = (street.drain_start() + street.drain_end()) * 0.5
	if tuning.ending == "pipe":
		return PackedVector3Array([
			street.to_world(street.drain_start() + 0.8, tuning.channel_offset, 0.05),
			street.to_world(street.drain_end() + 0.1, tuning.channel_offset - 0.12, 0.04 - street.bed_offset(street.drain_end() + 0.1)),
		])
	var landing: Vector3 = street.to_world(middle_distance, _edge - (_lip + _basin) * 0.55, -BASIN_WATER + 0.01)
	var pipe: Vector3 = street.to_world(street.drain_end() - 0.05, _edge - (_lip + _basin * 0.5), -BASIN_WATER + 0.01)
	return PackedVector3Array([landing, pipe])


## Looks on from inside the catch basin.
func look_inside() -> void:
	_inside.current = true


func distance() -> float:
	return street.drain_start()


func reach_upstream() -> float:
	return 0.1


func reach_downstream() -> float:
	return street.drain_end() - street.drain_start() + 0.1


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	var span: float = street.drain_end() - street.drain_start()
	if along < 0.0 or along > span:
		return
	if tuning.ending != "curb":
		var off: float = absf(offset - tuning.channel_offset)
		if tuning.ending == "grate" and off < tuning.folded_half * 0.62 and along > span * 0.1:
			cell.rise -= tuning.drain_throat_drop
			cell.drain += tuning.drain_rate
		elif tuning.ending == "pipe" and off < tuning.end_pipe_radius:
			# It runs on into the dark, faster and faster.
			cell.drain += tuning.drain_rate * smoothstep(span * 0.45, span, along)
		elif tuning.ending == "pipe" and off < tuning.end_pipe_radius + 0.6:
			cell.rise += 0.5
		return
	if offset >= 0.0:
		return
	# Inside the curb the ground drops into the throat of the drain.
	cell.rise -= tuning.curb_height + tuning.drain_throat_drop
	cell.drain += tuning.drain_rate


func _process(_delta: float) -> void:
	if _fall == null:
		return
	# More pours off the lip the harder it rains.
	_fall.set_shader_parameter(&"amount", 0.75)
	_drops.emitting = _inside.current
	_haze.emitting = _inside.current


func _on_mouth_body_entered(body: Node3D) -> void:
	swallowed.emit(body)


## A point of the drain in its own space: metres along the opening from its
## upstream end, metres back under the sidewalk, and height above the gutter line.
func _at(along: float, back: float, height: float) -> Vector3:
	return to_local(street.to_world(street.drain_start() + along, _edge - back, height))


func _build() -> void:
	var span: float = street.drain_end() - street.drain_start()
	_from = 0.0
	_to = span
	var is_grate: bool = tuning.ending == "grate"
	_roof = -0.01 if is_grate else tuning.drain_height
	var back: float = _lip + _basin
	var top: float = tuning.curb_height
	var lip_drop: float = -0.01 if is_grate else -tuning.drain_throat_drop
	var floor_y: float = -BASIN_FLOOR
	# Every face of the throat and the basin is seen from in here.
	var heart: Vector3 = _at(span * 0.5, _lip + _basin * 0.5, -BASIN_WATER * 0.5)
	var in_throat: Vector3 = _at(span * 0.5, _lip * 0.5, _roof * 0.5)

	var concrete: ShaderMaterial = ShaderMaterial.new()
	concrete.shader = BRICK
	concrete.set_shader_parameter(&"bricks", 0.0)
	Textures.give(concrete, "grain", "concrete_wall_007")
	concrete.set_shader_parameter(&"grain_size", 1.2)
	concrete.set_shader_parameter(&"grain_mean", 0.226)
	var brick: ShaderMaterial = ShaderMaterial.new()
	brick.shader = BRICK
	brick.set_shader_parameter(&"tide", _at(0.0, 0.3, -BASIN_WATER).y)
	Textures.give(brick, "grain", "red_brick_03")
	var iron: ShaderMaterial = ShaderMaterial.new()
	iron.shader = IRON
	Textures.give(iron, "grain", "rust_coarse_01")
	var studded: ShaderMaterial = ShaderMaterial.new()
	studded.shader = IRON
	studded.set_shader_parameter(&"studs", 1.0)
	Textures.give(studded, "grain", "rust_coarse_01")

	if is_grate:
		_build_broken_grate(span)

	# The lip the water pours over, the walls of the throat, and the roof
	# over throat and basin: the underside of the sidewalk.
	var throat_mesh: SurfaceTool = SurfaceTool.new()
	throat_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not is_grate:
		_quad(throat_mesh, _at(_from, 0.0, 0.0), _at(_to, 0.0, 0.0), _at(_to, _lip, lip_drop), _at(_from, _lip, lip_drop), in_throat)
	for end: float in [] if is_grate else [_from, _to]:
		_quad(throat_mesh, _at(end, 0.0, 0.0), _at(end, _lip, lip_drop), _at(end, _lip, _roof), _at(end, 0.0, _roof), in_throat)
	# Under a grate only the strip beyond the hole has a roof.
	var roof_from: float = tuning.folded_half * 2.0 if is_grate else 0.0
	_quad(throat_mesh, _at(_from, roof_from, _roof), _at(_from, back, _roof), _at(_to, back, _roof), _at(_to, roof_from, _roof), heart)
	throat_mesh.generate_normals()
	throat_mesh.set_material(concrete)
	_add(throat_mesh.commit())

	# The catch basin: four brick walls and a floor.
	var basin: SurfaceTool = SurfaceTool.new()
	basin.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(basin, _at(_from, _lip, lip_drop), _at(_to, _lip, lip_drop), _at(_to, _lip, floor_y), _at(_from, _lip, floor_y), heart)
	_quad(basin, _at(_to, back, _roof), _at(_from, back, _roof), _at(_from, back, floor_y), _at(_to, back, floor_y), heart)
	_quad(basin, _at(_from, back, _roof), _at(_from, _lip, _roof), _at(_from, _lip, floor_y), _at(_from, back, floor_y), heart)
	_quad(basin, _at(_to, _lip, _roof), _at(_to, back, _roof), _at(_to, back, floor_y), _at(_to, _lip, floor_y), heart)
	_quad(basin, _at(_from, _lip, floor_y), _at(_to, _lip, floor_y), _at(_to, back, floor_y), _at(_from, back, floor_y), heart)
	basin.generate_normals()
	basin.set_material(brick)
	_add(basin.commit())

	# Daylight comes in at the mouth and nowhere else: a lid of shadow under the sidewalk.
	var shade: BoxMesh = BoxMesh.new()
	shade.size = Vector3(back + 0.5, 0.02, span + 0.6)
	var cover: MeshInstance3D = null if is_grate else _add(shade, Transform3D(Basis.IDENTITY, _at(span * 0.5, (back + 0.5) * 0.5 + 0.01, top - 0.02)))
	if cover != null:
		cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

	# The pipe that leads away, in the downstream wall: a ring of concrete round a black mouth.
	var pipe_at: Vector3 = _at(_to - 0.004, _lip + _basin * 0.5, -BASIN_WATER + PIPE * 0.45)
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = PIPE
	ring.outer_radius = PIPE + 0.045
	ring.rings = 32
	ring.ring_segments = 10
	ring.material = concrete
	_add(ring, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), pipe_at))
	var dark: StandardMaterial3D = StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.004, 0.004, 0.006)
	var hole: CylinderMesh = CylinderMesh.new()
	hole.top_radius = PIPE
	hole.bottom_radius = PIPE
	hole.height = 0.006
	hole.material = dark
	_add(hole, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), pipe_at))

	# Water standing in the basin, drifting to the pipe.
	var pool: PlaneMesh = PlaneMesh.new()
	pool.size = Vector2(_basin, span)
	var pool_look: ShaderMaterial = ShaderMaterial.new()
	pool_look.shader = preload("res://sewer/sewer_water.gdshader")
	pool_look.set_shader_parameter(&"drift", Vector2(0.0, -0.3))
	pool_look.set_shader_parameter(&"landing", Vector2(_basin * 0.3, 0.0))
	pool.material = pool_look
	_add(pool, Transform3D(Basis.IDENTITY, _at(span * 0.5, _lip + _basin * 0.5, -BASIN_WATER)))

	# The sheet of water pouring off the lip.
	var sheet: SurfaceTool = SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps: int = 8
	for step: int in steps:
		var upper: float = float(step) / float(steps)
		var lower: float = float(step + 1) / float(steps)
		var rows: Array[float] = [upper, lower]
		var points: Array[Vector3] = []
		for row: float in rows:
			# It leaves the lip going sideways and curves over as it falls.
			var out: float = _lip + 0.01 + 0.1 * sqrt(row)
			var down: float = lerpf(lip_drop, -BASIN_WATER, row * row * 0.6 + row * 0.4)
			points.append(_at(_from + 0.06, out, down))
			points.append(_at(_to - 0.06, out, down))
		for corner: Array in [[0, 0.0, upper], [1, 1.0, upper], [3, 1.0, lower], [0, 0.0, upper], [3, 1.0, lower], [2, 0.0, lower]]:
			sheet.set_uv(Vector2(corner[1] as float, corner[2] as float))
			sheet.add_vertex(points[corner[0] as int])
	sheet.generate_normals()
	_fall = ShaderMaterial.new()
	_fall.shader = preload("res://sewer/falling_water.gdshader")
	sheet.set_material(_fall)
	_add(sheet.commit())
	# Drops and a little mist all along the foot of it. Only running while somebody is looking.
	var foot: Vector3 = _at(span * 0.5, _lip + 0.11, -BASIN_WATER + 0.01)
	_drops = Spray.drops(420, 0.36, 0.0035)
	_haze = Spray.mist(26, 1.3, 0.05, 3.5, 0.06)
	for spray: GPUParticles3D in [_drops, _haze]:
		var flight: ParticleProcessMaterial = Spray.flight(spray)
		flight.direction = Vector3(-0.35, 1.0, 0.0)
		flight.spread = 42.0
		flight.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		flight.emission_box_extents = Vector3(0.025, 0.004, span * 0.45)
		flight.initial_velocity_min = 0.4 if spray == _drops else 0.1
		flight.initial_velocity_max = 1.5 if spray == _drops else 0.4
		spray.position = foot
		add_child(spray)

	# Iron rungs down the back wall, under the lid.
	for rung: int in 3:
		var bar: CylinderMesh = CylinderMesh.new()
		bar.top_radius = 0.008
		bar.bottom_radius = 0.008
		bar.height = 0.22
		bar.material = iron
		_add(bar, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), _at(span * 0.6, back - 0.035, -0.1 - 0.17 * float(rung))))

	if not is_grate:
		_build_hood(span, top, iron, studded)
	_light_up(span, back)


## The iron over a mouth in the curb, the lid over the way down, the
## painted words and the leaves caught at its corner.
func _build_hood(span: float, top: float, iron: ShaderMaterial, studded: ShaderMaterial) -> void:
	# The cast iron hood over the mouth, standing a little proud of the curb, with its bolts.
	var hood_high: float = top - _roof
	var hood: BoxMesh = BoxMesh.new()
	hood.size = Vector3(0.012, hood_high + 0.004, span + 0.08)
	hood.material = iron
	_add(hood, Transform3D(Basis.IDENTITY, _at(span * 0.5, -0.003, _roof + hood_high * 0.5)))
	for bolt: int in 5:
		var head: CylinderMesh = CylinderMesh.new()
		head.top_radius = 0.007
		head.bottom_radius = 0.008
		head.height = 0.008
		head.radial_segments = 6
		head.material = iron
		_add(head, Transform3D(Basis(Vector3.BACK, PI * 0.5), _at(span * (0.1 + 0.2 * float(bolt)), -0.011, _roof + hood_high * 0.5)))
	# Its top plate in the sidewalk, and the round lid over the way down.
	var plate: BoxMesh = BoxMesh.new()
	plate.size = Vector3(0.16, 0.008, span + 0.08)
	plate.material = studded
	_add(plate, Transform3D(Basis.IDENTITY, _at(span * 0.5, 0.078, street.profile_height(-0.08) + 0.001)))
	var lid: CylinderMesh = CylinderMesh.new()
	lid.top_radius = 0.2
	lid.bottom_radius = 0.2
	lid.height = 0.01
	lid.radial_segments = 40
	lid.material = studded
	var lid_at: Vector3 = _at(span * 0.6, 0.52, street.profile_height(-0.52) + 0.002)
	if Props.has_generated(&"manhole"):
		_add(Props.mesh(&"manhole"), Transform3D(Basis.from_scale(Vector3(0.96, 0.5, 0.96)), lid_at))
	else:
		_add(lid, Transform3D(Basis.IDENTITY, lid_at))
	var rim: TorusMesh = TorusMesh.new()
	rim.outer_radius = 0.225
	rim.inner_radius = 0.2
	rim.rings = 40
	rim.ring_segments = 6
	rim.material = iron
	_add(rim, Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.3, 1.0)), lid_at))

	# Painted on the sidewalk by the plate: where the water goes.
	var words: Label3D = Label3D.new()
	words.text = "DRAINS TO THE CREEK"
	words.font = Style.sans(700.0)
	words.font_size = 96
	words.pixel_size = 0.0006
	words.modulate = Color(0.16, 0.36, 0.6, 0.85)
	words.outline_size = 0
	words.shaded = true
	words.double_sided = false
	# Lying on the sidewalk, to be read from the road.
	words.transform = Transform3D(
		Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5), _at(span * 0.5, 0.22, street.profile_height(-0.22) + 0.002)
	)
	add_child(words)

	# Leaves caught at the upstream corner of the mouth.
	var leaf: ArrayMesh = PartLook.leaf_mesh(0.02, 0.06, 0.006)
	for index: int in 4:
		var stuck: MeshInstance3D = MeshInstance3D.new()
		stuck.mesh = leaf
		stuck.material_override = PartLook.leaf_look(Color(0.5, 0.3, 0.1).lerp(Color(0.6, 0.2, 0.08), float(index) / 3.0), 0.8)
		stuck.transform = Transform3D(
			Basis(Vector3.UP, 0.7 * float(index)) * Basis(Vector3.RIGHT, -PI * 0.5 + 0.3 * float(index)),
			_at(0.04 + 0.03 * float(index), -0.006 - 0.004 * float(index), 0.01 + 0.012 * float(index)),
		)
		add_child(stuck)


## A folded grate with a hole broken through the middle of it, big enough for a boat.
func _build_broken_grate(span: float) -> void:
	var gone: Array[Vector2i] = []
	var rows: int = maxi(int((span - 0.05) / (tuning.folded_half * 2.0 / float(FoldedGrate.HOLES_ACROSS))), 1)
	for row: int in range(1, rows - 1):
		for across: int in range(1, FoldedGrate.HOLES_ACROSS - 1):
			# Ragged at the sides: some of the outer bars are left.
			var outer: bool = across == 1 or across == FoldedGrate.HOLES_ACROSS - 2
			if not outer or (row * 5 + across) % 3 == 0:
				gone.append(Vector2i(across, row))
	add_child(FoldedGrate.plate(self, street, tuning, street.drain_start(), span, gone))


func _light_up(span: float, back: float) -> void:
	# The daylight that comes in at the mouth, and what little of it gets to the far end.
	var day: OmniLight3D = OmniLight3D.new()
	day.light_color = Color(0.75, 0.84, 0.95)
	day.light_energy = 0.6
	day.light_specular = 0.25
	day.omni_range = 1.5
	day.omni_attenuation = 1.4
	day.shadow_enabled = false
	day.position = _at(span * 0.5, _lip + 0.3, -0.05)
	add_child(day)
	var far_end: OmniLight3D = OmniLight3D.new()
	far_end.light_color = Color(0.5, 0.62, 0.6)
	far_end.light_energy = 0.35
	far_end.omni_range = 0.9
	far_end.shadow_enabled = false
	far_end.position = _at(span * 0.82, _lip + _basin * 0.5, -BASIN_WATER + 0.25)
	add_child(far_end)

	# The view from inside: from the upstream end, under the roof, looking along the basin to the pipe.
	_inside = Camera3D.new()
	_inside.fov = 78.0
	_inside.near = 0.02
	_inside.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_inside.add_to_group(Rain.UNDER_COVER)
	add_child(_inside)
	var eye: Vector3 = _at(0.06, back - 0.08, -0.12 if tuning.ending == "grate" else -0.03)
	var aim: Vector3 = _at(span * 0.7, _lip + _basin * 0.35, -BASIN_WATER)
	_inside.transform = Transform3D(Basis.looking_at(aim - eye, Vector3.UP), eye)


func _add(mesh: Mesh, at: Transform3D = Transform3D.IDENTITY) -> MeshInstance3D:
	var piece: MeshInstance3D = MeshInstance3D.new()
	piece.mesh = mesh
	piece.transform = at
	add_child(piece)
	return piece


## A four-cornered face that is to be seen from [param seen_from].
func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, seen_from: Vector3) -> void:
	var corners: Array[Vector3] = [a, b, c, a, c, d]
	# Faces show on the side their corners go round clockwise.
	if (c - a).cross(b - a).dot(seen_from - a) < 0.0:
		corners = [a, c, b, a, d, c]
	for corner: Vector3 in corners:
		surface.add_vertex(corner)
