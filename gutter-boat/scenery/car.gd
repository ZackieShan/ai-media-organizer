class_name Car
extends Node3D
## A car that drives down the street every so often. From where the kid
## crouches it is enormous. Its near wheels run through the wet at the edge
## of the road and throw it at the gutter: real water, moving fast, added to
## the simulation. What that does to a boat is up to the water. It may slam
## the boat into the curb, wash it up onto the sidewalk, or drag it out onto
## the road as the wave runs back.

const COLORS: Array[Color] = [
	Color(0.9, 0.28, 0.22), Color(0.98, 0.78, 0.2), Color(0.25, 0.6, 0.85),
	Color(0.36, 0.72, 0.45), Color(0.93, 0.93, 0.9), Color(0.95, 0.55, 0.7),
]
const LENGTH: float = 3.9
const WIDTH: float = 1.7
const WHEELBASE: float = 2.5
const TRACK: float = 1.5
const WHEEL_RADIUS: float = 0.31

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
var _spray: CPUParticles3D = null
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
		wheel.rotate_object_local(Vector3.UP, -tuning.car_speed * delta / WHEEL_RADIUS)
	_splash()
	if _distance > street.length + 15.0:
		_driving = false
		visible = false
		_spray.emitting = false
		_wait = _random.randf_range(tuning.car_gap_min, tuning.car_gap_max)


func is_driving() -> bool:
	return _driving


## Sends a car down the street now, with its near wheels this far from the curb.
func drive_by(wheel_offset: float, from_distance: float = -15.0) -> void:
	_wheel_offset = wheel_offset
	_distance = from_distance
	_driving = true
	_paint.albedo_color = COLORS[_random.randi() % COLORS.size()]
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
	_spray.emitting = on_street
	if not on_street:
		return
	# Where a tyre meets standing water it shoves it aside.
	flow.disturb(Vector2(front, _wheel_offset), Vector2(0.3, 0.14), 0.0, toward_curb, tuning.car_shove)
	flow.disturb(
		Vector2(front - WHEELBASE, _wheel_offset), Vector2(0.3, 0.14), 0.0, toward_curb, tuning.car_shove * 0.5
	)
	# And the wet it picks off the road is flung in a sheet toward the curb.
	var throw: float = minf(tuning.car_splash_throw, _wheel_offset - 0.1)
	flow.disturb(
		Vector2(front - 0.25, _wheel_offset - throw * 0.5),
		Vector2(0.45, throw * 0.5),
		tuning.car_splash_water * wet,
		toward_curb,
		0.0,
	)


func _build() -> void:
	_paint = StandardMaterial3D.new()
	_paint.roughness = 0.25
	_paint.metallic_specular = 0.7
	var dark: StandardMaterial3D = StandardMaterial3D.new()
	dark.albedo_color = Color(0.07, 0.07, 0.09)
	dark.roughness = 0.7
	var glass: StandardMaterial3D = StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.75, 0.85)
	glass.roughness = 0.1
	var lamp: StandardMaterial3D = StandardMaterial3D.new()
	lamp.albedo_color = Color(1.0, 0.97, 0.8)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.95, 0.75)
	lamp.emission_energy_multiplier = 3.0
	var tail: StandardMaterial3D = StandardMaterial3D.new()
	tail.albedo_color = Color(0.9, 0.1, 0.1)
	tail.emission_enabled = true
	tail.emission = Color(1.0, 0.1, 0.05)
	tail.emission_energy_multiplier = 1.5

	# Forward is -Z, the way the water runs. X is out toward the far side.
	_add_box(Vector3(WIDTH, 0.5, LENGTH), Vector3(0.0, 0.47, 0.0), _paint)
	_add_box(Vector3(WIDTH - 0.16, 0.46, LENGTH * 0.5), Vector3(0.0, 0.94, 0.25), _paint)
	_add_box(Vector3(WIDTH - 0.12, 0.3, LENGTH * 0.5 - 0.3), Vector3(0.0, 0.92, 0.25), glass)
	_add_box(Vector3(WIDTH - 0.3, 0.32, LENGTH * 0.5 + 0.02), Vector3(0.0, 0.92, 0.25), glass)
	_add_box(Vector3(WIDTH + 0.04, 0.12, LENGTH + 0.08), Vector3(0.0, 0.27, 0.0), dark)
	for side: float in [-1.0, 1.0]:
		_add_box(Vector3(0.3, 0.12, 0.05), Vector3(side * 0.55, 0.55, -LENGTH * 0.5), lamp)
		_add_box(Vector3(0.3, 0.1, 0.05), Vector3(side * 0.55, 0.58, LENGTH * 0.5), tail)
		for end: float in [-1.0, 1.0]:
			var tyre: CylinderMesh = CylinderMesh.new()
			tyre.top_radius = WHEEL_RADIUS
			tyre.bottom_radius = WHEEL_RADIUS
			tyre.height = 0.2
			tyre.radial_segments = 20
			tyre.material = dark
			var wheel: MeshInstance3D = MeshInstance3D.new()
			wheel.mesh = tyre
			wheel.transform = Transform3D(
				Basis(Vector3.FORWARD, PI * 0.5).rotated(Vector3.UP, PI * 0.5),
				Vector3(side * TRACK * 0.5, WHEEL_RADIUS, end * WHEELBASE * 0.5),
			)
			add_child(wheel)
			_wheels.append(wheel)

	# Spray off the near front wheel.
	_spray = CPUParticles3D.new()
	_spray.position = Vector3(-TRACK * 0.5, 0.05, -WHEELBASE * 0.5)
	_spray.amount = 160
	_spray.lifetime = 0.55
	_spray.local_coords = false
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray.emission_box_extents = Vector3(0.05, 0.02, 0.25)
	_spray.direction = Vector3(-1.0, 0.55, 0.3)
	_spray.spread = 28.0
	_spray.initial_velocity_min = 1.5
	_spray.initial_velocity_max = 3.6
	_spray.gravity = Vector3(0.0, -9.8, 0.0)
	_spray.scale_amount_min = 0.5
	_spray.scale_amount_max = 1.4
	var drop: SphereMesh = SphereMesh.new()
	drop.radius = 0.005
	drop.height = 0.01
	drop.radial_segments = 6
	drop.rings = 3
	var wet_look: StandardMaterial3D = StandardMaterial3D.new()
	wet_look.albedo_color = Color(0.85, 0.95, 0.98, 0.8)
	wet_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = wet_look
	_spray.mesh = drop
	_spray.emitting = false
	add_child(_spray)


func _add_box(size: Vector3, at: Vector3, material: StandardMaterial3D) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	box.material = material
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = box
	part.position = at
	add_child(part)
