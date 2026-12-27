class_name RegattaSurface
extends RefCounted
## Build a tiled sheet with UV in cell indices and tangents along the flow.
## The default grid starts at the origin and extends toward +X and -Z.
## Optional column centres and unit cross-stream directions follow bends.

const PIECE_COLUMNS := 64


## One small periodic slope texture serves every material. Mips remove
## fine crests that would be narrower than a pixel at grazing angles.
static var _ripples: ImageTexture


static func _ripple_map() -> ImageTexture:
	if _ripples == null:
		var noise := FastNoiseLite.new()
		noise.seed = 9
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.052
		noise.fractal_octaves = 2
		var slopes := noise.get_seamless_image(256, 256, false, false, 0.25)
		slopes.bump_map_to_normal_map(3.0)
		slopes.generate_mipmaps()
		_ripples = ImageTexture.create_from_image(slopes)
	return _ripples


static func build(parent: Node3D, material: ShaderMaterial, size: Vector2i, cell: Vector2,
		offset_min: float = 0.0, origins := PackedVector3Array(), directions := PackedVector3Array()) -> void:
	if size.x < 2 or size.y < 2 or (not origins.is_empty() and origins.size() != size.x) \
			or (not directions.is_empty() and directions.size() != size.x):
		push_error("Invalid surface dimensions or column frames")
		return
	material.set_shader_parameter(&"ripple_map", _ripple_map())
	material.set_shader_parameter(&"cell_size", cell)
	material.set_shader_parameter(&"offset_min", offset_min)
	var first: int = 0
	while first < size.x - 1:
		var last: int = mini(first + PIECE_COLUMNS, size.x - 1)
		var points: PackedVector3Array = PackedVector3Array()
		var normals: PackedVector3Array = PackedVector3Array()
		var tangents: PackedFloat32Array = PackedFloat32Array()
		var cells: PackedVector2Array = PackedVector2Array()
		var corners: PackedInt32Array = PackedInt32Array()
		for column: int in range(first, last + 1):
			var distance: float = (float(column) + 0.5) * cell.x
			var origin: Vector3 = Vector3(distance, 0.0, 0.0) if origins.is_empty() else origins[column]
			var across: Vector3 = Vector3.FORWARD if directions.is_empty() else directions[column]
			var downstream: Vector3 = across.cross(Vector3.UP)
			for row: int in size.y:
				var offset: float = offset_min + (float(row) + 0.5) * cell.y
				points.append(origin + across * offset)
				normals.append(Vector3.UP)
				tangents.append_array([downstream.x, downstream.y, downstream.z, 1.0])
				cells.append(Vector2(float(column), float(row)))
		for column: int in last - first:
			for row: int in size.y - 1:
				var a: int = column * size.y + row
				var b: int = a + 1
				var c: int = a + size.y + 1
				var d: int = a + size.y
				corners.append_array([a, b, c, a, c, d])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = cells
		arrays[Mesh.ARRAY_INDEX] = corners
		var piece_mesh: ArrayMesh = ArrayMesh.new()
		piece_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		piece_mesh.surface_set_material(0, material)
		var piece: MeshInstance3D = MeshInstance3D.new()
		piece.mesh = piece_mesh
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The shader moves the sheet up and down, so give culling some room.
		piece.extra_cull_margin = 1.0
		parent.add_child(piece)
		first = last
