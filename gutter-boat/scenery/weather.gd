class_name Weather
extends Node3D
## The look of the day, driven by the storm. Light rain is a sun shower:
## warm sun, blue sky, white clouds, glints on the water and a rainbow down
## the street. As the storm builds the clouds swell and darken, the sun goes
## cold and dim and the street turns gloomy, though never dark. When the rain
## eases the sun comes back out.

const CLOUD_PUFFS: int = 3
const RAINBOW_COLORS: Array[Color] = [
	Color(0.95, 0.2, 0.2), Color(1.0, 0.55, 0.15), Color(1.0, 0.9, 0.2),
	Color(0.3, 0.8, 0.3), Color(0.25, 0.55, 0.95), Color(0.55, 0.3, 0.8),
]

@export var tuning: Tuning
@export var street: Street
@export var storm: Storm
@export var sky: WorldEnvironment
@export var sun: DirectionalLight3D

var _clouds: MultiMesh = null
var _cloud_look: StandardMaterial3D = null
var _cloud_homes: Array[Transform3D] = []
var _rainbow_look: StandardMaterial3D = null
var _drift: float = 0.0
## The sunshine the sky was last painted for. Repainting the sky is not free.
var _painted_sunshine: float = -1.0
var _middle: Vector3 = Vector3.ZERO


func _ready() -> void:
	# The Compatibility renderer lights wet, shiny things brighter than
	# Forward+ does. Bring it back in line.
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		sky.environment.tonemap_exposure = tuning.compatibility_exposure
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_middle = street.position_at(street.length * 0.5)
	_build_clouds()
	_build_rainbow()
	_apply(true)


func _process(delta: float) -> void:
	_drift += delta * tuning.cloud_speed
	_apply(false)
	_move_clouds()


func _apply(force: bool) -> void:
	var sunshine: float = tuning.sunshine(storm.intensity)
	sun.light_energy = lerpf(tuning.sun_energy_gloom, tuning.sun_energy_sun, sunshine)
	sun.light_color = tuning.sun_color_gloom.lerp(tuning.sun_color_sun, sunshine)
	# A rainbow needs both sun and rain.
	var rain: float = smoothstep(0.02, 0.15, storm.intensity)
	_rainbow_look.albedo_color = Color(1.0, 1.0, 1.0, tuning.rainbow_strength * sunshine * rain)
	if not force and absf(sunshine - _painted_sunshine) < 0.02:
		return
	_painted_sunshine = sunshine
	var air: Environment = sky.environment
	air.ambient_light_color = tuning.ambient_color_gloom.lerp(tuning.ambient_color_sun, sunshine)
	air.ambient_light_energy = lerpf(tuning.ambient_energy_gloom, tuning.ambient_energy_sun, sunshine)
	var horizon: Color = tuning.sky_horizon_gloom.lerp(tuning.sky_horizon_sun, sunshine)
	air.fog_light_color = horizon
	air.fog_density = lerpf(tuning.fog_density_gloom, tuning.fog_density_sun, sunshine)
	# The ground is wet from the first drops and wetter the harder it rains.
	RenderingServer.global_shader_parameter_set(&"wetness", clampf(0.45 + 0.6 * storm.intensity, 0.0, 1.0))
	var paint: ProceduralSkyMaterial = air.sky.sky_material as ProceduralSkyMaterial
	paint.sky_top_color = tuning.sky_top_gloom.lerp(tuning.sky_top_sun, sunshine)
	paint.sky_horizon_color = horizon
	paint.ground_horizon_color = horizon
	paint.ground_bottom_color = horizon.darkened(0.4)
	_cloud_look.albedo_color = tuning.cloud_color_gloom.lerp(tuning.cloud_color_sun, sunshine)


## Chunky clouds, each a few squashed lumps, drifting over the street.
func _build_clouds() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 9
	var lump: SphereMesh = SphereMesh.new()
	lump.radius = 1.0
	lump.height = 2.0
	lump.radial_segments = 7
	lump.rings = 3
	_cloud_look = StandardMaterial3D.new()
	_cloud_look.roughness = 1.0
	_cloud_look.metallic_specular = 0.0
	_clouds = MultiMesh.new()
	_clouds.transform_format = MultiMesh.TRANSFORM_3D
	_clouds.mesh = Debris.shaped(lump, Color.WHITE)
	_clouds.instance_count = tuning.cloud_count * CLOUD_PUFFS
	for cloud: int in tuning.cloud_count:
		var heart: Vector3 = Vector3(
			random.randf_range(-0.5, 0.5) * tuning.cloud_spread,
			random.randf_range(22.0, 36.0),
			random.randf_range(-0.5, 0.5) * tuning.cloud_spread,
		)
		var size: float = random.randf_range(5.0, 10.0)
		for puff: int in CLOUD_PUFFS:
			var at: Vector3 = heart + Vector3(
				(float(puff) - 1.0) * size * 0.8, random.randf_range(-1.0, 1.0), random.randf_range(-2.0, 2.0)
			)
			var shape: Vector3 = Vector3(size, size * 0.38, size * 0.7) * random.randf_range(0.7, 1.1)
			_cloud_homes.append(Transform3D(Basis.from_scale(shape), at))
	var clouds: MultiMeshInstance3D = MultiMeshInstance3D.new()
	clouds.multimesh = _clouds
	clouds.material_override = _cloud_look
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clouds.custom_aabb = AABB(Vector3.ONE * -400.0, Vector3.ONE * 800.0)
	add_child(clouds)
	clouds.global_transform = Transform3D.IDENTITY
	_move_clouds()


## Clouds slide across on the wind and swell as the storm builds.
func _move_clouds() -> void:
	var swell: float = lerpf(tuning.cloud_swell, 1.0, tuning.sunshine(storm.intensity))
	var span: float = tuning.cloud_spread
	for index: int in _cloud_homes.size():
		var home: Transform3D = _cloud_homes[index]
		var x: float = fposmod(home.origin.x + _drift + span * 0.5, span) - span * 0.5
		var at: Vector3 = _middle + Vector3(x, home.origin.y, home.origin.z)
		_clouds.set_instance_transform(index, Transform3D(home.basis.scaled(Vector3.ONE * swell), at))


## A rainbow standing over the far end of the street.
func _build_rainbow() -> void:
	var downstream: Vector3 = street.position_at(street.length) - street.position_at(0.0)
	downstream.y = 0.0
	downstream = downstream.normalized()
	var across: Vector3 = Vector3.UP.cross(downstream)
	var foot: Vector3 = street.position_at(street.length) + downstream * tuning.rainbow_distance
	foot += across * tuning.rainbow_radius * 0.35
	foot.y -= tuning.rainbow_radius * 0.12
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps: int = 28
	var band: float = tuning.rainbow_radius * 0.022
	for stripe: int in RAINBOW_COLORS.size():
		var outer: float = tuning.rainbow_radius - float(stripe) * band
		var inner: float = outer - band
		for step: int in steps:
			var from: float = PI * float(step) / float(steps)
			var to: float = PI * float(step + 1) / float(steps)
			var a: Vector3 = foot + (across * cos(from) + Vector3.UP * sin(from)) * outer
			var b: Vector3 = foot + (across * cos(to) + Vector3.UP * sin(to)) * outer
			var c: Vector3 = foot + (across * cos(to) + Vector3.UP * sin(to)) * inner
			var d: Vector3 = foot + (across * cos(from) + Vector3.UP * sin(from)) * inner
			for point: Vector3 in [a, b, c, a, c, d]:
				surface.set_color(RAINBOW_COLORS[stripe])
				surface.add_vertex(point)
	_rainbow_look = StandardMaterial3D.new()
	_rainbow_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rainbow_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rainbow_look.vertex_color_use_as_albedo = true
	_rainbow_look.vertex_color_is_srgb = true
	_rainbow_look.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rainbow_look.disable_fog = true
	surface.set_material(_rainbow_look)
	var rainbow: MeshInstance3D = MeshInstance3D.new()
	rainbow.mesh = surface.commit()
	rainbow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rainbow)
	rainbow.global_transform = Transform3D.IDENTITY
