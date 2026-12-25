class_name Whirlpool
extends FlowObstacle
## A whirlpool over a broken grate in the gutter bed. The water turns on
## itself and draws toward the middle, so a boat that wanders in is spun,
## slowed and sometimes held. It grows with the storm: a trickle barely
## stirs, a downpour spins hard enough to throw the water back upstream
## along the curb.

const FOAM: Color = Color(0.93, 0.98, 0.98, 0.65)
const GRATE: Color = Color(0.08, 0.07, 0.1)
const ARMS: int = 4

@export var flow: FlowField
@export var storm: Storm

var _turn: float = 0.0
## The storm strength the flow was last worked out for.
var _baked_storm: float = -1.0

@onready var _spiral: MeshInstance3D = $Spiral
@onready var _grate: MeshInstance3D = $Grate


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var middle: Vector3 = street.to_world(
		distance(), tuning.whirlpool_offset, street.profile_height(tuning.whirlpool_offset)
	)
	global_transform = Transform3D(Basis.IDENTITY, middle)
	_spiral.mesh = _build_spiral()
	_grate.mesh = _build_grate()
	_grate.position = Vector3(0.0, 0.004, 0.0)


func _process(delta: float) -> void:
	flow.prepare()
	if absf(storm.intensity - _baked_storm) > 0.04:
		flow_changed.emit(self)
	var water: FlowSample = flow.sample_course(distance(), tuning.whirlpool_offset)
	var speed: float = flow.channel_speed_at(distance())
	_turn += delta * tuning.whirlpool_spin * _vigour() * speed / tuning.whirlpool_radius
	_spiral.visible = water.depth > 0.012
	_spiral.global_position = Vector3(global_position.x, water.surface_y + 0.004, global_position.z)
	# Seen from above the water turns the same way the current is bent.
	_spiral.rotation = Vector3(0.0, -_turn, 0.0)
	var strength: float = clampf(_vigour() * 1.2, 0.0, 1.0)
	(_spiral.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color = Color(
		FOAM.r, FOAM.g, FOAM.b, FOAM.a * strength
	)


func distance() -> float:
	return tuning.whirlpool_distance


func reach_upstream() -> float:
	return tuning.whirlpool_radius * 2.0


func reach_downstream() -> float:
	return tuning.whirlpool_radius * 2.0


func shape_flow(along: float, offset: float, cell: FlowCell) -> void:
	var radius: float = tuning.whirlpool_radius
	var forward: float = along / radius
	var sideways: float = (offset - tuning.whirlpool_offset) / radius
	var from_middle: float = sqrt(forward * forward + sideways * sideways)
	var strength: float = 1.0 - smoothstep(0.35, 1.7, from_middle)
	if strength <= 0.0:
		return
	_baked_storm = storm.intensity
	var vigour: float = _vigour()
	# Most of the water that reaches the middle goes down through the grate,
	# so the current that would carry a boat straight past dies away.
	cell.speed_scale *= lerpf(1.0, tuning.whirlpool_through, strength * vigour)
	# Turning: the current is sped up on the road side and thrown back along
	# the curb, which is where a boat riding the gutter's low line meets it.
	var spin: float = tuning.whirlpool_spin * strength * vigour
	cell.speed_scale += spin * sideways
	cell.side_push -= spin * forward
	# Drawing in toward the middle.
	var pull: float = tuning.whirlpool_pull * strength * vigour
	cell.speed_scale -= pull * forward
	cell.side_push -= pull * sideways
	# The surface dips in the middle and breaks up around the rim.
	cell.depth_scale *= 1.0 - tuning.whirlpool_dimple * storm.intensity * (1.0 - smoothstep(0.0, 0.7, from_middle))
	cell.roughness += 0.5 * vigour * bump(from_middle, 0.9, 0.5)


## How hard the whirlpool is working, from its calm share in a drizzle to 1 in a downpour.
func _vigour() -> float:
	return lerpf(tuning.whirlpool_calm, 1.0, storm.intensity)


## Curved arms of foam that turn on the water.
func _build_spiral() -> ArrayMesh:
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps: int = 7
	for arm: int in ARMS:
		var start: float = TAU * float(arm) / float(ARMS)
		for step: int in steps:
			var from: float = float(step) / float(steps)
			var to: float = float(step + 1) / float(steps)
			var a: Vector3 = _spiral_point(start, from, -1.0)
			var b: Vector3 = _spiral_point(start, from, 1.0)
			var c: Vector3 = _spiral_point(start, to, 1.0)
			var d: Vector3 = _spiral_point(start, to, -1.0)
			for point: Vector3 in [a, c, b, a, d, c]:
				surface.set_normal(Vector3.UP)
				surface.add_vertex(point)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = FOAM
	surface.set_material(material)
	return surface.commit()


func _spiral_point(start: float, along: float, side: float) -> Vector3:
	var reach: float = tuning.whirlpool_radius * lerpf(0.1, 0.8, along)
	var angle: float = start + along * 2.6
	var width: float = tuning.whirlpool_radius * 0.045 * sin(along * PI)
	reach += side * width
	return Vector3(cos(angle) * reach, 0.0, sin(angle) * reach)


## The broken grate on the bed under the whirlpool.
func _build_grate() -> ArrayMesh:
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 7
	var radius: float = tuning.whirlpool_radius * 0.45
	var slope: float = tuning.pan_slope
	for side: int in sides:
		var from: float = TAU * float(side) / float(sides)
		var to: float = TAU * float(side + 1) / float(sides)
		for point: Vector3 in [
			Vector3.ZERO,
			Vector3(cos(to), 0.0, sin(to)) * radius,
			Vector3(cos(from), 0.0, sin(from)) * radius,
		]:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(point)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = GRATE
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(material)
	# Lie along the slope of the gutter pan.
	_grate.basis = Basis.looking_at(-street.tangent_at(distance()), Vector3.UP).rotated(
		street.tangent_at(distance()), -atan(slope)
	)
	return surface.commit()
