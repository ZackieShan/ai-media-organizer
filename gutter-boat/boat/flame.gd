class_name Flame
extends Node3D
## A candle flame and the light it throws. By day it is a small thing. In
## a culvert or after dark it lights the water round the boat. On the
## bench and in pictures it is only the flame, with no light.

const SHADER: Shader = preload("res://boat/flame.gdshader")

## How much of its light shows by day, against in the dark.
const BY_DAY: float = 0.1
## How bright its light is in the dark.
const BRIGHT: float = 0.14

## 1 on a street after dark, 0 by day. Set when a gutter is made.
static var night: float = 0.0

## How tall the flame is, in metres.
var tall: float = 0.012
## Whether it lights what is round it.
var shines: bool = false
var _light: OmniLight3D = null
var _seed: float = 0.0


func _init(height: float = 0.012, lights: bool = false) -> void:
	tall = height
	shines = lights
	name = &"Flame"


func _ready() -> void:
	_seed = randf() * 50.0
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 12
	ball.rings = 8
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SHADER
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
	_light.light_color = Color(1.0, 0.72, 0.38)
	_light.omni_range = 0.4
	_light.omni_attenuation = 1.6
	_light.light_energy = BRIGHT
	_light.shadow_enabled = false
	_light.position.y = tall * 0.6
	add_child(_light)


func _process(_delta: float) -> void:
	if not visible:
		return
	# Only the brightness flickers here. The shape flickers in the shader.
	var time: float = float(Time.get_ticks_msec()) * 0.001 + _seed
	var dark: float = night
	for cover: Node in get_tree().get_nodes_in_group(Culvert.RAIN_COVER):
		if (cover as Culvert).covers(global_position):
			dark = 1.0
	_light.light_energy = BRIGHT * (1.0 + 0.2 * sin(time * 13.0) + 0.12 * sin(time * 29.0)) * lerpf(BY_DAY, 1.0, dark)
