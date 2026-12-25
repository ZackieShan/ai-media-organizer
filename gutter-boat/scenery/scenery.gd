class_name Scenery
extends Node3D
## The dark neighbourhood around the gutter: streetlamps that throw warm
## pools of light on the wet road, and the black shapes of houses with a few
## windows still lit. Placeholder art, built in code. Nothing here touches
## the water or the boats.

@export var tuning: Tuning
@export var street: Street

var _lamps: Array[SpotLight3D] = []
var _bulbs: Array[StandardMaterial3D] = []
var _flicker: float = 1.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_random.seed = 21
	_build_lamps()
	_build_houses()


func _process(delta: float) -> void:
	if _lamps.is_empty() or tuning.lamp_flicker <= 0.0:
		return
	# One lamp has a bad bulb. It dips now and then and comes back.
	if _random.randf() < tuning.lamp_flicker * delta:
		_flicker = _random.randf_range(0.15, 0.5)
	_flicker = minf(_flicker + delta * 3.0, 1.0)
	var index: int = mini(1, _lamps.size() - 1)
	_lamps[index].light_energy = tuning.lamp_energy * _flicker
	_bulbs[index].emission_energy_multiplier = 3.0 * _flicker


func _build_lamps() -> void:
	var pole_material: StandardMaterial3D = StandardMaterial3D.new()
	pole_material.albedo_color = Color(0.05, 0.05, 0.07)
	pole_material.roughness = 0.6
	var distance: float = tuning.lamp_first_distance
	while distance < street.length:
		var foot: Vector3 = street.to_world(distance, -1.2, tuning.curb_height)
		var across: Vector3 = street.road_dir_at(distance)
		var along: Vector3 = street.tangent_at(distance)
		var lamp: Node3D = Node3D.new()
		add_child(lamp)
		lamp.global_transform = Transform3D(Basis(across, Vector3.UP, -along), foot)

		var pole: MeshInstance3D = MeshInstance3D.new()
		var pole_mesh: CylinderMesh = CylinderMesh.new()
		pole_mesh.top_radius = 0.04
		pole_mesh.bottom_radius = 0.07
		pole_mesh.height = tuning.lamp_height
		pole_mesh.radial_segments = 6
		pole_mesh.rings = 1
		pole.mesh = pole_mesh
		pole.material_override = pole_material
		pole.position = Vector3(0.0, tuning.lamp_height * 0.5, 0.0)
		lamp.add_child(pole)

		# The arm leans out over the gutter, with the lamp head at its end.
		var arm: MeshInstance3D = MeshInstance3D.new()
		var arm_mesh: BoxMesh = BoxMesh.new()
		arm_mesh.size = Vector3(tuning.lamp_arm, 0.05, 0.05)
		arm.mesh = arm_mesh
		arm.material_override = pole_material
		arm.position = Vector3(tuning.lamp_arm * 0.5, tuning.lamp_height, 0.0)
		lamp.add_child(arm)

		var head: MeshInstance3D = MeshInstance3D.new()
		var head_mesh: BoxMesh = BoxMesh.new()
		head_mesh.size = Vector3(0.34, 0.07, 0.16)
		head.mesh = head_mesh
		var bulb: StandardMaterial3D = StandardMaterial3D.new()
		bulb.albedo_color = tuning.lamp_color
		bulb.emission_enabled = true
		bulb.emission = tuning.lamp_color
		bulb.emission_energy_multiplier = 3.0
		head.material_override = bulb
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.position = Vector3(tuning.lamp_arm, tuning.lamp_height - 0.05, 0.0)
		lamp.add_child(head)

		var light: SpotLight3D = SpotLight3D.new()
		light.light_color = tuning.lamp_color
		light.light_energy = tuning.lamp_energy
		light.spot_range = tuning.lamp_height * 2.2
		light.spot_angle = tuning.lamp_cone
		light.spot_angle_attenuation = 0.6
		light.spot_attenuation = 0.8
		light.shadow_enabled = true
		light.position = Vector3(tuning.lamp_arm, tuning.lamp_height - 0.12, 0.0)
		light.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		lamp.add_child(light)
		_lamps.append(light)
		_bulbs.append(bulb)
		distance += tuning.lamp_spacing


## A row of house shapes behind each sidewalk: a dark box, a dark roof and a
## few windows, some of them lit.
func _build_houses() -> void:
	var walls: SurfaceTool = SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lit: SurfaceTool = SurfaceTool.new()
	lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var to_local_space: Transform3D = global_transform.affine_inverse()
	var near_edge: float = -tuning.sidewalk_width - tuning.house_setback
	var far_edge: float = tuning.road_width + tuning.sidewalk_width + tuning.house_setback
	for side: float in [-1.0, 1.0]:
		var distance: float = _random.randf_range(1.0, 4.0)
		while distance < street.length + 6.0:
			var width: float = _random.randf_range(5.0, 7.5)
			var height: float = _random.randf_range(2.8, 4.6)
			var depth: float = _random.randf_range(4.0, 6.0)
			var edge: float = near_edge if side < 0.0 else far_edge
			var at: float = clampf(distance, 0.0, street.length)
			var ground: Vector3 = street.to_world(at, edge + side * depth * 0.5, tuning.curb_height - 0.3)
			ground -= street.tangent_at(at) * (at - distance)
			# Local X runs along the street, local Z points at the street.
			var frame: Transform3D = to_local_space * Transform3D(
				Basis(street.tangent_at(at), Vector3.UP, street.road_dir_at(at) * -side).orthonormalized(),
				ground,
			)
			var shade: float = _random.randf_range(0.8, 1.2)
			_add_house(walls, frame, Vector3(width, height, depth), tuning.house_color * shade)
			_add_windows(lit, frame, Vector3(width, height, depth))
			distance += width + _random.randf_range(1.5, 4.0)

	var wall_material: StandardMaterial3D = StandardMaterial3D.new()
	wall_material.vertex_color_use_as_albedo = true
	wall_material.vertex_color_is_srgb = true
	wall_material.roughness = 1.0
	wall_material.metallic_specular = 0.0
	walls.set_material(wall_material)
	var houses: MeshInstance3D = MeshInstance3D.new()
	houses.mesh = walls.commit()
	add_child(houses)

	var window_material: StandardMaterial3D = StandardMaterial3D.new()
	window_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	window_material.vertex_color_use_as_albedo = true
	window_material.vertex_color_is_srgb = true
	window_material.disable_fog = true
	lit.set_material(window_material)
	var windows: MeshInstance3D = MeshInstance3D.new()
	windows.mesh = lit.commit()
	windows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(windows)


func _add_house(surface: SurfaceTool, frame: Transform3D, size: Vector3, color: Color) -> void:
	var half: Vector3 = size * 0.5
	var corners: Array[Vector3] = []
	for y: float in [0.0, size.y]:
		for point: Vector2 in [
			Vector2(-half.x, half.z), Vector2(half.x, half.z),
			Vector2(half.x, -half.z), Vector2(-half.x, -half.z),
		]:
			corners.append(frame * Vector3(point.x, y, point.y))
	var middle: Vector3 = frame * Vector3(0.0, half.y, 0.0)
	for wall: int in 4:
		var next: int = (wall + 1) % 4
		_add_quad(
			surface, corners[wall], corners[next], corners[next + 4], corners[wall + 4],
			middle, color * (1.0 if wall % 2 == 0 else 0.8),
		)
	# A pitched roof with its ridge along the street.
	var rise: float = size.x * 0.22
	var ridge_left: Vector3 = frame * Vector3(-half.x, size.y + rise, 0.0)
	var ridge_right: Vector3 = frame * Vector3(half.x, size.y + rise, 0.0)
	var roof: Color = color * 0.6
	_add_quad(surface, corners[4], corners[5], ridge_right, ridge_left, middle, roof)
	_add_quad(surface, corners[7], corners[6], ridge_right, ridge_left, middle, roof * 0.8)
	_add_triangle(surface, corners[4], corners[7], ridge_left, middle, color * 0.9)
	_add_triangle(surface, corners[5], corners[6], ridge_right, middle, color * 0.9)


## Windows on the wall that faces the street. Most are dark.
func _add_windows(surface: SurfaceTool, frame: Transform3D, size: Vector3) -> void:
	var count: int = 3
	var middle: Vector3 = frame * Vector3(0.0, size.y * 0.5, 0.0)
	for index: int in count:
		var x: float = size.x * (float(index) + 0.5) / float(count) - size.x * 0.5
		var color: Color = tuning.window_dark_color
		var roll: float = _random.randf()
		if roll < tuning.window_lit_share:
			color = tuning.window_color * _random.randf_range(0.7, 1.0)
		elif roll < tuning.window_lit_share + 0.08:
			# Somebody is still up watching television.
			color = tuning.window_tv_color
		var low: float = 1.0
		var high: float = minf(2.1, size.y - 0.4)
		var z: float = size.z * 0.5 + 0.02
		_add_quad(
			surface,
			frame * Vector3(x - 0.45, low, z), frame * Vector3(x + 0.45, low, z),
			frame * Vector3(x + 0.45, high, z), frame * Vector3(x - 0.45, high, z),
			middle, color,
		)


func _add_quad(
	surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3, color: Color
) -> void:
	_add_triangle(surface, a, b, c, inside, color)
	_add_triangle(surface, a, c, d, inside, color)


## Adds one flat-shaded triangle whose front faces away from [param inside].
func _add_triangle(
	surface: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, inside: Vector3, color: Color
) -> void:
	var normal: Vector3 = (p2 - p0).cross(p1 - p0).normalized()
	if normal.dot(p0 - inside) < 0.0:
		var swap: Vector3 = p1
		p1 = p2
		p2 = swap
		normal = -normal
	color.a = 1.0
	for point: Vector3 in [p0, p1, p2]:
		surface.set_color(color)
		surface.set_normal(normal)
		surface.add_vertex(point)
