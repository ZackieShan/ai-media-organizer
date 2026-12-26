class_name PaperScrap
extends Node3D
## The paper the wind has torn off a sail or a parasol. It is carried off
## tumbling, comes down on the water or the road, and what lands on the
## water goes away with it, dark and limp, until it is out of sight.

## The run tidies these away with the other pieces of the boat (Game.PIECES).
const PIECES: StringName = &"boat_pieces"

var tuning: Tuning
var flow: FlowField
var velocity: Vector3 = Vector3.ZERO

var _paper: ShaderMaterial = null
var _sheet: MeshInstance3D = null
var _age: float = 0.0
var _landed: float = -1.0
var _tumble: Vector3 = Vector3.ZERO
var _wide: float = 0.03


## Tears the paper off a part and lets the wind have it. [param at] is
## where the paper was, in the world.
static func fly(from: Node3D, at: Transform3D, kind: BoatPart, on: FlowField, with: Tuning) -> PaperScrap:
	var scrap: PaperScrap = PaperScrap.new()
	scrap.tuning = with
	scrap.flow = on
	scrap._wide = sqrt(kind.sail_area) * 0.8
	scrap._paper = PartLook.paper_look(kind.color)
	var body: RigidBody3D = from as RigidBody3D
	scrap.velocity = (body.linear_velocity if body != null else Vector3.ZERO) + Vector3.UP * 0.25
	from.get_parent().add_child(scrap)
	var turned: Basis = at.basis.orthonormalized()
	if turned.determinant() < 0.0:
		# Paper off a parasol that was inside out comes away as a mirror image. Turn it back.
		turned.x = -turned.x
	scrap.global_transform = Transform3D(turned, at.origin)
	scrap.reset_physics_interpolation()
	return scrap


func _ready() -> void:
	add_to_group(PIECES)
	# A ragged piece, bent along one fold.
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.randomize()
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim: PackedVector3Array = PackedVector3Array()
	for corner: int in 9:
		var around: float = TAU * float(corner) / 9.0
		var out: float = _wide * 0.5 * random.randf_range(0.55, 1.0)
		rim.append(Vector3(cos(around) * out, absf(cos(around)) * out * 0.35, sin(around) * out))
	for corner: int in 9:
		for point: Vector3 in [Vector3.ZERO, rim[corner], rim[(corner + 1) % 9]]:
			surface.set_smooth_group(0)
			surface.add_vertex(point)
	surface.generate_normals()
	surface.set_material(_paper)
	_sheet = MeshInstance3D.new()
	_sheet.mesh = surface.commit()
	add_child(_sheet)
	_tumble = Vector3(random.randf_range(-1.0, 1.0), random.randf_range(-1.0, 1.0), random.randf_range(-1.0, 1.0)).normalized()


func _physics_process(delta: float) -> void:
	_age += delta
	var under: FlowSample = flow.sample(global_position)
	var floor: float = maxf(under.surface_y, under.ground_y) + 0.001
	if _landed < 0.0:
		# In the air it goes where the air goes, falling slowly and sliding from side to side.
		var air: Vector3 = flow.air_velocity(global_position)
		var wanted: Vector3 = air + Vector3.DOWN * tuning.scrap_fall
		wanted += Vector3(sin(_age * 7.0), 0.0, cos(_age * 5.3)) * tuning.scrap_fall * 0.6
		velocity = velocity.lerp(wanted, 1.0 - exp(-delta * 6.0))
		global_position += velocity * delta
		var spin: float = (2.0 + velocity.length() * 6.0) * delta
		global_basis = (Basis(_tumble, spin) * global_basis).orthonormalized()
		if global_position.y <= floor:
			_landed = 0.0
			if under.depth > 0.002:
				flow.splash(global_position, 0.02, 0.0006)
		return
	_landed += delta
	# Down, it lies flat. On water it is wet in a moment and goes with the stream.
	var afloat: bool = under.depth > 0.002
	if afloat:
		velocity = velocity.lerp(under.velocity, 1.0 - exp(-delta * 5.0))
	else:
		velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-delta * 8.0))
	global_position += Vector3(velocity.x, 0.0, velocity.z) * delta
	global_position.y = floor
	var flat: Basis = Basis(Vector3.UP, global_basis.get_euler().y)
	global_basis = global_basis.orthonormalized().slerp(flat, 1.0 - exp(-delta * 6.0)).orthonormalized()
	_paper.set_shader_parameter(&"soak", clampf(_landed * (2.0 if afloat else 0.1), 0.0, 1.0))
	var left: float = tuning.scrap_life - _landed
	if left <= 0.0:
		queue_free()
	elif left < 1.0:
		_sheet.scale = Vector3.ONE * maxf(left, 0.01)
