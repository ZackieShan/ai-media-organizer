class_name Culvert
extends FlowObstacle
## Where a side street crosses the gutter: the water goes under it through
## a concrete box, and so does the boat. It is dark in there, the rain and
## the wind do not get in, the water is squeezed between two walls so it
## runs quicker, and the roof is low: a tall mast will not fit under it.
##
## The game follows the boat through from behind, looking down the tunnel
## at the daylight at the far end.

## Nodes in this group keep the rain off whatever [method covers] says is under them.
const RAIN_COVER: StringName = &"rain_cover"
## Thickness of the walls and of the slab over the top.
const WALL: float = 0.07
const SLAB: float = 0.06
## How far back over the sidewalk the slab reaches, and how long the ramp down to the road is.
const BACK: float = 0.5
const RAMP: float = 0.45
## Length of one piece of it, so it follows the street round a bend.
const PIECE: float = 0.5

var _eyes: Array[MeshInstance3D] = []
var _blink: float = 3.0


func _ready() -> void:
	add_to_group(RAIN_COVER)
	global_transform = Transform3D(Basis.IDENTITY, street.to_world(tuning.culvert_distance, 0.0))
	FollowCamera.tunnel = Vector4(
		tuning.culvert_distance, tuning.culvert_distance + tuning.culvert_length,
		tuning.culvert_width * 0.5, tuning.culvert_height * 0.62,
	)
	Wind.shelter = Vector3(tuning.culvert_distance, tuning.culvert_distance + tuning.culvert_length, tuning.culvert_width + WALL)
	_build()


func _exit_tree() -> void:
	FollowCamera.tunnel = Vector4.ZERO
	Wind.shelter = Vector3.ZERO


## True if this spot is under the slab.
func covers(spot: Vector3) -> bool:
	var course: Vector2 = street.to_course(spot)
	return (
		course.x > tuning.culvert_distance and course.x < tuning.culvert_distance + tuning.culvert_length
		and course.y > -BACK and course.y < tuning.culvert_width + WALL
	)


func distance() -> float:
	return tuning.culvert_distance


func reach_upstream() -> float:
	return 0.1


func reach_downstream() -> float:
	return tuning.culvert_length + 0.1


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	if along < 0.0 or along > tuning.culvert_length:
		return
	# The outer wall stands in the water, and so does the ramp down to the
	# road: what runs down the road has to go round. Inside, the floor is cast smooth.
	var outer: float = tuning.culvert_width + WALL
	if offset >= tuning.culvert_width and offset <= outer + 0.02:
		cell.rise += tuning.culvert_height
	elif offset > outer and offset < outer + RAMP:
		cell.rise += (tuning.culvert_height + SLAB) * (1.0 - (offset - outer) / RAMP)
	elif offset < tuning.culvert_width:
		cell.roughness = minf(cell.roughness, 0.013)


func _process(delta: float) -> void:
	# Something that lives in here looks at you, and blinks.
	_blink -= delta
	if _blink < 0.0:
		_blink = randf_range(1.5, 4.5)
	for eye: MeshInstance3D in _eyes:
		eye.visible = _blink > 0.14


## A point of the culvert in its own space: metres along it, metres out
## from the curb, and height above the gutter line.
func _at(along: float, offset: float, height: float) -> Vector3:
	return to_local(street.to_world(tuning.culvert_distance + along, offset, height))


func _build() -> void:
	var length: float = tuning.culvert_length
	var wide: float = tuning.culvert_width
	var roof: float = tuning.culvert_height
	var top: float = roof + SLAB
	var outer: float = wide + WALL
	var curb: float = tuning.curb_height
	var pieces: int = maxi(int(ceilf(length / PIECE)), 1)

	var concrete: ShaderMaterial = ShaderMaterial.new()
	concrete.shader = preload("res://sewer/concrete.gdshader")
	concrete.set_shader_parameter(&"bricks", 0.0)
	concrete.set_shader_parameter(&"wet", 0.6)
	Textures.give(concrete, "grain", "concrete_wall_007")
	concrete.set_shader_parameter(&"grain_size", 1.2)
	concrete.set_shader_parameter(&"grain_mean", 0.226)
	var apron: ShaderMaterial = ShaderMaterial.new()
	apron.shader = preload("res://sewer/concrete.gdshader")
	apron.set_shader_parameter(&"bricks", 0.0)
	apron.set_shader_parameter(&"wet", 0.25)
	Textures.give(apron, "grain", "concrete_wall_007")
	apron.set_shader_parameter(&"grain_size", 1.2)
	apron.set_shader_parameter(&"grain_mean", 0.226)
	apron.set_shader_parameter(&"concrete_color", Color(0.5, 0.5, 0.48))
	apron.set_shader_parameter(&"slime_color", Color(0.3, 0.32, 0.27))

	var inside: SurfaceTool = SurfaceTool.new()
	inside.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outside: SurfaceTool = SurfaceTool.new()
	outside.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces: PackedVector3Array = PackedVector3Array()
	for piece: int in pieces:
		var a: float = length * float(piece) / float(pieces)
		var b: float = length * float(piece + 1) / float(pieces)
		var within: Vector3 = _at((a + b) * 0.5, wide * 0.5, roof * 0.5)
		var above: Vector3 = _at((a + b) * 0.5, wide * 0.5, top + 2.0)
		var road: Vector3 = _at((a + b) * 0.5, outer + 2.0, top + 1.0)
		var foot: float = street.profile_height(wide)
		var foot_out: float = street.profile_height(outer)
		var ramp_foot: float = street.profile_height(outer + RAMP)
		# Seen from inside: the outer wall, the wall above the curb, the roof.
		_quad(inside, faces, _at(a, wide, foot - 0.02), _at(b, wide, foot - 0.02), _at(b, wide, roof), _at(a, wide, roof), within)
		_quad(inside, faces, _at(a, 0.0, curb - 0.01), _at(b, 0.0, curb - 0.01), _at(b, 0.0, roof), _at(a, 0.0, roof), within)
		_quad(inside, faces, _at(a, 0.0, roof), _at(b, 0.0, roof), _at(b, wide, roof), _at(a, wide, roof), within)
		# Seen from outside: the top, the ramp down to the road, the step up from the sidewalk.
		_quad(outside, faces, _at(a, -BACK, top), _at(b, -BACK, top), _at(b, outer, top), _at(a, outer, top), above)
		_quad(outside, faces, _at(a, outer, top), _at(b, outer, top), _at(b, outer + RAMP, ramp_foot), _at(a, outer + RAMP, ramp_foot), road)
		_quad(outside, faces, _at(a, -BACK, curb), _at(b, -BACK, curb), _at(b, -BACK, top), _at(a, -BACK, top), _at((a + b) * 0.5, -BACK - 2.0, top))
		# Unused in the look, but a boat washed onto the road must not get under the ramp.
		faces.append_array(PackedVector3Array([_at(a, outer, foot_out), _at(b, outer, foot_out), _at(b, outer, top)]))
	# The two ends: a headwall round a square mouth.
	for end: float in [0.0, length]:
		var from: Vector3 = _at(end + (-2.0 if end == 0.0 else 2.0), wide * 0.5, roof)
		var foot: float = street.profile_height(wide)
		var foot_out: float = street.profile_height(outer)
		var ramp_foot: float = street.profile_height(outer + RAMP)
		# Over the mouth, the end of the outer wall, the end of the slab on the sidewalk, the side of the ramp.
		_quad(outside, faces, _at(end, 0.0, roof), _at(end, outer, roof), _at(end, outer, top), _at(end, 0.0, top), from)
		_quad(outside, faces, _at(end, wide, foot - 0.02), _at(end, outer, foot_out - 0.02), _at(end, outer, roof), _at(end, wide, roof), from)
		_quad(outside, faces, _at(end, -BACK, curb), _at(end, 0.0, curb), _at(end, 0.0, top), _at(end, -BACK, top), from)
		for corner: Vector3 in (
			[_at(end, outer, foot_out - 0.02), _at(end, outer + RAMP, ramp_foot), _at(end, outer, top)] if end == 0.0
			else [_at(end, outer, foot_out - 0.02), _at(end, outer, top), _at(end, outer + RAMP, ramp_foot)]
		):
			outside.add_vertex(corner)
	inside.generate_normals()
	inside.set_material(concrete)
	outside.generate_normals()
	outside.set_material(apron)
	var shell: MeshInstance3D = MeshInstance3D.new()
	shell.mesh = outside.commit(inside.commit())
	# Its own faces are one sided, and the sun must not get through the roof.
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(shell)

	var body: StaticBody3D = StaticBody3D.new()
	var solid: CollisionShape3D = CollisionShape3D.new()
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	solid.shape = shape
	body.add_child(solid)
	add_child(body)

	# No sky in here: it is as dark as the daylight from the two ends leaves it.
	var along: Vector3 = (_at(length, 0.0, 0.0) - _at(0.0, 0.0, 0.0)).normalized()
	var across: Vector3 = (_at(length * 0.5, 1.0, 0.0) - _at(length * 0.5, 0.0, 0.0)).normalized()
	var dark: ReflectionProbe = ReflectionProbe.new()
	dark.interior = true
	dark.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	dark.ambient_color = Color(0.2, 0.235, 0.27)
	dark.update_mode = ReflectionProbe.UPDATE_ONCE
	dark.enable_shadows = false
	dark.blend_distance = 0.1
	# From behind the curb to the outside of the outer wall, floor to slab, end to end.
	dark.size = Vector3(wide + 0.5, roof + 0.4, length - 0.2)
	dark.transform = Transform3D(
		Basis(across, across.cross(-along).normalized(), -along).orthonormalized(), _at(length * 0.5, wide * 0.5 - 0.1, roof * 0.5)
	)
	add_child(dark)
	for end: float in [0.3, length - 0.3]:
		var day: OmniLight3D = OmniLight3D.new()
		day.light_color = Color(0.78, 0.86, 0.96)
		day.light_energy = 0.7
		day.omni_range = 2.2
		day.omni_attenuation = 1.2
		day.shadow_enabled = false
		day.position = _at(end, wide * 0.5, roof * 0.75)
		add_child(day)

	# Half way along, a grate in the road above lets a little light and a lot of water down.
	var shaft: SpotLight3D = SpotLight3D.new()
	shaft.light_color = Color(0.8, 0.9, 1.0)
	shaft.light_energy = 2.2
	shaft.spot_range = roof * 2.2
	shaft.spot_angle = 34.0
	shaft.shadow_enabled = false
	shaft.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), _at(length * 0.5, wide * 0.55, roof - 0.005))
	add_child(shaft)
	var drips: SurfaceTool = SurfaceTool.new()
	drips.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p0: Vector3 = _at(length * 0.5, wide * 0.3, roof)
	var p1: Vector3 = _at(length * 0.5, wide * 0.8, roof)
	var p2: Vector3 = _at(length * 0.5 + 0.03, wide * 0.8, 0.02)
	var p3: Vector3 = _at(length * 0.5 + 0.03, wide * 0.3, 0.02)
	for corner: Array in [[p0, 0.0, 0.0], [p1, 1.0, 0.0], [p2, 1.0, 1.0], [p0, 0.0, 0.0], [p2, 1.0, 1.0], [p3, 0.0, 1.0]]:
		drips.set_uv(Vector2(corner[1] as float, corner[2] as float))
		drips.add_vertex(corner[0] as Vector3)
	drips.generate_normals()
	var pour: ShaderMaterial = ShaderMaterial.new()
	pour.shader = preload("res://sewer/falling_water.gdshader")
	pour.set_shader_parameter(&"amount", 0.45)
	drips.set_material(pour)
	var curtain: MeshInstance3D = MeshInstance3D.new()
	curtain.mesh = drips.commit()
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(curtain)
	var bars: StandardMaterial3D = StandardMaterial3D.new()
	bars.albedo_color = Color(0.03, 0.03, 0.03)
	for bar: int in 5:
		var rod: BoxMesh = BoxMesh.new()
		rod.size = Vector3(0.012, 0.01, 0.2)
		rod.material = bars
		var grate: MeshInstance3D = MeshInstance3D.new()
		grate.mesh = rod
		grate.position = _at(length * 0.5, wide * (0.32 + 0.11 * float(bar)), roof - 0.004)
		add_child(grate)

	# Two small eyes on a ledge near the far end.
	var glint: StandardMaterial3D = StandardMaterial3D.new()
	glint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glint.albedo_color = Color(1.0, 0.9, 0.45)
	for side: float in [-0.011, 0.011]:
		var ball: SphereMesh = SphereMesh.new()
		ball.radius = 0.0045
		ball.height = 0.009
		ball.material = glint
		var eye: MeshInstance3D = MeshInstance3D.new()
		eye.mesh = ball
		eye.position = _at(length * 0.78 + side, 0.012, curb + 0.022)
		add_child(eye)
		_eyes.append(eye)


## A four-cornered face to be seen from [param seen_from], and solid.
func _quad(
	surface: SurfaceTool, faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, seen_from: Vector3
) -> void:
	var corners: Array[Vector3] = [a, b, c, a, c, d]
	if (c - a).cross(b - a).dot(seen_from - a) < 0.0:
		corners = [a, c, b, a, d, c]
	for corner: Vector3 in corners:
		surface.add_vertex(corner)
		faces.append(corner)
