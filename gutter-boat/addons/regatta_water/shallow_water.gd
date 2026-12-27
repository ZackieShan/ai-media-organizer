class_name ShallowWater
extends RefCounted
## Runs the shallow water equations for the gutter on the graphics card
## (shallow_water.glsl) and hands the result back every tick so the
## boats can float on it and the surface can be drawn from it.
##
## It needs a renderer built on RenderingDevice: Forward+ or Mobile. On the
## Compatibility renderer, or with no display at all, [method start] says no
## and the flow field falls back to still, steady water.

const BRUSHES: int = 12
## The most bits of hull that can hold the water back in one tick.
const PADDLES: int = 48
## Floats in the block of numbers handed to the shader each tick.
const PARAM_FLOATS: int = 552
const OPTIONS: int = 548
const BRUSH_PLACE: int = 12
const BRUSH_PUSH: int = 60
const WIND: int = 108
const PADDLE_BOX: int = 112
const PADDLE_PLACE: int = 116
const PADDLE_PUSH: int = 308
const BRUSH_MORE: int = 500

var columns: int = 0
var rows: int = 0

var _device: RenderingDevice = null
var _shader: RID
var _pipeline: RID
var _states: Array[RID] = []
var _bed: RID
var _aux: RID
var _params: RID
var _forcing: RID
var _air: RID
var _sampler: RID
var _air_size: Vector2i
## One set of bindings for stepping from each state texture into the other.
var _sets: Array[RID] = []
## Which state texture holds the latest water.
var _latest: int = 0
var _readback := PackedByteArray()


## Parameters for a sealed tank. Use a positive Manning coefficient in the
## bed map for friction. Set OPTIONS to zero for an inlet and open outlet.
static func parameters(cell: Vector2, seconds: float) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	values.resize(PARAM_FLOATS)
	values[0] = seconds
	values[1] = cell.x
	values[2] = cell.y
	values[7] = 9.81
	values[8] = 0.00002
	values[9] = 8.0
	values[WIND + 3] = 1.225 / 1000.0 * 0.0013
	values[OPTIONS] = 1.0
	values[OPTIONS + 2] = 0.82 # Fraction of limited wave correction.
	values[OPTIONS + 3] = 0.045 # Shear mixing coefficient.
	return values


## Estimate a conservative step count for a bound on current magnitude and
## water depth, including double wave speed at a moving wet/dry front.
static func substeps(cell: Vector2, delta: float, max_depth: float, speed: float, gravity: float = 9.81) -> int:
	var inv := Vector2.ONE / cell
	var rate := speed * inv.length() + 2.0 * sqrt(gravity * max_depth) * (inv.x + inv.y)
	return maxi(1, ceili(delta * rate / 0.8))


## Sets the simulation up for a grid this size. False if it cannot run here.
func start(grid_columns: int, grid_rows: int, shader_file: RDShaderFile,
		air_size: Vector2i = Vector2i.ONE) -> bool:
	stop()
	if grid_columns < 2 or grid_rows < 2 or air_size.x < 1 or air_size.y < 1:
		return false
	_air_size = air_size
	columns = grid_columns
	rows = grid_rows
	if shader_file == null:
		return false
	_device = RenderingServer.create_local_rendering_device()
	if _device == null:
		return false
	_shader = _device.shader_create_from_spirv(shader_file.get_spirv())
	if not _shader.is_valid():
		stop()
		return false
	_pipeline = _device.compute_pipeline_create(_shader)
	if not _pipeline.is_valid():
		stop()
		return false
	if not _device.sampler_is_format_supported_for_filter(RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT, RenderingDevice.SAMPLER_FILTER_LINEAR):
		stop()
		return false
	var blank: PackedByteArray = PackedByteArray()
	blank.resize(columns * rows * 16)
	for index: int in 2:
		_states.append(_texture(blank))
	_bed = _texture(blank)
	_aux = _texture(blank)
	_forcing = _texture(blank)
	blank.resize(_air_size.x * _air_size.y * 16)
	_air = _texture(blank, _air_size)
	var sampler := RDSamplerState.new()
	sampler.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = _device.sampler_create(sampler)
	var params: PackedByteArray = PackedByteArray()
	params.resize(PARAM_FLOATS * 4)
	_params = _device.uniform_buffer_create(params.size(), params)
	for handle: RID in _states + [_bed, _aux, _forcing, _air, _sampler, _params]:
		if not handle.is_valid():
			stop()
			return false
	for index: int in 2:
		var uniforms: Array[RDUniform] = [
			_image(0, _states[index]), _image(1, _states[1 - index]), _image(2, _bed), _image(3, _aux),
			_image(6, _forcing),
		]
		var block: RDUniform = RDUniform.new()
		block.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
		block.binding = 4
		block.add_id(_params)
		uniforms.append(block)
		var air := RDUniform.new()
		air.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		air.binding = 5
		air.add_id(_sampler)
		air.add_id(_air)
		uniforms.append(air)
		var bindings := _device.uniform_set_create(uniforms, _shader, 0)
		if not bindings.is_valid():
			stop()
			return false
		_sets.append(bindings)
	return true


func is_running() -> bool:
	return _device != null


## Replaces the bed and everything fixed to it. Four floats a cell each.
func set_maps(bed: PackedFloat32Array, aux: PackedFloat32Array) -> void:
	if _device == null:
		return
	if bed.size() != columns * rows * 4 or aux.size() != bed.size():
		push_error("Expected four floats per bed and auxiliary cell")
		return
	_device.texture_update(_bed, 0, bed.to_byte_array())
	_device.texture_update(_aux, 0, aux.to_byte_array())


## Replaces the water itself. Four floats a cell.
func set_water(state: PackedFloat32Array) -> void:
	if _device == null:
		return
	if state.size() != columns * rows * 4:
		push_error("Expected four floats per water cell")
		return
	_device.texture_update(_states[_latest], 0, state.to_byte_array())


## RG is wind velocity at 10 m, in grid axes. Covers the same rectangle
## as the bed, sampled at texel centres. Enable with params[OPTIONS + 1].
func set_air(air: PackedFloat32Array) -> void:
	if _device == null:
		return
	if air.size() != _air_size.x * _air_size.y * 4:
		push_error("Expected four floats per wind sample")
		return
	_device.texture_update(_air, 0, air.to_byte_array())


## Moves the water on by [param steps] time steps and returns it: four
## floats a cell, as bytes.
func step(params: PackedFloat32Array, steps: int) -> PackedByteArray:
	if _device == null or steps < 1 or params.size() != PARAM_FLOATS:
		return PackedByteArray()
	if params[0] <= 0.0 or params[1] <= 0.0 or params[2] <= 0.0 or params[7] <= 0.0:
		push_error("Time step, cell spacing and gravity must be positive")
		return PackedByteArray()
	_device.buffer_update(_params, 0, PARAM_FLOATS * 4, params.to_byte_array())
	@warning_ignore("integer_division")
	var groups_x: int = (columns + 7) / 8
	@warning_ignore("integer_division")
	var groups_y: int = (rows + 7) / 8
	var list: int = _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _pipeline)
	# Bed potential, hull pressure and drag footprints stay fixed for
	# the whole batch. Rasterize once, even when the boat is stationary.
	_device.compute_list_bind_uniform_set(list, _sets[_latest], 0)
	_device.compute_list_set_push_constant(list, PackedInt32Array([1]).to_byte_array(), 4)
	_device.compute_list_dispatch(list, groups_x, groups_y, 1)
	_device.compute_list_add_barrier(list)
	_device.compute_list_set_push_constant(list, PackedInt32Array([0]).to_byte_array(), 4)
	for index: int in steps:
		_device.compute_list_bind_uniform_set(list, _sets[_latest], 0)
		_device.compute_list_dispatch(list, groups_x, groups_y, 1)
		_device.compute_list_add_barrier(list)
		_latest = 1 - _latest
	_device.compute_list_end()
	_readback = PackedByteArray()
	# Stage the transfer in the same submission. Callers still get the
	# current tick after sync, including on devices needing a blocking copy.
	var request := _device.texture_get_data_async(_states[_latest], 0, _accept_readback)
	_device.submit()
	_device.sync()
	if request != OK or _readback.size() != columns * rows * 16:
		return _device.texture_get_data(_states[_latest], 0)
	return _readback


func _accept_readback(data: PackedByteArray) -> void:
	_readback = data


## Lets go of everything on the graphics card.
func stop() -> void:
	if _device == null:
		return
	for resource: RID in _sets + _states + [_bed, _aux, _forcing, _air, _sampler, _params, _pipeline, _shader]:
		if resource.is_valid():
			_device.free_rid(resource)
	_device.free()
	_device = null
	_sets.clear()
	_states.clear()
	_latest = 0
	_readback = PackedByteArray()
	_shader = RID()
	_pipeline = RID()
	_bed = RID()
	_aux = RID()
	_forcing = RID()
	_params = RID()
	_air = RID()
	_sampler = RID()


func _texture(data: PackedByteArray, size: Vector2i = Vector2i.ZERO) -> RID:
	var format: RDTextureFormat = RDTextureFormat.new()
	format.width = columns if size == Vector2i.ZERO else size.x
	format.height = rows if size == Vector2i.ZERO else size.y
	format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	format.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		| RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	)
	return _device.texture_create(format, RDTextureView.new(), [data])


func _image(binding: int, texture: RID) -> RDUniform:
	var uniform: RDUniform = RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding
	uniform.add_id(texture)
	return uniform
