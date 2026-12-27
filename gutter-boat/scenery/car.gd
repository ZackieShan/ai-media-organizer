class_name Car
extends Node3D
## A car that drives down the street every so often. From where the kid
## crouches it is enormous. Its near wheels run through the wet at the edge
## of the road and push that water toward the gutter. The surge can slam
## the boat into the curb, wash it up onto the sidewalk, or drag it out onto
## the road as the wave runs back.
##
## The spray you see comes from the same place. The deeper the water its
## near wheels meet, the bigger the sheet they throw toward the curb and
## the taller the tail off the tread behind. Every wheel on a wet road
## lifts a mist, which hangs behind the car and blows away on the wind.

const COLORS: Array[Color] = [
	Color(0.9, 0.28, 0.22), Color(0.98, 0.78, 0.2), Color(0.25, 0.6, 0.85),
	Color(0.36, 0.72, 0.45), Color(0.93, 0.93, 0.9), Color(0.95, 0.55, 0.7),
]
const LENGTH: float = 3.9
const WIDTH: float = 1.7
const WHEELBASE: float = 2.5
const TRACK: float = 1.5
const WHEEL_RADIUS: float = 0.31

## A car has turned into the street.
signal coming

@export var tuning: Tuning
@export var street: Street
@export var flow: FlowField
@export var storm: Storm

## Distance along the street of the middle of the car.
var _distance: float = 0.0
## How far out from the curb its near wheels run.
var _wheel_offset: float = 1.0
var _driving: bool = false
var _wait: float = 0.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _paint: StandardMaterial3D = null
## The paint of a one-piece generated car, which is a shader of its own.
var _whole_paint: ShaderMaterial = null
## Thrown sideways by the near front wheel, thrown up behind both near
## wheels, and the mist behind all four.
var _sheet: GPUParticles3D = null
var _sheet_mist: GPUParticles3D = null
var _tails: Array[GPUParticles3D] = []
var _mists: Array[GPUParticles3D] = []
var _wheels: Array[MeshInstance3D] = []


func _ready() -> void:
	_random.seed = 77
	_build()
	visible = false
	_wait = tuning.car_first_wait


func _physics_process(delta: float) -> void:
	if not _driving:
		_wait -= delta
		if _wait <= 0.0 and tuning.car_gap_max > 0.0:
			drive_by(_random.randf_range(tuning.car_wheel_near, tuning.car_wheel_far))
		return
	_distance += tuning.car_speed * delta
	_place()
	for wheel: MeshInstance3D in _wheels:
		wheel.rotate_object_local(Vector3.RIGHT, -tuning.car_speed * delta / WHEEL_RADIUS)
	_splash()
	if _distance > street.length + 15.0:
		_driving = false
		visible = false
		_spray_stops()
		_wait = _random.randf_range(tuning.car_gap_min, tuning.car_gap_max)


## The leading wheel can hit the leaves directly. A near miss needs water
## under the tyre and enough sideways reach to throw it across the pile.
func hits_dam(at: float, half_length: float, width: float, delta: float) -> bool:
	if not _driving:
		return false
	var front: float = _distance + WHEELBASE * 0.5
	if front < at - half_length or front - tuning.car_speed * delta > at + half_length:
		return false
	if _wheel_offset - (WIDTH - TRACK) * 0.5 <= width:
		return true
	return (_wheel_offset - width < tuning.car_splash_throw
		and tuning.car_splash_speed > 0.0 and tuning.car_splash_water > 0.0
		and flow.sample_course(at - half_length - 0.1, _wheel_offset).depth > 0.0015)


func is_driving() -> bool:
	return _driving


## Sends a car down the street now, with its near wheels this far from the curb.
func drive_by(wheel_offset: float, from_distance: float = -15.0) -> void:
	coming.emit()
	_wheel_offset = wheel_offset
	_distance = from_distance
	_driving = true
	var color: Color = COLORS[_random.randi() % COLORS.size()]
	if _whole_paint != null:
		_whole_paint.set_shader_parameter(&"paint", color)
	else:
		_paint.albedo_color = color
	_place()
	reset_physics_interpolation()
	visible = true


func _place() -> void:
	var on_street: float = clampf(_distance, 0.0, street.length)
	var along: Vector3 = street.tangent_at(on_street)
	var across: Vector3 = street.road_dir_at(on_street)
	var middle: float = _wheel_offset + TRACK * 0.5
	var ground: Vector3 = street.to_world(on_street, middle, street.profile_height(middle))
	# Before the top of the block and past the bottom, carry straight on.
	ground += along * (_distance - on_street)
	global_transform = Transform3D(Basis(across, across.cross(-along), -along), ground)


## What the near wheels do to the water this tick.
func _splash() -> void:
	var wet: float = lerpf(tuning.car_splash_dry, 1.0, storm.intensity)
	var toward_curb: Vector2 = Vector2(tuning.car_speed * tuning.car_drag_along, -tuning.car_splash_speed)
	var front: float = _distance + WHEELBASE * 0.5
	var on_street: bool = front > 0.0 and front < street.length
	if not on_street:
		_spray_stops()
		return
	var available := flow.sample_course(front, _wheel_offset).depth
	_spray_from(front, wet, available)
	# Where a tyre meets standing water it shoves it aside.
	flow.disturb(Vector2(front, _wheel_offset), Vector2(0.3, 0.14), 0.0, toward_curb, tuning.car_shove)
	flow.disturb(
		Vector2(front - WHEELBASE, _wheel_offset), Vector2(0.3, 0.14), 0.0, toward_curb, tuning.car_shove * 0.5
	)
	# A sheet transfers momentum to the water along its path. Treat
	# splash_water as a peak depth flux, so flux / depth is the rate
	# of relaxation toward the tyre jet. A dry road supplies no jet.
	# The resolved front wheel and its spray share one water budget.
	var entrained := minf(tuning.car_splash_water * wet, available * tuning.car_shove)
	if entrained <= 0.0:
		return
	var throw: float = minf(tuning.car_splash_throw, _wheel_offset - 0.1)
	flow.disturb(
		Vector2(front - 0.25, _wheel_offset - throw * 0.5),
		Vector2(0.45, throw * 0.5),
		0.0,
		toward_curb,
		entrained / maxf(0.01, available),
	)


## Sets how much every wheel is throwing up, from the water under it.
func _spray_from(front: float, wet: float, available: float) -> void:
	# How much standing water each near wheel is meeting.
	var deep_front: float = smoothstep(0.0015, 0.02, available)
	var deep_back: float = smoothstep(0.0015, 0.02, flow.sample_course(front - WHEELBASE, _wheel_offset).depth)
	_sheet.emitting = deep_front > 0.02
	_sheet.amount_ratio = deep_front
	_sheet_mist.emitting = deep_front > 0.02
	_sheet_mist.amount_ratio = deep_front
	var sheet: ParticleProcessMaterial = Spray.flight(_sheet)
	sheet.initial_velocity_min = tuning.car_speed * 0.18
	sheet.initial_velocity_max = tuning.car_speed * (0.3 + 0.25 * deep_front)
	var depths: Array[float] = [deep_front, deep_back]
	for index: int in _tails.size():
		var tail: GPUParticles3D = _tails[index]
		# Even a road that is only wet gives the tread something to throw.
		var share: float = maxf(depths[index], wet * 0.15)
		tail.emitting = true
		tail.amount_ratio = share
		var path: ParticleProcessMaterial = Spray.flight(tail)
		path.initial_velocity_max = tuning.car_speed * (0.12 + 0.3 * share)
	var air: Vector3 = flow.air_velocity(global_position + Vector3.UP * 0.4)
	for index: int in _mists.size():
		var mist: GPUParticles3D = _mists[index]
		mist.emitting = true
		# The near wheels (the first two) are in the gutter's water.
		mist.amount_ratio = clampf((depths[index] if index < 2 else 0.0) + wet * 0.35, 0.05, 1.0)
		Spray.blow(mist, air)
	Spray.blow(_sheet_mist, air)


func _spray_stops() -> void:
	_sheet.emitting = false
	_sheet_mist.emitting = false
	for spray: GPUParticles3D in _tails + _mists:
		spray.emitting = false


func _build() -> void:
	# The body and the wheels are modelled in Blender. Forward is -Z, the
	# way the water runs. X is out toward the far side.
	var body: MeshInstance3D = Props.instance(&"car_body")
	var whole: bool = Props.has_generated(&"car_body")
	if whole:
		# A generated car is one piece, wheels and all, and white: a shader paints its bodywork only.
		_whole_paint = Props.car_paint(&"car_body", Color.WHITE)
		if _whole_paint != null:
			body.set_surface_override_material(0, _whole_paint)
		else:
			_paint = Props.tinted(&"car_body", Color.WHITE)
			body.set_surface_override_material(0, _paint)
	else:
		_paint = Props.material(&"car_body", "paint")
		Props.paint(body, "paint", _paint)
	add_child(body)
	for side: float in ([] if whole else [-1.0, 1.0]):
		for end: float in [-1.0, 1.0]:
			var wheel: MeshInstance3D = Props.instance(&"car_wheel")
			# The wheel model is one unit across each way, its axle along X.
			wheel.scale = Vector3(0.2, WHEEL_RADIUS, WHEEL_RADIUS)
			wheel.position = Vector3(side * TRACK * 0.5, WHEEL_RADIUS, end * WHEELBASE * 0.5)
			add_child(wheel)
			_wheels.append(wheel)

	# The sheet the near front wheel throws out sideways, mostly toward the curb.
	_sheet = Spray.drops(1100, 0.6, 0.006)
	_sheet.position = Vector3(-TRACK * 0.5 - 0.1, 0.04, -WHEELBASE * 0.5 - 0.1)
	var sheet: ParticleProcessMaterial = Spray.flight(_sheet)
	sheet.direction = Vector3(-1.0, 0.5, -0.45)
	sheet.spread = 24.0
	sheet.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sheet.emission_box_extents = Vector3(0.04, 0.02, 0.22)
	add_child(_sheet)
	# The fine part of that sheet, which hangs where the drops flew.
	_sheet_mist = Spray.mist(90, 1.2, 0.12, 5.0, 0.2)
	_sheet_mist.position = _sheet.position
	var fine: ParticleProcessMaterial = Spray.flight(_sheet_mist)
	fine.direction = Vector3(-1.0, 0.6, -0.3)
	fine.spread = 30.0
	fine.initial_velocity_min = 1.0
	fine.initial_velocity_max = 3.5
	fine.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fine.emission_box_extents = Vector3(0.04, 0.02, 0.22)
	add_child(_sheet_mist)
	for end: float in [-1.0, 1.0]:
		# What the tread carries round and lets go of behind the wheel. To
		# someone standing in the street that goes mostly up.
		var tail: GPUParticles3D = Spray.drops(360, 0.5, 0.005)
		tail.position = Vector3(-TRACK * 0.5, 0.08, end * WHEELBASE * 0.5 + WHEEL_RADIUS * 0.8)
		var path: ParticleProcessMaterial = Spray.flight(tail)
		path.direction = Vector3(0.0, 1.0, -0.35)
		path.spread = 28.0
		path.initial_velocity_min = 0.4
		path.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		path.emission_box_extents = Vector3(0.08, 0.02, 0.05)
		add_child(tail)
		_tails.append(tail)
	for side: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			var mist: GPUParticles3D = Spray.mist(70, 1.6, 0.16, 5.0, 0.17)
			mist.position = Vector3(side * TRACK * 0.5, 0.15, end * WHEELBASE * 0.5 + WHEEL_RADIUS)
			var drift: ParticleProcessMaterial = Spray.flight(mist)
			drift.direction = Vector3(side * 0.3, 1.0, -0.6)
			drift.spread = 40.0
			drift.initial_velocity_min = 0.3
			drift.initial_velocity_max = 1.6
			drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
			drift.emission_box_extents = Vector3(0.1, 0.05, 0.1)
			add_child(mist)
			_mists.append(mist)
