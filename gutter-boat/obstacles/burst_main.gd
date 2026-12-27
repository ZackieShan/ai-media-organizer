class_name BurstMain
extends FlowObstacle
## A burst water main out in the road. The road has heaved up and cracked
## over the pipe, and a little way into the storm the pipe lets go: a
## gush that throws water up and outward, then a boil that throbs for the
## rest of the day whatever the weather. The water runs down the camber
## into the gutter as a wide sheet, coming at the boat from the road side,
## and each throb sends a ripple ahead of it.

const ASPHALT: Color = Color(0.12, 0.12, 0.14)
const WATER: Color = Color(0.8, 0.92, 0.97, 0.7)
const SLABS: int = 7

@export var flow: FlowField
@export var storm: Storm

## True once the pipe has let go.
var has_burst: bool = false

var _dome: MeshInstance3D = null
var _age: float = 0.0
## Seconds since it let go.
var _running: float = 0.0
## How hard it is coming out right now, as a multiple of its settled flow.
var _gush: float = 0.0
var _fall: Fall = Fall.new()
var _spout: GPUParticles3D = null
var _mist: GPUParticles3D = null


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ground: float = street.profile_height(tuning.main_offset)
	global_transform = Transform3D(
		Basis.looking_at(-street.tangent_at(distance()), Vector3.UP),
		street.to_world(distance(), tuning.main_offset, ground),
	)
	var road: StandardMaterial3D = StandardMaterial3D.new()
	road.albedo_color = ASPHALT
	road.roughness = 0.9
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 9
	# Broken slabs of road, tipped up round the break.
	for index: int in SLABS:
		var angle: float = TAU * float(index) / float(SLABS) + random.randf_range(-0.2, 0.2)
		var out: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var slab: BoxMesh = BoxMesh.new()
		slab.size = Vector3(random.randf_range(0.1, 0.16), 0.03, random.randf_range(0.09, 0.14))
		slab.material = road
		var piece: MeshInstance3D = MeshInstance3D.new()
		var broken: bool = Props.has_generated(&"road_slab")
		piece.mesh = Props.mesh(&"road_slab") if broken else slab
		var tipped: Basis = Basis(Vector3.UP, -angle) * Basis(Vector3.BACK, random.randf_range(0.2, 0.5))
		if broken:
			# Each a quarter turn on from the last, so they do not match.
			tipped = tipped * Basis(Vector3.UP, PI * 0.5 * float(index % 4)) * Basis.from_scale(Vector3.ONE * slab.size.x / 0.14)
		piece.transform = Transform3D(tipped, out * tuning.main_radius * 0.8 + Vector3.UP * 0.012)
		add_child(piece)
	var swell: SphereMesh = SphereMesh.new()
	swell.radius = tuning.main_radius * 0.55
	swell.height = 0.07
	swell.is_hemisphere = true
	swell.radial_segments = 16
	swell.rings = 6
	var look: StandardMaterial3D = StandardMaterial3D.new()
	look.albedo_color = WATER
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.roughness = 0.05
	swell.material = look
	_dome = MeshInstance3D.new()
	_dome.mesh = swell
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dome.visible = false
	add_child(_dome)
	# Water thrown up out of the break, and the mist off it.
	_spout = Spray.drops(500, 0.6, 0.006)
	var spout: ParticleProcessMaterial = Spray.flight(_spout)
	spout.direction = Vector3.UP
	spout.spread = 38.0
	spout.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	spout.emission_sphere_radius = tuning.main_radius * 0.3
	_spout.position = Vector3(0.0, 0.03, 0.0)
	add_child(_spout)
	_mist = Spray.mist(40, 1.6, 0.12, 4.0, 0.25)
	var mist: ParticleProcessMaterial = Spray.flight(_mist)
	mist.direction = Vector3.UP
	mist.spread = 70.0
	mist.initial_velocity_min = 0.2
	mist.initial_velocity_max = 0.9
	_mist.position = Vector3(0.0, 0.1, 0.0)
	add_child(_mist)
	_fall.centre = Vector2(distance(), tuning.main_offset)
	_fall.reach = Vector2(tuning.main_radius, tuning.main_radius) * 0.7
	_fall.strength = 0.0
	if flow != null:
		flow.add_fall(_fall)
	if storm != null:
		storm.ended.connect(func() -> void: has_burst = false)


func _exit_tree() -> void:
	if flow != null:
		flow.remove_fall(_fall)


func _physics_process(delta: float) -> void:
	if flow == null or storm == null:
		return
	# It lets go a little way into the storm, or at once if the storm is being held still.
	if not has_burst and (not storm.auto or storm.elapsed >= tuning.storm_length * tuning.main_burst_at):
		has_burst = true
		_running = 0.0
	if has_burst and storm.auto and storm.elapsed < tuning.storm_length * tuning.main_burst_at * 0.5:
		# A new day: the road is only cracked again.
		has_burst = false
	if not has_burst:
		_gush = 0.0
		_fall.strength = 0.0
		return
	_running += delta
	var first: float = 1.0 + (tuning.main_gush - 1.0) * exp(-_running / tuning.main_gush_time * 3.0)
	var throb: float = 1.0 + tuning.main_throb * (0.6 * sin(_running * 2.3) + 0.4 * sin(_running * 5.9 + 1.0))
	_gush = first * throb * minf(_running / 0.4, 1.0)
	var patch: Vector2 = _fall.reach
	var rate: float = tuning.main_flow * 0.001 * _gush * 3.0 / (PI * patch.x * patch.y)
	var speed: float = tuning.main_speed * sqrt(_gush)
	flow.disturb(_fall.centre, patch, rate, Vector2.ZERO, 0.0, speed)
	# Anything floating over the break is lifted on the boil.
	_fall.flow = tuning.main_flow * 0.001 * _gush
	_fall.velocity = Vector3.UP * speed
	_fall.strength = 1.0


func _process(delta: float) -> void:
	# The water wells and shudders, higher the harder it is coming.
	_age += delta
	_dome.visible = _gush > 0.02
	_spout.emitting = _gush > 0.1
	_mist.emitting = _gush > 0.1
	if not _dome.visible:
		return
	var throb: float = _gush * (1.0 + 0.18 * sin(_age * 9.0) + 0.1 * sin(_age * 23.0))
	_dome.scale = Vector3(1.0 + 0.05 * sin(_age * 13.0), throb, 1.0 + 0.05 * cos(_age * 11.0))
	_spout.amount_ratio = clampf(_gush / tuning.main_gush, 0.15, 1.0)
	var spout: ParticleProcessMaterial = Spray.flight(_spout)
	var speed: float = tuning.main_speed * sqrt(_gush)
	spout.initial_velocity_min = speed * 0.7
	spout.initial_velocity_max = speed * 1.6
	if flow != null:
		Spray.blow(_mist, flow.air_velocity(_mist.global_position + Vector3.UP * 0.2))


func distance() -> float:
	return tuning.main_distance


func reach_upstream() -> float:
	return tuning.main_radius * 1.6


func reach_downstream() -> float:
	return tuning.main_radius * 1.6


func shape_bed(along: float, offset: float, cell: BedCell) -> void:
	var side: float = offset - tuning.main_offset
	var from_middle: float = sqrt(along * along + side * side) / tuning.main_radius
	if from_middle >= 1.5:
		return
	# The road is heaved up in a ring round the break and broken rough.
	cell.rise += tuning.main_heave * bump(from_middle, 0.85, 0.6) * (0.6 + 0.8 * grit(along, offset))
	cell.roughness = maxf(cell.roughness, 0.05)
