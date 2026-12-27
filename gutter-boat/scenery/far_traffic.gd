class_name FarTraffic
extends Node3D
## Cars coming up the far lane, the other way from the ones that splash
## the gutter. They are only to look at: they touch no water.

## How far short of the top and past the bottom of the street a car is still driving.
const RUN_OUT: float = 18.0

var street: Street
var tuning: Tuning

var _car: MeshInstance3D = null
var _paint: ShaderMaterial = null
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _wait: float = 0.0
## Distance along the street, falling as the car climbs. Driving while it is above the top's run-out.
var _distance: float = 0.0
var _driving: bool = false


func _ready() -> void:
	_random.seed = 404
	_car = Props.instance(&"car_body")
	_paint = Props.car_paint(&"car_body", Color.WHITE)
	if _paint != null:
		_car.set_surface_override_material(0, _paint)
	add_child(_car)
	_car.visible = false
	_wait = tuning.car_first_wait * 0.5 + 3.0


func _physics_process(delta: float) -> void:
	if not _driving:
		_wait -= delta
		if _wait <= 0.0:
			_distance = street.length + RUN_OUT
			_driving = true
			_car.visible = true
			if _paint != null:
				_paint.set_shader_parameter(&"paint", Car.COLORS[_random.randi() % Car.COLORS.size()])
			_place()
			_car.reset_physics_interpolation()
		return
	_distance -= tuning.car_speed * delta
	_place()
	if _distance < -RUN_OUT:
		_driving = false
		_car.visible = false
		_wait = _random.randf_range(tuning.car_gap_min, tuning.car_gap_max)


func _place() -> void:
	var on_street: float = clampf(_distance, 0.0, street.length)
	var along: Vector3 = street.tangent_at(on_street)
	# The middle of the far lane.
	var crown: float = (tuning.road_width + tuning.pan_width) * 0.5
	var middle: float = minf((crown + tuning.road_width) * 0.5, tuning.road_width - Car.WIDTH * 0.5 - 1.9)
	middle = maxf(middle, crown + Car.WIDTH * 0.5 + 0.2)
	var ground: Vector3 = street.to_world(on_street, middle, street.profile_height(middle))
	ground += along * (_distance - on_street)
	# A car's front is its -Z, and this one is going up the street.
	var right: Vector3 = (-along).cross(Vector3.UP).normalized()
	_car.global_transform = Transform3D(Basis(right, right.cross(-along), along), ground)
