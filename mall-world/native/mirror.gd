extends Node
## Still water shows the world upside down. A second camera, the main one reflected in the water's surface,
## draws what is above the water; the water's shader lays that picture over itself (shaders/water.gdshader).

var game
var view: DreamView
var plane_y = null
var kind := ""


func _ready() -> void:
	view = DreamView.new()
	view.name = "MirrorView"
	view.scale = 0.75
	add_child(view)


## y: the height of the water, or null for no mirror. what: "ocean" or "pool".
func set_plane(y, what := "ocean") -> void:
	if (y == null) == (plane_y == null) and (y == null or (is_equal_approx(y, plane_y) and what == kind)):
		return
	plane_y = y
	kind = what
	var active: bool = y != null and not World.lite.has("nomirror")
	view.on(active)
	RenderingServer.global_shader_parameter_set("mirror_y", (y - 0.02) if y != null else -1000.0)
	# out at sea only what is out of doors is worth drawing twice; round the fountain, the whole court
	view.cam.cull_mask = (World.L_SUN if what == "ocean" else World.SEEN) | World.L_MIRROR
	for m in game.world.waters:
		var mine: bool = active and m.resource_name == what
		m.set_shader_parameter("mirror_on", mine)
		if mine:
			m.set_shader_parameter("mirror_tex", view.get_texture())


func sync_env(e: Environment) -> void:
	if plane_y != null:
		view.follow(e)


func update() -> void:
	if plane_y == null:
		return
	var main: Camera3D = game.cam
	view.fit(get_viewport(), main)
	var h: float = plane_y
	var t := main.global_transform
	var flip := Vector3(1, -1, 1)
	var p := t.origin
	p.y = 2.0 * h - p.y
	# the reflected axes make a left-handed set; turning the up axis over makes it a camera again, with its picture upside down
	view.cam.global_transform = Transform3D(Basis(t.basis.x * flip, -(t.basis.y * flip), t.basis.z * flip), p)
