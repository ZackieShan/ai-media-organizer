class_name Weather
extends Node3D
## The look of the day, driven by the storm. Light rain is a sun shower:
## warm sun, blue sky, white clouds, glints on the water and a rainbow down
## the street. As the storm builds the clouds swell and darken, the sun goes
## cold and dim and the street turns gloomy, though never dark. When the rain
## eases the sun comes back out.
##
## There are two kinds of cloud. Round the horizon stand heap clouds,
## modelled in Blender, each with a fuzz of soft puffs so it has no hard
## edge. They keep their distance, so that you see their lit sides and
## tops over the roofs and not their flat grey undersides. Overhead, far
## above them, is a layer that is broken and white in a sun shower and
## closes over, dark and heavy, as the storm builds. Both drift on the
## wind that is blowing in the street.

const CLOUD_KINDS: Array[StringName] = [&"cloud_a", &"cloud_b", &"cloud_c", &"cloud_d"]
const CLOUD_LOOK: Shader = preload("res://scenery/cloud.gdshader")
const PUFF_LOOK: Shader = preload("res://scenery/cloud_puff.gdshader")
const DECK_LOOK: Shader = preload("res://scenery/cloud_deck.gdshader")
const SKY_LOOK: Shader = preload("res://scenery/sky.gdshader")
## How far off the dome the high cloud is drawn on is. Inside the camera's reach.
const DECK_DOME: float = 170.0
const RAINBOW_COLORS: Array[Color] = [
	Color(0.95, 0.2, 0.2), Color(1.0, 0.55, 0.15), Color(1.0, 0.9, 0.2),
	Color(0.3, 0.8, 0.3), Color(0.25, 0.55, 0.95), Color(0.55, 0.3, 0.8),
]

@export var tuning: Tuning
@export var street: Street
@export var storm: Storm
@export var sky: WorldEnvironment
@export var sun: DirectionalLight3D
## The wind the clouds drift on. Without one they drift the same way all day.
@export var wind: Wind

var _clouds: Array[MeshInstance3D] = []
## Where each cloud started out, and how big it is across.
var _cloud_homes: PackedVector3Array = PackedVector3Array()
var _cloud_sizes: PackedFloat32Array = PackedFloat32Array()
var _cloud_look: ShaderMaterial = null
var _puff_look: ShaderMaterial = null
var _deck: MeshInstance3D = null
var _deck_look: ShaderMaterial = null
var _sky_look: ShaderMaterial = null
## How long since the sky that things are lit by and mirror was last redrawn.
var _sky_age: float = 0.0
## How far the low clouds have drifted, and which way they are heading.
var _drifted: Vector2 = Vector2.ZERO
var _heading: Vector2 = Vector2.RIGHT
var _rainbow_look: StandardMaterial3D = null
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
	if wind != null and wind.prevailing.length() > 0.05:
		# Clouds are heavy things: they come round to a new wind slowly.
		var blowing: Vector2 = Vector2(wind.prevailing.x, wind.prevailing.z).normalized()
		_heading = _heading.slerp(blowing, minf(delta * 0.05, 1.0))
	# The harder it storms, the faster they scud over.
	_drifted += _heading * tuning.cloud_speed * (0.6 + 1.4 * storm.intensity) * delta
	_apply(false)
	_move_clouds()
	# The mirrored sky is redrawn only now and then. Its clouds move slowly
	# and nobody can tell, and redrawing it is not free.
	_sky_age += delta
	if _sky_age >= tuning.sky_refresh:
		_sky_age = 0.0
		_sky_look.set_shader_parameter(&"drifted", _layer_drift())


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
	# On a dry day it is not wet at all.
	var damp: float = 0.45 * clampf(tuning.storm_strength * 4.0, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set(&"wetness", clampf(damp + 0.6 * storm.intensity, 0.0, 1.0))
	RenderingServer.global_shader_parameter_set(&"rain", storm.intensity)
	var top: Color = tuning.sky_top_gloom.lerp(tuning.sky_top_sun, sunshine)
	_sky_look.set_shader_parameter(&"top", top)
	_sky_look.set_shader_parameter(&"ground", horizon.darkened(0.4))
	_sky_look.set_shader_parameter(&"sunshine", sunshine)
	var lit: Color = tuning.cloud_color_gloom.lerp(tuning.cloud_color_sun, sunshine)
	var belly: Color = tuning.cloud_belly_gloom.lerp(tuning.cloud_belly_sun, sunshine)
	# What spray and mist are lit by: a little brighter than the clouds overhead.
	RenderingServer.global_shader_parameter_set(&"daylight", lit.lerp(Color.WHITE, 0.35))
	for look: ShaderMaterial in [_cloud_look, _puff_look]:
		look.set_shader_parameter(&"lit", lit)
		look.set_shader_parameter(&"belly", belly)
		look.set_shader_parameter(&"sunward", sun.global_basis.z)
		look.set_shader_parameter(&"sunshine", sunshine)
	for look: ShaderMaterial in [_deck_look, _sky_look]:
		look.set_shader_parameter(&"cover", lerpf(tuning.cloud_cover_gloom, tuning.cloud_cover_sun, sunshine))
		look.set_shader_parameter(&"lit", lit)
		look.set_shader_parameter(&"heavy", belly)
		look.set_shader_parameter(&"horizon", horizon)
		look.set_shader_parameter(&"haze", 1.0 - sunshine)


## The heap clouds and the high layer above them.
func _build_clouds() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 9
	# Wisps for the fuzz and for the high layer. Made once, when the game starts.
	var wisps: FastNoiseLite = FastNoiseLite.new()
	wisps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	wisps.frequency = 0.008
	wisps.fractal_octaves = 5
	wisps.seed = 4
	var grain: NoiseTexture2D = NoiseTexture2D.new()
	grain.width = 512
	grain.height = 512
	grain.seamless = true
	grain.generate_mipmaps = true
	grain.noise = wisps

	_cloud_look = ShaderMaterial.new()
	_cloud_look.shader = CLOUD_LOOK
	_puff_look = ShaderMaterial.new()
	_puff_look.shader = PUFF_LOOK
	_puff_look.set_shader_parameter(&"grain", grain)
	_puff_look.set_shader_parameter(&"thickness", tuning.cloud_fuzz_thickness)

	var fuzz: Dictionary[StringName, MultiMesh] = {}
	for kind: StringName in CLOUD_KINDS:
		fuzz[kind] = _fuzz_for(Props.mesh(kind), random)
	for cloud: int in tuning.cloud_count:
		var kind: StringName = CLOUD_KINDS[random.randi() % CLOUD_KINDS.size()]
		var body: MeshInstance3D = Props.instance(kind)
		body.material_override = _cloud_look
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.rotation.y = random.randf() * TAU
		if tuning.cloud_fuzz > 0:
			var puffs: MultiMeshInstance3D = MultiMeshInstance3D.new()
			puffs.multimesh = fuzz[kind]
			puffs.material_override = _puff_look
			puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(puffs)
		add_child(body)
		_clouds.append(body)
		_cloud_homes.append(Vector3(
			random.randf_range(-0.5, 0.5) * tuning.cloud_spread,
			random.randf_range(tuning.cloud_height * 0.8, tuning.cloud_height * 1.4),
			random.randf_range(-0.5, 0.5) * tuning.cloud_spread,
		))
		_cloud_sizes.append(random.randf_range(0.6, 1.3) * tuning.cloud_size)

	# The high layer, on a dome that follows the camera about.
	var dome: SphereMesh = SphereMesh.new()
	dome.radius = DECK_DOME
	dome.height = DECK_DOME
	dome.is_hemisphere = true
	dome.radial_segments = 24
	dome.rings = 8
	_deck_look = ShaderMaterial.new()
	_deck_look.shader = DECK_LOOK
	# The sky itself, which carries the same layer for whatever mirrors it.
	_sky_look = ShaderMaterial.new()
	_sky_look.shader = SKY_LOOK
	for look: ShaderMaterial in [_deck_look, _sky_look]:
		look.set_shader_parameter(&"grain", grain)
		look.set_shader_parameter(&"height", tuning.cloud_layer_height)
		look.set_shader_parameter(&"patch_size", tuning.cloud_patch_size)
	sky.environment.sky.sky_material = _sky_look
	# Made for a sky that changes: quick to redraw.
	sky.environment.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	# Behind the heap clouds, whatever order things would otherwise be drawn in.
	_deck_look.render_priority = -10
	_deck = MeshInstance3D.new()
	_deck.mesh = dome
	_deck.material_override = _deck_look
	_deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_deck.extra_cull_margin = 1000.0
	add_child(_deck)
	_move_clouds()


## Soft puffs set over a cloud model: one on every so many of its points,
## each carrying the daylight the model has at that point.
func _fuzz_for(model: Mesh, random: RandomNumberGenerator) -> MultiMesh:
	var puff: QuadMesh = QuadMesh.new()
	puff.size = Vector2(2.0, 2.0)
	var fuzz: MultiMesh = MultiMesh.new()
	fuzz.transform_format = MultiMesh.TRANSFORM_3D
	fuzz.use_colors = true
	fuzz.use_custom_data = true
	fuzz.mesh = puff
	var arrays: Array = model.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var count: int = mini(tuning.cloud_fuzz, points.size())
	fuzz.instance_count = count
	for index: int in count:
		@warning_ignore("integer_division")
		var point: int = (index * points.size() / maxi(count, 1) + random.randi() % 7) % points.size()
		var size: float = random.randf_range(0.1, 0.2)
		var at: Vector3 = points[point] + normals[point] * size * 0.1
		fuzz.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
		fuzz.set_instance_color(index, colors[point] if point < colors.size() else Color.WHITE)
		var facing: Vector3 = normals[point] * 0.5 + Vector3.ONE * 0.5
		fuzz.set_instance_custom_data(index, Color(facing.x, facing.y, facing.z))
	fuzz.custom_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5.0, 3.0, 5.0))
	return fuzz


## Clouds slide across on the wind and swell as the storm builds.
func _move_clouds() -> void:
	var swell: float = lerpf(tuning.cloud_swell, 1.0, tuning.sunshine(storm.intensity))
	var span: float = tuning.cloud_spread
	for index: int in _clouds.size():
		var home: Vector3 = _cloud_homes[index]
		var x: float = fposmod(home.x + _drifted.x + span * 0.5, span) - span * 0.5
		var z: float = fposmod(home.z + _drifted.y + span * 0.5, span) - span * 0.5
		# A cloud thins away to nothing at the edge of its patch of sky and
		# gathers again on the far side, so none is ever seen to jump.
		var edge: float = 1.0 - smoothstep(0.4, 0.5, maxf(absf(x), absf(z)) / span)
		# Nor does one come close overhead: that sky belongs to the high layer.
		edge *= smoothstep(tuning.cloud_near, tuning.cloud_near + 30.0, Vector2(x, z).length())
		var cloud: MeshInstance3D = _clouds[index]
		cloud.visible = edge > 0.01
		cloud.global_position = _middle + Vector3(x, home.y, z)
		var size: float = _cloud_sizes[index] * swell * edge
		cloud.scale = Vector3.ONE * size
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_deck.global_position = camera.global_position
	_deck_look.set_shader_parameter(&"drifted", _layer_drift())


## How far the high layer has drifted. It is ten times as high as the heap
## clouds and in a faster wind, so it covers the ground faster.
func _layer_drift() -> Vector2:
	return _drifted * 6.0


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
