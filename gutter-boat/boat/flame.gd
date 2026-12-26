class_name Flame
extends Node3D
## A candle flame and the light it throws. By day it is a small thing. In
## a culvert or after dark it lights the water round the boat. On the
## bench and in pictures it is only the flame, with no light. It is also
## the light a glow stick throws, which is the same thing without the fire.

const SHADER: Shader = preload("res://boat/flame.gdshader")
## What the light of a glow stick is called on the part, so that nothing
## that puts a candle out puts it out too.
const GLOW_NAME: StringName = &"Glow"

## 1 on a street after dark, 0 by day. Set when a gutter is made.
static var night: float = 0.0
## How bright a flame is drawn, how bright its light is in the dark, how
## much of that shows by day and how far it reaches. These, and the same
## for a glow stick, come from Candle light in the tuning resource.
static var brightness: float = 1.0
static var light: float = 1.0
static var by_day: float = 0.1
static var reach: float = 0.25
static var lift: float = 0.03
static var falloff: float = 0.4
static var glow_shine: float = 0.45
static var glow_light: float = 0.35
static var glow_reach: float = 0.2

## How tall the flame is, in metres. None at all for a glow stick.
var tall: float = 0.012
## Whether it lights what is round it.
var shines: bool = false
## The colour of a glow stick's light. A flame has its own.
var glow: Color = Color.WHITE
var _is_glow: bool = false
var _light: OmniLight3D = null
var _fire: ShaderMaterial = null
var _seed: float = 0.0


## Takes the numbers for every flame and glow stick from the tuning
## resource. Called when a gutter is made, before any boat is built.
static func tune(tuning: Tuning) -> void:
	night = 1.0 if tuning.lamps_lit else 0.0
	brightness = tuning.flame_brightness
	light = tuning.flame_light
	by_day = tuning.flame_light_by_day
	reach = tuning.flame_light_reach
	lift = tuning.flame_light_lift
	falloff = tuning.flame_light_falloff
	glow_shine = tuning.glow_stick_shine
	glow_light = tuning.glow_stick_light
	glow_reach = tuning.glow_stick_reach


## The light of a glow stick of this colour: no fire, and it cannot go out.
static func glow_of(color: Color) -> Flame:
	var made: Flame = Flame.new(0.0, true)
	made.glow = color
	made._is_glow = true
	made.name = GLOW_NAME
	return made


func _init(height: float = 0.012, lights: bool = false) -> void:
	tall = height
	shines = lights
	name = &"Flame"


func _ready() -> void:
	_seed = randf() * 50.0
	if not _is_glow:
		var ball: SphereMesh = SphereMesh.new()
		ball.radius = 0.5
		ball.height = 1.0
		ball.radial_segments = 12
		ball.rings = 8
		var look: ShaderMaterial = ShaderMaterial.new()
		look.shader = SHADER
		look.set_shader_parameter(&"bright", brightness)
		_fire = look
		ball.material = look
		var fire: MeshInstance3D = MeshInstance3D.new()
		fire.mesh = ball
		fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fire.scale = Vector3(tall * 0.55, tall * 0.62, tall * 0.55)
		fire.position.y = tall * 0.3
		add_child(fire)
	if not shines:
		set_process(false)
		return
	_light = OmniLight3D.new()
	_light.light_color = glow if _is_glow else Color(1.0, 0.72, 0.38)
	_light.omni_range = glow_reach if _is_glow else reach
	# The engine's light grows without limit as it nears a surface, and a
	# flame sits a few millimetres off its own wax and, in the culvert, a
	# hand's width under the roof. So the light hangs a little above the
	# flame and fades gently out to its reach: a ball of light that
	# lights the boat and the water without burning anything white.
	_light.omni_attenuation = falloff
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	_light.position.y = tall + lift
	add_child(_light)


## Leans the flame over in moving air. [param by] is which way the air
## goes past it, toward its own x and z: 1 is wind enough to lay it half
## over. It gutters as well, shorter and quicker the harder it blows.
func blow(by: Vector2) -> void:
	if _fire != null:
		_fire.set_shader_parameter(&"blown", by)


func _process(_delta: float) -> void:
	if not visible:
		return
	var dark: float = night
	for cover: Node in get_tree().get_nodes_in_group(Culvert.RAIN_COVER):
		if (cover as Culvert).covers(global_position):
			dark = 1.0
	var shows: float = lerpf(by_day, 1.0, dark)
	if _is_glow:
		_light.light_energy = glow_light * shows
		return
	# Only the brightness flickers here. The shape flickers in the shader.
	var time: float = float(Time.get_ticks_msec()) * 0.001 + _seed
	_light.light_energy = light * (1.0 + 0.2 * sin(time * 13.0) + 0.12 * sin(time * 29.0)) * shows
