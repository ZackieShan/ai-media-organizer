class_name Lightning
extends DirectionalLight3D
## Lightning. When the storm is heavy enough the whole street flashes cold
## white now and then: two soft pulses, the second weaker than the first.

@export var tuning: Tuning
@export var storm: Storm

var _wait: float = 0.0
## Seconds since the current flash began, or negative when there is none.
var _flash_age: float = -1.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_random.seed = 5
	light_energy = 0.0
	visible = false
	shadow_enabled = false
	_wait = tuning.lightning_gap


func _process(delta: float) -> void:
	if _flash_age >= 0.0:
		_flash_age += delta
		var first: float = exp(-_flash_age * 9.0)
		var second: float = 0.6 * exp(-maxf(_flash_age - 0.28, 0.0) * 7.0) if _flash_age > 0.28 else 0.0
		light_energy = tuning.lightning_brightness * maxf(first, second)
		if _flash_age > 1.2:
			_flash_age = -1.0
			light_energy = 0.0
			visible = false
		return
	if storm.intensity < tuning.lightning_storm or tuning.lightning_brightness <= 0.0:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = tuning.lightning_gap * _random.randf_range(0.6, 1.6)
		_flash_age = 0.0
		visible = true
		rotation.y = _random.randf_range(0.0, TAU)
