class_name Lightning
extends DirectionalLight3D
## Lightning, and the thunder that follows it.
##
## Every strike happens somewhere: so many kilometers away, in some
## direction. That decides everything else about it. A far one is a glow in
## the clouds. A near one is a forked bolt over the roofs that turns the
## street white. The thunder sets off at the same moment but travels at the
## speed of sound, so it comes about three seconds later for each kilometer,
## and you can count how far away the storm is. There is no sound in the
## game yet, so thunder is felt: the ground shivers, the water in the gutter
## jumps and the boat gets a knock.
##
## Flashes are kept slower than three a second, which is the limit advised
## for people who are sensitive to flashing light.

## The flash, at the moment it is seen.
signal struck(kilometers: float)
## The thunder of a strike, when it gets here.
signal thundered(kilometers: float)

const SOUND_SPEED: float = 0.343
## How far off bolts are drawn, whatever the distance they stand for.
const DRAWN_AT: float = 120.0
const CLOUD_BASE: float = 1.1
## The least time between one stroke of a flash and the next.
const STROKE_GAP: float = 0.36
## No thunder is felt from further away than this.
const FELT_WITHIN: float = 3.0

@export var tuning: Tuning
@export var storm: Storm

## How hard the last thunder is still shaking things, from 0 to 1.
static var rumble: float = 0.0

var _wait: float = 0.0
## Seconds since the current flash began, or negative when there is none.
var _age: float = -1.0
var _ends: float = 0.0
## When each stroke of the flash comes, and how bright it is.
var _strokes: Array[Vector2] = []
## Thunder on its way: seconds until it gets here, and how far it has come.
var _rolling: Array[Vector2] = []
var _bolt: MeshInstance3D = null
var _bolt_look: StandardMaterial3D = null
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_random.randomize()
	rumble = 0.0
	light_energy = 0.0
	visible = false
	shadow_enabled = false
	_wait = tuning.lightning_gap * _random.randf_range(0.4, 1.0)
	_bolt_look = StandardMaterial3D.new()
	_bolt_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bolt_look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_bolt_look.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt_look.vertex_color_use_as_albedo = true
	_bolt_look.disable_fog = true
	# In front of the clouds and the far trees, which are see-through too.
	_bolt_look.render_priority = 20
	_bolt = MeshInstance3D.new()
	_bolt.top_level = true
	_bolt.material_override = _bolt_look
	_bolt.visible = false
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_bolt)
	_glow(0.0)


func _exit_tree() -> void:
	rumble = 0.0
	_glow(0.0)


func _process(delta: float) -> void:
	rumble = maxf(rumble * exp(-delta * 1.5) - delta * 0.02, 0.0)
	for index: int in range(_rolling.size() - 1, -1, -1):
		_rolling[index].x -= delta
		if _rolling[index].x <= 0.0:
			var kilometers: float = _rolling[index].y
			_rolling.remove_at(index)
			rumble = maxf(rumble, loudness(kilometers))
			thundered.emit(kilometers)
	_flicker(delta)
	if storm.intensity < tuning.lightning_storm or tuning.lightning_brightness <= 0.0 or storm.is_over():
		return
	# The harder it storms past the point where lightning starts, the more there is.
	var fury: float = clampf((storm.intensity - tuning.lightning_storm) / maxf(1.0 - tuning.lightning_storm, 0.05), 0.0, 1.0)
	_wait -= delta * lerpf(0.5, 1.5, fury) * storm.lightning_share()
	if _wait <= 0.0:
		_wait = tuning.lightning_gap * _random.randf_range(0.4, 1.7)
		# And the nearer it can come. Most strikes are still a way off.
		var nearest: float = lerpf(2.5, tuning.lightning_nearest, fury)
		strike(lerpf(nearest, tuning.lightning_farthest, pow(_random.randf(), 1.4)))


## How hard thunder from this far away shakes things, from 0 to 1.
static func loudness(kilometers: float) -> float:
	return clampf(0.35 / maxf(kilometers, 0.35), 0.0, 1.0) * (1.0 - smoothstep(FELT_WITHIN * 0.6, FELT_WITHIN, kilometers))


## Seconds between the flash and its thunder.
static func delay(kilometers: float) -> float:
	return kilometers / SOUND_SPEED


## Lightning, this many kilometers away. False if one is still flashing.
func strike(kilometers: float) -> bool:
	if _age >= 0.0 or tuning.lightning_brightness <= 0.0:
		return false
	var bright: float = clampf(1.15 - 0.22 * sqrt(kilometers) * sqrt(3.0), 0.2, 1.0)
	_strokes.clear()
	var at: float = 0.0
	for stroke: int in _random.randi_range(1, 3):
		_strokes.append(Vector2(at, bright * (1.0 if stroke == 0 else _random.randf_range(0.4, 0.85))))
		at += STROKE_GAP + _random.randf() * 0.12
	_ends = at + 0.5
	_age = 0.0
	visible = true
	# Mostly where the camera can see it.
	var camera: Camera3D = get_viewport().get_camera_3d()
	var ahead: Vector3 = -camera.global_basis.z if camera != null else Vector3.FORWARD
	var heading: float = atan2(ahead.x, ahead.z) + _random.randfn(0.0, 0.6)
	var toward: Vector3 = Vector3(sin(heading), 0.0, cos(heading))
	# The light falls from where the bolt is.
	global_basis = Basis.looking_at(-toward - Vector3.UP * clampf(CLOUD_BASE / kilometers, 0.35, 2.5), Vector3.UP)
	# Far ones, and some of the near ones, stay inside the cloud.
	_bolt.visible = camera != null and kilometers < 5.0 and _random.randf() < tuning.lightning_forks
	if _bolt.visible:
		_bolt.global_position = camera.global_position + toward * DRAWN_AT
		_bolt.global_position.y = camera.global_position.y - 6.0
		_bolt.global_basis = Basis(Vector3.UP, heading + PI)
		_bolt.mesh = _fork(clampf(CLOUD_BASE / kilometers, 0.3, 1.1) * DRAWN_AT, clampf(1.6 / kilometers, 0.5, 1.6))
	_rolling.append(Vector2(delay(kilometers), kilometers))
	struck.emit(kilometers)
	return true


func _flicker(delta: float) -> void:
	if _age < 0.0:
		return
	var now: float = 0.0
	for stroke: Vector2 in _strokes:
		if _age >= stroke.x:
			now = maxf(now, stroke.y * exp(-(_age - stroke.x) * 8.0))
	light_energy = tuning.lightning_brightness * now
	_glow(now)
	# The bolt stays a moment longer than its light, as it does in your eye.
	var seen: float = clampf(pow(now, 0.45), 0.0, 1.0)
	_bolt_look.albedo_color = Color(seen, seen, seen, 1.0)
	_age += delta
	if _age > _ends:
		_age = -1.0
		visible = false
		_bolt.visible = false
		light_energy = 0.0
		_glow(0.0)


## Lights the clouds and the far-off hills from inside.
func _glow(amount: float) -> void:
	RenderingServer.global_shader_parameter_set(&"lightning", amount * minf(tuning.lightning_brightness, 1.0))


## A bolt: a crooked channel from the cloud to the ground, with a few
## branches that give out on the way down. Flat, and faces the camera.
func _fork(high: float, thick: float) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk: PackedVector2Array = _crooked(Vector2(_random.randf_range(-0.2, 0.2) * high, high), Vector2.ZERO, 6)
	_draw_channel(tool, trunk, 0.32 * thick, 1.0, 1.0)
	for branch: int in _random.randi_range(3, 6):
		var from: int = _random.randi_range(6, trunk.size() - 18)
		var side: float = -1.0 if _random.randf() < 0.5 else 1.0
		var long: float = high * _random.randf_range(0.12, 0.38)
		var tip: Vector2 = trunk[from] + Vector2(side * long * _random.randf_range(0.5, 1.0), -long)
		var twig: PackedVector2Array = _crooked(trunk[from], tip, 4)
		_draw_channel(tool, twig, 0.17 * thick, 0.8, 0.0)
	return tool.commit()


## A line broken in the middle again and again, each time by less.
func _crooked(from: Vector2, to: Vector2, times: int) -> PackedVector2Array:
	var line: PackedVector2Array = PackedVector2Array([from, to])
	for time: int in times:
		var finer: PackedVector2Array = PackedVector2Array()
		for index: int in line.size() - 1:
			var step: Vector2 = line[index + 1] - line[index]
			finer.append(line[index])
			finer.append(line[index] + step * _random.randf_range(0.4, 0.6) + step.orthogonal() * _random.randf_range(-0.2, 0.2))
		finer.append(line[line.size() - 1])
		line = finer
	return line


## Draws one channel twice: a wide faint glow, and the white-hot middle.
func _draw_channel(tool: SurfaceTool, line: PackedVector2Array, width: float, from_bright: float, to_bright: float) -> void:
	for layer: int in 2:
		var half: float = width * (4.5 if layer == 0 else 0.5)
		var colour: Color = Color(0.45, 0.55, 1.0) * 0.22 if layer == 0 else Color(1.6, 1.7, 2.0)
		for index: int in line.size() - 1:
			var share: float = float(index) / float(line.size() - 1)
			var bright: float = lerpf(from_bright, to_bright, share)
			var side: Vector2 = Vector2(half, 0.0) * lerpf(1.0, 0.6, share)
			var spots: Array[Vector2] = [line[index] - side, line[index], line[index] + side, line[index + 1] - side, line[index + 1], line[index + 1] + side]
			for corner: int in [0, 1, 3, 1, 4, 3, 1, 2, 4, 2, 5, 4]:
				# Brightest down the middle and nothing at the edges.
				var middle: float = 1.0 if corner == 1 or corner == 4 else 0.0
				tool.set_color(Color(colour.r, colour.g, colour.b, 1.0) * Color(1.0, 1.0, 1.0, bright * middle))
				tool.add_vertex(Vector3(spots[corner].x, spots[corner].y, 0.0))
