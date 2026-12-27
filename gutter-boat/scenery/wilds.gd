class_name Wilds
extends RefCounted
## What grows along a stream, for the three settings that have one:
## "backyard" (a ditch behind the houses, fences and all), "woods" and
## "desert". Everything stands on the stream's own banks (StreamBed.spot),
## in crowds that are drawn together.

var _scenery: Node3D
var _tuning: Tuning
var _bed: StreamBed
var _length: float = 0.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(scenery: Node3D, street: Street, tuning: Tuning) -> void:
	_scenery = scenery
	_tuning = tuning
	_bed = street.stones as StreamBed
	_length = street.length
	_random.seed = 40 + tuning.stream_seed


func build() -> void:
	if _bed == null:
		return
	_build_logs()
	match _tuning.setting:
		"backyard":
			_build_backyard()
		"woods":
			_build_woods()
		"desert":
			_build_desert()


## A tall fence at the bottom of each garden, garden trees, and a ditch
## nobody mows: long grass, dandelions and nettles.
func _build_backyard() -> void:
	_crowd(&"grass_tuft", _tuning.grass_tufts, Vector2(0.02, 2.6), Vector2(0.9, 2.2), 1.6)
	_crowd(&"dandelion", 110, Vector2(0.1, 2.4), Vector2(0.8, 1.4), 1.2)
	_crowd(&"nettle", 170, Vector2(0.15, 1.6), Vector2(1.0, 2.0), 1.0, 7)
	_crowd(&"weed_a", 130, Vector2(-0.1, 1.2), Vector2(0.6, 1.2), 1.2)
	_crowd(&"fern_b", 26, Vector2(0.1, 1.2), Vector2(0.5, 0.9), 1.0)
	_crowd(&"sprig", 90, Vector2(0.4, 2.6), Vector2(0.8, 1.5), 1.0, 6)
	for kind: StringName in [&"tree_a", &"tree_b", &"tree_c"]:
		_row(kind, _tuning.tree_spacing * 3.0, Vector2(3.6, 8.0), Vector2(0.7, 1.1), 0.2)


## Trees close on both sides, ferns down to the water, stumps, logs and
## rocks in the leaves.
func _build_woods() -> void:
	_crowd(&"fern_a", 210, Vector2(0.12, 6.0), Vector2(0.5, 1.15), 1.8, 4)
	_crowd(&"fern_b", 240, Vector2(0.05, 5.0), Vector2(0.5, 1.2), 1.8, 4)
	_crowd(&"weed_b", 160, Vector2(-0.1, 1.4), Vector2(0.6, 1.3), 1.0)
	_crowd(&"sprig", 150, Vector2(0.3, 5.0), Vector2(0.8, 1.7), 1.3, 5)
	_crowd(&"grass_tuft", _tuning.grass_tufts, Vector2(0.02, 1.6), Vector2(0.6, 1.4), 1.4)
	_crowd(&"tree_stump", 7, Vector2(0.9, 5.0), Vector2(0.5, 0.9), 1.0)
	_crowd(&"fallen_log", 6, Vector2(2.2, 7.0), Vector2(0.6, 1.0), 1.0, 1, 0.12)
	_crowd(&"stream_rock_d", 16, Vector2(0.9, 7.0), Vector2(0.3, 0.8), 1.2, 1, 0.12)
	_crowd(&"boulder", 9, Vector2(1.6, 9.0), Vector2(0.4, 1.1), 1.0, 1, 0.15)
	for row: Vector2 in [Vector2(1.5, 3.2), Vector2(3.6, 7.0), Vector2(7.0, 12.0)]:
		_row(&"tree_b", _tuning.tree_spacing * 2.2, row, Vector2(0.8, 1.4), 0.25)
		_row(&"tree_c", _tuning.tree_spacing * 2.6, row, Vector2(0.8, 1.4), 0.25)
		_row(&"pine_tree", _tuning.tree_spacing * 1.6, row, Vector2(0.7, 1.3), 0.25)


## Sand, boulders, low grey bushes, and here and there a quiver tree.
func _build_desert() -> void:
	_crowd(&"bush_a", 70, Vector2(0.35, 11.0), Vector2(0.6, 1.4), 1.4, 2)
	_crowd(&"bush_b", 130, Vector2(0.15, 9.0), Vector2(0.5, 1.2), 1.5, 3)
	_crowd(&"grass_tuft", _tuning.grass_tufts, Vector2(0.1, 5.0), Vector2(0.6, 1.3), 1.5, 5)
	_crowd(&"desert_rock_a", 60, Vector2(0.4, 11.0), Vector2(0.15, 1.3), 1.5, 2, 0.07)
	_crowd(&"desert_rock_b", 60, Vector2(0.3, 11.0), Vector2(0.15, 1.5), 1.5, 2, 0.07)
	_row(&"quiver_tree", _tuning.tree_spacing * 1.5, Vector2(1.6, 9.0), Vector2(0.8, 1.7), 0.03)


## Logs lying across from bank to bank, each propped on a rock at both ends
## so that there is room for a boat to go under.
func _build_logs() -> void:
	for distance: float in _tuning.log_distances:
		var ends: Array[Vector3] = []
		for offset: float in [_tuning.channel_offset - 1.35, _tuning.channel_offset + 1.45]:
			var foot: Vector3 = _bed.spot(distance + 0.12 * signf(offset), offset)
			var rock: Transform3D = Transform3D(Basis(Vector3.UP, distance + offset).scaled(Vector3.ONE * 0.42), foot + Vector3.DOWN * 0.05)
			_show(_tuning.stream_rocks[int(offset * 3.0 + 8.0) % _tuning.stream_rocks.size()], [rock])
			ends.append(foot)
		# Its underside is clear of the water by this much at the least.
		var clear: float = _bed.spot(distance, _tuning.channel_offset).y + 0.44
		ends[0].y = maxf(ends[0].y + 0.3, clear + 0.03)
		ends[1].y = maxf(ends[1].y + 0.3, clear)
		var way: Vector3 = (ends[1] - ends[0]).normalized()
		var side: Vector3 = way.cross(Vector3.UP).normalized()
		var lying: Transform3D = Transform3D(Basis(way, side.cross(way), side), (ends[0] + ends[1]) * 0.5 + Vector3.DOWN * 0.02)
		_show(&"mossy_log", [lying])


## [param count] of one plant scattered along both banks. [param back] is
## how far from the water's edge they can be, thickest nearest it by
## [param lean], and [param clump] is how many come up together.
func _crowd(kind: StringName, count: int, back: Vector2, size: Vector2, lean: float, clump: int = 1, sink: float = 0.01) -> void:
	var places: Array[Transform3D] = []
	var at: Vector2 = Vector2.ZERO
	var side: float = 1.0
	for index: int in count:
		if index % clump == 0:
			side = -1.0 if _random.randf() < 0.55 else 1.0
			at = Vector2(_random.randf_range(-3.0, _length + 0.5), lerpf(back.x, back.y, pow(_random.randf(), lean)))
		var here: Vector2 = at
		if clump > 1:
			here += Vector2(_random.randfn(0.0, 0.22), _random.randfn(0.0, 0.16)) * (1.0 + at.y * 0.3)
		var out: float = maxf(here.y, back.x)
		var scale: float = _random.randf_range(size.x, size.y)
		if _is_in_the_way(here.x, side, out, scale):
			continue
		places.append(_stood(here.x, side, out, scale, sink))
	_show(kind, places)


## Trees about [param apart] metres from one another down each bank.
func _row(kind: StringName, apart: float, back: Vector2, size: Vector2, sink: float) -> void:
	var places: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		var along: float = _random.randf_range(-6.0, apart - 6.0)
		while along < _length + 9.0:
			var out: float = _random.randf_range(back.x, maxf(minf(back.y, _tuning.lawn_width - 0.5), back.x + 0.3))
			# The end is under a lane, and nothing grows there.
			if along < _length - 2.6 or out > 6.0:
				places.append(_stood(along, side, out, _random.randf_range(size.x, size.y), sink))
			along += apart * _random.randf_range(0.6, 1.5)
	_show(kind, places)


## True where a thing would stand between the camera and the boat, or on the bank over the pipe.
func _is_in_the_way(along: float, side: float, out: float, size: float) -> bool:
	if along > _length - 3.4 and out < 5.5:
		return true
	# Nor on the building mat, or leaning over it.
	if _bed.from_mat(along, -out if side < 0.0 else _tuning.pan_width + out) < 0.06 + size * 0.5:
		return true
	# The camera runs along just out from the water.
	return side > 0.0 and out < 0.55 and size > 0.62


func _stood(along: float, side: float, out: float, size: float, sink: float) -> Transform3D:
	var offset: float = -out if side < 0.0 else _tuning.pan_width + out
	var foot: Vector3 = _bed.spot(along, offset) + Vector3.DOWN * sink * size
	return Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * size), foot)


func _show(kind: StringName, places: Array[Transform3D]) -> void:
	# One course-wide MultiMesh sends every plant to the shadow and
	# colour passes even if just one fern is in view. Keep small patches
	# together so the renderer can cull banks and choose LOD locally.
	var undergrowth := String(kind) in Props.SCANNED_LEAVES or kind == &"grass_tuft"
	var span := 4.0 if undergrowth else 10.0
	var groups: Dictionary[Vector2i, Array] = {}
	for place: Transform3D in places:
		var key := Vector2i(floori(place.origin.x / span), floori(place.origin.z / span))
		if not groups.has(key):
			groups[key] = []
		groups[key].append(place)
	for group: Array in groups.values():
		_patch(kind, group, undergrowth)


func _patch(kind: StringName, places: Array, undergrowth: bool) -> void:
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = Props.mesh(kind)
	many.instance_count = places.size()
	for index: int in places.size():
		many.set_instance_transform(index, places[index])
	var shown: MultiMeshInstance3D = MultiMeshInstance3D.new()
	shown.multimesh = many
	if undergrowth:
		shown.visibility_range_end = 12.0
		shown.visibility_range_end_margin = 1.0
		shown.lod_bias = 0.5
	if kind == &"grass_tuft":
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scenery.add_child(shown)
	shown.global_transform = Transform3D.IDENTITY
