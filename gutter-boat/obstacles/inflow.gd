class_name Inflow
extends FlowObstacle
## Water joining the gutter from the curb side. A garden hose somebody left
## running gives the same small stream whatever the weather, so it matters
## most when the rain has nearly stopped. A pipe through the curb carries
## roof water, so it gushes in a downpour and drips in a drizzle. Both are
## real water poured into the gutter where the stream lands, arriving at the
## speed it left the hose or pipe at. It shoves the current out from the
## curb, spreads outward from where it strikes, makes the gutter deeper
## from there on down, and knocks about any boat that sails under it.

enum Kind { HOSE, CURB_PIPE }

const HOSE_GREEN: Color = Color(0.08, 0.3, 0.12)
## A garden hose is about an inch across.
const HOSE_RADIUS: float = 0.012
const HOSE_SIDES: int = 12
const HOSE_STEPS: int = 10
const BRASS: Color = Color(0.7, 0.52, 0.2)
const PIPE_DARK: Color = Color(0.02, 0.02, 0.03)
## Inside radius of the pipe through the curb.
const PIPE_BORE: float = 0.04

@export var kind: Kind = Kind.HOSE
@export var storm: Storm
@export var flow: FlowField

## How hard the water is coming out, from 0 to 1.
var _gush: float = -1.0
var _stream: MeshInstance3D = null
var _look: ShaderMaterial = null
## Where the water leaves the hose or pipe, in this node's own space.
var _mouth: Vector3 = Vector3.ZERO
## The stream as it strikes whatever is floating where it lands.
var _fall: Fall = Fall.new()
var _splash: GPUParticles3D = null
var _mist: GPUParticles3D = null


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var along: Vector3 = street.tangent_at(distance())
	var across: Vector3 = street.road_dir_at(distance())
	# Local X runs out across the gutter, local Z points upstream.
	global_transform = Transform3D(Basis(across, Vector3.UP, -along), street.to_world(distance(), 0.0))
	if kind == Kind.HOSE:
		_build_hose()
	else:
		_build_pipe()
	_stream = MeshInstance3D.new()
	# A plain tube, which its shader bends along the way the water falls.
	var water: CylinderMesh = CylinderMesh.new()
	water.top_radius = 1.0
	water.bottom_radius = 1.0
	water.height = 1.0
	water.radial_segments = 24
	water.rings = 28
	water.cap_top = false
	water.cap_bottom = false
	_look = ShaderMaterial.new()
	_look.shader = preload("res://effects/pour.gdshader")
	_look.set_shader_parameter(&"grain", Spray.grain())
	_stream.mesh = water
	_stream.material_override = _look
	_stream.custom_aabb = AABB(Vector3(-0.2, -0.6, -0.3), Vector3(1.6, 0.9, 0.6))
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stream)
	# Where it lands it throws up drops and a little mist.
	var big: float = 1.0 if kind == Kind.CURB_PIPE else 0.4
	_splash = Spray.drops(int(340.0 * big), 0.32, 0.0032)
	var splash: ParticleProcessMaterial = Spray.flight(_splash)
	splash.direction = Vector3(0.5, 1.0, 0.0)
	splash.spread = 55.0
	splash.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	splash.emission_sphere_radius = 0.03 * big + 0.01
	add_child(_splash)
	# Only a breath of it. A thick cloud here hid any boat going by.
	_mist = Spray.mist(int(10.0 * big), 0.9, 0.04 * big + 0.01, 3.5, 0.07)
	var mist: ParticleProcessMaterial = Spray.flight(_mist)
	mist.direction = Vector3(0.3, 1.0, 0.0)
	mist.spread = 60.0
	mist.initial_velocity_min = 0.1
	mist.initial_velocity_max = 0.5
	add_child(_mist)
	var across_world: Vector3 = street.road_dir_at(distance())
	_fall.centre = Vector2(distance(), _landing_offset())
	_fall.reach = _landing_reach()
	_fall.velocity = across_world * _jet_speed() + Vector3.DOWN * _strike_speed()
	if flow != null:
		flow.add_fall(_fall)
	_set_gush(_strength())


func _exit_tree() -> void:
	if flow != null:
		flow.remove_fall(_fall)


func _process(_delta: float) -> void:
	var strength: float = _strength()
	if absf(strength - _gush) > 0.04:
		_set_gush(strength)


func distance() -> float:
	return tuning.hose_distance if kind == Kind.HOSE else tuning.pipe_distance


func reach_upstream() -> float:
	return 0.1


func reach_downstream() -> float:
	return 0.5


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	# The patch of gutter the stream lands on: most in the middle, fading to its edge.
	var reach: Vector2 = _landing_reach()
	var from_middle: Vector2 = Vector2(along, offset - _landing_offset())
	var from_centre: Vector2 = from_middle / reach
	var inside: float = maxf(1.0 - from_centre.length_squared(), 0.0)
	if inside <= 0.0:
		return
	var rate: float = _flow() * 3.0 / (PI * reach.x * reach.y) * inside * inside
	if kind == Kind.HOSE:
		cell.source += rate
	else:
		cell.storm_source += rate
	# It arrives going out from the curb, and what fell spreads every way from the middle.
	cell.push = Vector2(0.0, _jet_speed())
	if from_centre.length() > 0.001:
		cell.push += from_middle.normalized() * _strike_speed() * tuning.fall_spread * minf(from_centre.length() * 2.0, 1.0)


## How much water it gives at its fullest, in cubic metres a second.
func _flow() -> float:
	return (tuning.hose_flow if kind == Kind.HOSE else tuning.pipe_flow) * 0.001


## How fast the water leaves the mouth.
func _jet_speed() -> float:
	return tuning.hose_speed if kind == Kind.HOSE else tuning.pipe_speed


## How long the water is in the air between the mouth and the gutter.
func _air_time() -> float:
	var drop: float = _mouth.y - street.profile_height(_mouth.x + 0.15)
	return sqrt(2.0 * maxf(drop, 0.02) / 9.81)


## How fast it is falling when it strikes.
func _strike_speed() -> float:
	return 9.81 * _air_time()


## How far out from the curb it lands when it is running full.
func _landing_offset() -> float:
	return _mouth.x + _jet_speed() * _air_time()


## How far the landing reaches along the street and across it: a few times
## the width of the stream, and never less than the water can resolve.
func _landing_reach() -> Vector2:
	var stream: float = sqrt(_flow() / (PI * _jet_speed())) * 4.0
	return Vector2(maxf(stream, FlowField.CELL_ALONG * 1.6), maxf(stream, FlowField.CELL_ACROSS * 2.2))


func _strength() -> float:
	if kind == Kind.HOSE or storm == null or tuning.pipe_steady:
		return 1.0
	return storm.intensity


func _set_gush(strength: float) -> void:
	_gush = strength
	_stream.visible = strength > 0.05
	_fall.strength = strength if strength > 0.05 else 0.0
	_splash.emitting = strength > 0.15
	_mist.emitting = strength > 0.15
	_splash.amount_ratio = clampf(strength, 0.1, 1.0)
	# A rope of falling water from the mouth to where it lands in the gutter.
	# A weaker flow leaves slower and lands nearer the curb.
	var throw: float = _jet_speed() * _air_time() * (1.0 if kind == Kind.HOSE else lerpf(0.4, 1.0, strength))
	var landing: Vector3 = Vector3(_mouth.x + throw, street.profile_height(_mouth.x + throw), _mouth.z)
	_splash.position = landing + Vector3(0.0, 0.02, 0.0)
	_mist.position = landing + Vector3(0.0, 0.05, 0.0)
	var splash: ParticleProcessMaterial = Spray.flight(_splash)
	splash.initial_velocity_min = _strike_speed() * 0.25
	splash.initial_velocity_max = _strike_speed() * 0.6
	# The less there is, the narrower the tongue it leaves in, and the lower it lies in the pipe.
	var bore: float = HOSE_RADIUS if kind == Kind.HOSE else PIPE_BORE
	var section: float = minf(_flow() * maxf(strength, 0.1) / _jet_speed(), PI * bore * bore * 0.9)
	var wide: float = bore * (0.95 if kind == Kind.HOSE else lerpf(0.5, 0.92, clampf(strength, 0.0, 1.0)))
	var thick: float = section / (PI * wide)
	var lies: float = 0.0 if kind == Kind.HOSE else maxf(sqrt(maxf(bore * bore - wide * wide * 0.8, 0.0)) - thick * 0.5, 0.0)
	_stream.position = _mouth + Vector3(-0.012, -lies, 0.0)
	_look.set_shader_parameter(&"reach", throw + 0.012)
	_look.set_shader_parameter(&"drop", maxf(_mouth.y - lies - landing.y, 0.02))
	_look.set_shader_parameter(&"speed", throw / maxf(_air_time(), 0.01))
	_look.set_shader_parameter(&"section", section)
	_look.set_shader_parameter(&"half_width", wide)


## A green hose trailing in from the lawn, across the sidewalk and over the curb.
func _build_hose() -> void:
	var top: float = tuning.curb_height + HOSE_RADIUS
	var route: Array[Vector3] = [
		Vector3(-tuning.sidewalk_width - 1.6, top + 0.06, 0.9),
		Vector3(-tuning.sidewalk_width - 0.2, top, 0.2),
		Vector3(-1.0, top, 0.5),
		Vector3(-0.45, top, -0.1),
		Vector3(-0.08, top, 0.0),
		Vector3(0.006, top + 0.002, 0.0),
		Vector3(0.05, top - 0.02, 0.0),
		Vector3(0.075, top - 0.055, 0.0),
	]
	var rubber: StandardMaterial3D = StandardMaterial3D.new()
	rubber.albedo_color = HOSE_GREEN
	rubber.roughness = 0.45
	_add_hose(route, HOSE_RADIUS, rubber)
	# The brass end: a collar crimped on the hose, a nut and the threaded mouth.
	var brass: StandardMaterial3D = StandardMaterial3D.new()
	brass.albedo_color = BRASS
	brass.roughness = 0.35
	brass.metallic = 0.85
	var end: Vector3 = route[route.size() - 1]
	var out: Vector3 = (end - route[route.size() - 2]).normalized()
	_add_tube(end - out * 0.02, end + out * 0.008, HOSE_RADIUS + 0.002, brass)
	_add_tube(end + out * 0.008, end + out * 0.018, HOSE_RADIUS + 0.005, brass, 6)
	_add_tube(end + out * 0.018, end + out * 0.034, HOSE_RADIUS + 0.001, brass)
	_mouth = end + out * 0.034


## A round pipe mouth in the face of the curb.
func _build_pipe() -> void:
	var height: float = tuning.curb_height * 0.6
	var dark: StandardMaterial3D = StandardMaterial3D.new()
	dark.albedo_color = PIPE_DARK
	dark.roughness = 1.0
	var rim: StandardMaterial3D = StandardMaterial3D.new()
	rim.albedo_color = Color(0.3, 0.3, 0.34)
	rim.roughness = 0.5
	if Props.has_generated(&"pipe_end"):
		# An old clay pipe, let into the curb with its lip standing out.
		var pipe: MeshInstance3D = Props.instance(&"pipe_end")
		pipe.position = Vector3(-0.018, height, 0.0)
		add_child(pipe)
		# The dark inside it, just in front of the face of the curb.
		_add_tube(Vector3(-0.01, height, 0.0), Vector3(0.005, height, 0.0), 0.043, dark)
		_mouth = Vector3(0.024, height, 0.0)
		return
	_add_tube(Vector3(-0.07, height, 0.0), Vector3(0.012, height, 0.0), 0.052, rim)
	_add_tube(Vector3(-0.06, height, 0.0), Vector3(0.016, height, 0.0), 0.04, dark)
	_mouth = Vector3(0.016, height, 0.0)


## One smooth length of hose laid through the points of [param route].
func _add_hose(route: Array[Vector3], radius: float, material: StandardMaterial3D) -> void:
	var line: PackedVector3Array = PackedVector3Array()
	for index: int in route.size() - 1:
		var before: Vector3 = route[maxi(index - 1, 0)]
		var after: Vector3 = route[mini(index + 2, route.size() - 1)]
		for step: int in HOSE_STEPS:
			var along: float = float(step) / float(HOSE_STEPS)
			line.append(route[index].cubic_interpolate(route[index + 1], before, after, along))
	line.append(route[route.size() - 1])
	# It lies on the sidewalk, however steep the street is and whichever way it bends.
	for index: int in line.size():
		var spot: Vector3 = line[index]
		if spot.x < 0.0:
			var paved: float = maxf(spot.x, -tuning.sidewalk_width)
			var ground: Vector3 = to_local(street.to_world(distance() - spot.z, paved, tuning.curb_height))
			var past: float = clampf((-tuning.sidewalk_width - spot.x) * 0.1, 0.0, 0.1)
			line[index].y = maxf(spot.y - tuning.curb_height, radius * 0.95) + ground.y + past
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	var outs: Array[PackedVector3Array] = []
	for index: int in line.size():
		var ahead: Vector3 = (line[mini(index + 1, line.size() - 1)] - line[maxi(index - 1, 0)]).normalized()
		var side: Vector3 = ahead.cross(Vector3.UP).normalized()
		var up: Vector3 = side.cross(ahead)
		var ring: PackedVector3Array = PackedVector3Array()
		var out: PackedVector3Array = PackedVector3Array()
		for step: int in HOSE_SIDES:
			var angle: float = TAU * float(step) / float(HOSE_SIDES)
			out.append(side * cos(angle) + up * sin(angle))
			ring.append(line[index] + out[step] * radius)
		rings.append(ring)
		outs.append(out)
	for index: int in rings.size() - 1:
		for step: int in HOSE_SIDES:
			var next: int = (step + 1) % HOSE_SIDES
			for corner: Vector2i in [
				Vector2i(index, step), Vector2i(index + 1, next), Vector2i(index + 1, step),
				Vector2i(index, step), Vector2i(index, next), Vector2i(index + 1, next),
			]:
				surface.set_normal(outs[corner.x][corner.y])
				surface.add_vertex(rings[corner.x][corner.y])
	surface.set_material(material)
	var hose: MeshInstance3D = MeshInstance3D.new()
	hose.mesh = surface.commit()
	add_child(hose)


func _add_tube(from: Vector3, to: Vector3, radius: float, material: StandardMaterial3D, sides: int = 20) -> void:
	var tube: MeshInstance3D = MeshInstance3D.new()
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = from.distance_to(to)
	mesh.radial_segments = sides
	mesh.rings = 1
	mesh.material = material
	tube.mesh = mesh
	var up: Vector3 = (to - from).normalized()
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
	tube.transform = Transform3D(Basis(side, up, side.cross(up)), (from + to) * 0.5)
	add_child(tube)
