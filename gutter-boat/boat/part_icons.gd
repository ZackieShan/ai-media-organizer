class_name PartIcons
extends RefCounted
## A picture of each kind of part, made by looking at the part itself: the
## same model the bench and the boat use, in a little room of its own with
## a light and a camera. So the picture of a thing always looks like the
## thing. Each is drawn once, the first time it is asked for, and kept.

## How big each picture is, in pixels.
const SIZE: int = 256
## Where the camera looks from: in front, to one side, and above.
const FROM: Vector3 = Vector3(0.62, 0.72, 0.86)

static var _rooms: Dictionary[BoatPart, SubViewport] = {}


## The picture of [param kind]. It is clear all round the part.
static func of(kind: BoatPart) -> Texture2D:
	if not _rooms.has(kind) or not is_instance_valid(_rooms[kind]):
		_rooms[kind] = _room(kind)
	return _rooms[kind].get_texture()


static func _room(kind: BoatPart) -> SubViewport:
	var room: SubViewport = SubViewport.new()
	room.size = Vector2i(SIZE, SIZE)
	room.own_world_3d = true
	room.transparent_bg = true
	room.msaa_3d = Viewport.MSAA_4X
	room.render_target_update_mode = SubViewport.UPDATE_ONCE
	var part: Node3D = PartLook.build(kind)
	room.add_child(part)
	var sky: Environment = Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color(0.0, 0.0, 0.0, 0.0)
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color(0.86, 0.88, 0.92)
	sky.ambient_light_energy = 0.75
	sky.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var camera: Camera3D = Camera3D.new()
	camera.environment = sky
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	# Big enough to hold the part whichever way it is longest, with a little air round it.
	var reach: float = Vector3(kind.width, kind.height, kind.length).length()
	if kind.shape == BoatPart.Shape.SAIL:
		reach = maxf(kind.height, sqrt(kind.sail_area) * 1.3)
	camera.size = reach * 1.12
	camera.near = 0.001
	camera.far = 4.0
	room.add_child(camera)
	camera.look_at_from_position(FROM.normalized(), Vector3.ZERO)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_energy = 1.25
	sun.shadow_enabled = false
	room.add_child(sun)
	sun.look_at_from_position(Vector3(-0.5, 1.0, 0.6), Vector3.ZERO)
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(room)
	return room
