class_name Finds
extends Node3D
## Scatters a few boat parts down the gutter at the start of each run for
## the kid to find, and hangs a small paper tag over each one so a small
## child can see there is something there. Kinds the kid has never had
## turn up more often than ones already in the pocket.

## The kid has picked one up.
signal found(kind: BoatPart)
## A torn page of the origami book was picked out of the water.
signal found_page(fold: StringName)

@export var tuning: Tuning
@export var street: Street
@export var flow: FlowField

## The fold whose torn page is caught in this gutter. Empty if there is none to find.
var page: StringName = &""

var _finds: Array[Find] = []
var _tags: Dictionary[Find, FindTag] = {}
var _layer: CanvasLayer = null
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _made: int = 0


func _ready() -> void:
	_random.randomize()
	_layer = CanvasLayer.new()
	_layer.layer = 0
	add_child(_layer)


## Takes away what was left from the last run and sets out new finds.
func scatter() -> void:
	clear()
	var kinds: Array[BoatPart] = []
	var chances: PackedFloat32Array = PackedFloat32Array()
	for kind: BoatPart in tuning.parts.values():
		if kind.find_chance <= 0.0:
			continue
		kinds.append(kind)
		chances.append(kind.find_chance * (1.0 if Pocket.has(kind) else tuning.find_new_bias))
	var first: float = tuning.launch_distance + tuning.find_first
	var last: float = street.drain_start() - 2.0
	if not page.is_empty() and last > first:
		# The torn page is always caught in the same place, so it can be found again.
		var torn: Find = Find.new()
		torn.tuning = tuning
		torn.flow = flow
		torn.street = street
		torn.page = page
		torn.course = Vector2(lerpf(first, last, tuning.page_caught_at), tuning.channel_offset + tuning.find_spread * 0.5)
		_made += 1
		torn.variety = _made
		torn.taken.connect(_on_taken.bind(torn))
		add_child(torn)
		_finds.append(torn)
		var torn_tag: FindTag = FindTag.new()
		torn_tag.words = "Torn page"
		torn_tag.visible = false
		_layer.add_child(torn_tag)
		_tags[torn] = torn_tag
	if kinds.is_empty():
		return
	for index: int in tuning.finds_per_run:
		if last <= first:
			break
		var find: Find = Find.new()
		find.tuning = tuning
		find.flow = flow
		find.street = street
		find.kind = kinds[_random.rand_weighted(chances)]
		# Spread down the gutter, each somewhere in its own stretch.
		var share: float = (float(index) + _random.randf()) / float(tuning.finds_per_run)
		find.course = Vector2(lerpf(first, last, share), tuning.channel_offset + _random.randf_range(0.02, tuning.find_spread))
		_made += 1
		find.variety = _made
		find.taken.connect(_on_taken.bind(find))
		add_child(find)
		_finds.append(find)
		var tag: FindTag = FindTag.new()
		tag.words = find.kind.display_name
		tag.visible = false
		_layer.add_child(tag)
		_tags[find] = tag


func clear() -> void:
	for find: Find in _finds:
		(_tags[find] as FindTag).queue_free()
		find.queue_free()
	_finds.clear()
	_tags.clear()


## How many are still waiting to be found.
func count() -> int:
	return _finds.size()


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var screen: Rect2 = get_viewport().get_visible_rect()
	var shown: Array[Rect2] = []
	for find: Find in _finds:
		var tag: FindTag = _tags[find]
		var above: Vector3 = find.global_position + Vector3.UP * tuning.find_tag_height
		var away: float = INF if camera == null else camera.global_position.distance_to(above)
		tag.visible = (
			camera != null and not camera.is_position_behind(above) and away <= tuning.find_tag_range
			and not get_viewport().disable_3d
		)
		if not tag.visible:
			continue
		var spot: Vector2 = camera.unproject_position(above)
		# A tag stays whole on the screen while its find is on it, and never
		# lies under a panel or over another tag: it waits until it is clear.
		var where: Rect2 = Rect2(
			(spot - Vector2(tag.size.x * 0.5, tag.size.y)).clamp(screen.position, screen.end - tag.size), tag.size
		)
		tag.visible = screen.has_point(spot) and not Hud.covers(where)
		for other: Rect2 in shown:
			if other.intersects(where):
				tag.visible = false
		if tag.visible:
			tag.position = where.position
			shown.append(where)


func _on_taken(find: Find) -> void:
	if not _finds.has(find):
		return
	_finds.erase(find)
	(_tags[find] as FindTag).queue_free()
	_tags.erase(find)
	flow.splash(find.global_position, 0.05, 0.004)
	if not find.page.is_empty():
		page = &""
		found_page.emit(find.page)
	else:
		Pocket.find(find.kind)
		found.emit(find.kind)
	find.queue_free()


## The tag over a find: a small paper pill with a diamond and the part's
## name, drawn once and then only moved.
class FindTag:
	extends Control

	var words: String = ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_to_group(Style.STYLED)
		var high: float = Style.T_CAPTION * 2.1
		var wide: float = Style.sans(600.0).get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, Style.T_CAPTION).x
		size = Vector2(wide + high * 1.55, high + Style.T_CAPTION * 0.6)

	func restyle() -> void:
		queue_redraw()

	func _draw() -> void:
		var high: float = Style.T_CAPTION * 2.1
		var pill: Rect2 = Rect2(Vector2.ZERO, Vector2(size.x, high))
		Style.draw_box(self, pill, Style.paper(), high * 0.5, Style.ink(), Style.STROKE)
		# The pointer under the pill.
		var tip: Vector2 = Vector2(size.x * 0.5, size.y)
		draw_colored_polygon(
			PackedVector2Array([tip, Vector2(tip.x - high * 0.22, high - 1.0), Vector2(tip.x + high * 0.22, high - 1.0)]), Style.ink()
		)
		var middle: Vector2 = Vector2(high * 0.62, high * 0.5)
		var reach: float = high * 0.2
		draw_colored_polygon(PackedVector2Array([
			middle + Vector2(0.0, -reach), middle + Vector2(reach, 0.0), middle + Vector2(0.0, reach), middle + Vector2(-reach, 0.0),
		]), Style.lit(1))
		Style.draw_words(
			self, Style.sans(600.0), Vector2(high * 1.05, high * 0.5 + Style.T_CAPTION * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			Style.T_CAPTION, Style.ink(),
		)
