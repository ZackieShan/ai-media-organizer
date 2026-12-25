class_name Spray
extends RefCounted
## Water thrown into the air, as two things. Drops: bright streaks that fly
## where they are thrown and fall as anything falls. And mist: the fine part
## of a splash, too light to fall, which hangs in the air, spreads, thins
## and goes wherever the wind takes it.
##
## Whoever makes a spray decides where it comes from and how hard, by
## setting up the flight it is handed (see flight()).

const DROP_LOOK: Shader = preload("res://effects/spray_drop.gdshader")
const MIST_LOOK: Shader = preload("res://effects/spray_mist.gdshader")

static var _grain: NoiseTexture2D = null


## Wisps, for anything made of water or mist that should not look smooth.
static func grain() -> NoiseTexture2D:
	if _grain == null:
		var wisps: FastNoiseLite = FastNoiseLite.new()
		wisps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		wisps.frequency = 0.02
		wisps.fractal_octaves = 4
		_grain = NoiseTexture2D.new()
		_grain.width = 256
		_grain.height = 256
		_grain.seamless = true
		_grain.generate_mipmaps = true
		_grain.noise = wisps
	return _grain


## A spray of up to [param amount] drops, each [param size] metres across
## and lasting [param lifetime] seconds. Not yet spraying.
static func drops(amount: int, lifetime: float, size: float) -> GPUParticles3D:
	var made: GPUParticles3D = _particles(amount, lifetime)
	# A drop is drawn out along the way it is going, as the eye sees it.
	made.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var path: ParticleProcessMaterial = flight(made)
	path.gravity = Vector3(0.0, -9.8, 0.0)
	path.scale_min = 0.5
	path.scale_max = 1.6
	path.color_ramp = _fade([0.0, 0.7, 1.0], [1.0, 0.9, 0.0])
	var streak: QuadMesh = QuadMesh.new()
	streak.size = Vector2(size, size * 3.5)
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = DROP_LOOK
	streak.material = look
	made.draw_pass_1 = streak
	return made


## A cloud of up to [param amount] puffs of mist that start [param size]
## metres across, swell to [param swell] times that and thin away over
## [param lifetime] seconds. Not yet spraying.
static func mist(amount: int, lifetime: float, size: float, swell: float = 4.0, thickness: float = 0.35) -> GPUParticles3D:
	var made: GPUParticles3D = _particles(amount, lifetime)
	made.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	var path: ParticleProcessMaterial = flight(made)
	# Too light to fall far. The air stops it almost at once.
	path.gravity = Vector3(0.0, -0.25, 0.0)
	path.damping_min = 2.0
	path.damping_max = 4.0
	path.scale_min = 0.7
	path.scale_max = 1.3
	var grows: Curve = Curve.new()
	grows.add_point(Vector2(0.0, 1.0 / swell))
	grows.add_point(Vector2(0.35, 0.7))
	grows.add_point(Vector2(1.0, 1.0))
	var growth: CurveTexture = CurveTexture.new()
	growth.curve = grows
	path.scale_curve = growth
	path.color_ramp = _fade([0.0, 0.12, 0.5, 1.0], [0.0, thickness, thickness * 0.55, 0.0])
	var puff: QuadMesh = QuadMesh.new()
	puff.size = Vector2.ONE * size * swell
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = MIST_LOOK
	look.set_shader_parameter(&"grain", grain())
	puff.material = look
	made.draw_pass_1 = puff
	return made


## How this spray's drops or puffs set out: which way, how fast, from where.
static func flight(of: GPUParticles3D) -> ParticleProcessMaterial:
	return of.process_material as ParticleProcessMaterial


## Lets the [param wind] have a spray of mist. Mist weighs next to nothing,
## so it is going the wind's way within a moment.
static func blow(of: GPUParticles3D, wind: Vector3) -> void:
	flight(of).gravity = Vector3(wind.x * 2.5, -0.25, wind.z * 2.5)


static func _particles(amount: int, lifetime: float) -> GPUParticles3D:
	var made: GPUParticles3D = GPUParticles3D.new()
	made.amount = amount
	made.lifetime = lifetime
	made.local_coords = false
	made.emitting = false
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.visibility_aabb = AABB(Vector3.ONE * -6.0, Vector3.ONE * 12.0)
	made.process_material = ParticleProcessMaterial.new()
	return made


static func _fade(at: Array[float], alpha: Array[float]) -> GradientTexture1D:
	var fade: Gradient = Gradient.new()
	fade.offsets = PackedFloat32Array(at)
	var colors: PackedColorArray = PackedColorArray()
	for share: float in alpha:
		colors.append(Color(1.0, 1.0, 1.0, share))
	fade.colors = colors
	var ramp: GradientTexture1D = GradientTexture1D.new()
	ramp.gradient = fade
	return ramp
