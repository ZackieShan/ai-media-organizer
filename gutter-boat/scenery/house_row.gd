class_name HouseRow
extends RefCounted
## Which houses stand along a street, and where. The scenery builds them
## from this, and the street reads it too, so that it can level the lawn
## where a front walk or a driveway crosses it.

const KINDS: Array[StringName] = [&"house_a", &"house_b", &"house_c"]
## How wide the houses built in Blender are, in the same order.
const PLAIN_WIDTHS: Array[float] = [7.7, 6.7, 8.6]
## How far each one's middle stands behind the line of house fronts.
const PLAIN_BACK: float = 3.0
## Where a generated house's front door is: metres to your right of its
## middle as you face it from the street.
const DOORS: Dictionary[StringName, float] = {&"house_a": -0.3, &"house_b": 1.3, &"house_c": -0.55}
## Where a generated house's garage door is, the same way, and how wide.
const GARAGES: Dictionary[StringName, Vector2] = {&"house_c": Vector2(-4.1, 3.4)}


## One house in the row.
class House:
	var kind: StringName = &"house_a"
	## -1 behind the near sidewalk, 1 behind the far one.
	var side: float = -1.0
	## Distance along the street of its middle. The first and the last can be off the ends.
	var middle: float = 0.0
	## How much bigger or smaller than its model it is.
	var size: float = 1.0
	## How far its middle stands behind the line of house fronts.
	var back: float = 3.0
	var color: Color = Color.WHITE
	var is_lit: bool = false

	## Distance along the street of something this far to your right of its middle as you face it.
	func along(right: float) -> float:
		return middle - side * right * size

	## Distance along the street of its front door.
	func door() -> float:
		return along(HouseRow.DOORS.get(kind, 0.0) if Props.has_generated(kind) else 0.0)

	func has_garage() -> bool:
		return Props.has_generated(kind) and HouseRow.GARAGES.has(kind)


## The houses along a street [param length] metres long. The same every time.
static func plan(tuning: Tuning, length: float) -> Array[House]:
	var houses: Array[House] = []
	if tuning.setting == "park":
		return houses
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 2121
	var widths: Array[float] = PLAIN_WIDTHS.duplicate()
	var backs: Array[float] = [PLAIN_BACK, PLAIN_BACK, PLAIN_BACK]
	for index: int in KINDS.size():
		if Props.has_generated(KINDS[index]):
			# A generated house is the size it was fitted to, and its porch comes up to the line.
			var size: Vector3 = Props.mesh(KINDS[index]).get_aabb().size
			widths[index] = size.x
			backs[index] = size.z * 0.5
	for side: float in [-1.0, 1.0]:
		var distance: float = random.randf_range(-2.0, 1.0)
		var last: int = -1
		# Continue the neighbourhood into the mist beyond the drain.
		var beyond: float = 56.0 if tuning.setting == "houses" and not tuning.stream_bed else 6.0
		while distance < length + beyond:
			var kind: int = random.randi() % KINDS.size()
			# Not the same house twice running.
			if kind == last:
				kind = (kind + 1) % KINDS.size()
			last = kind
			var house: House = House.new()
			house.kind = KINDS[kind]
			house.side = side
			house.size = random.randf_range(0.92, 1.08)
			house.middle = distance + widths[kind] * house.size * 0.5
			house.back = backs[kind] * house.size
			house.color = tuning.house_colors[random.randi() % tuning.house_colors.size()]
			house.is_lit = random.randf() < tuning.window_lit_share
			houses.append(house)
			distance += widths[kind] * house.size + random.randf_range(1.5, 4.0)
	return houses


## True if this street's houses have front walks and driveways across their lawns.
static func has_walks(tuning: Tuning) -> bool:
	return tuning.setting == "houses" and tuning.lawn_width > 0.0


## The paving that crosses the lawn on one side: for each strip, the
## distance along the street of its middle (x) and its width (y).
static func paving(tuning: Tuning, length: float, side: float) -> Array[Vector2]:
	var strips: Array[Vector2] = []
	if not has_walks(tuning):
		return strips
	if tuning.car_wash and side < 0.0:
		# The driveway the car is being washed on, just below the hose.
		strips.append(Vector2(car_wash_distance(tuning), 3.2))
	for house: House in plan(tuning, length):
		if house.side != side:
			continue
		if house.door() > 1.0 and house.door() < length - 1.0:
			strips.append(Vector2(house.door(), tuning.walk_width))
		if house.has_garage():
			var garage: Vector2 = GARAGES[house.kind]
			var middle: float = house.along(garage.x)
			if middle > 2.5 and middle < length - 2.5:
				strips.append(Vector2(middle, garage.y * house.size))
	return strips


## Where along the street the car being washed stands.
static func car_wash_distance(tuning: Tuning) -> float:
	return tuning.hose_distance + 2.6


## Everywhere the lawn on one side has to lie smooth: under its paving, and
## under the pool. For each, the distance along the street (x) and the width (y).
static func level_spots(tuning: Tuning, length: float, side: float) -> Array[Vector2]:
	var spots: Array[Vector2] = paving(tuning, length, side)
	if tuning.pool and side < 0.0 and has_walks(tuning):
		spots.append(Vector2(tuning.pipe_distance, 4.2))
	return spots
