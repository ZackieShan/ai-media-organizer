class_name ShallowWater
extends RefCounted
## Runs the shallow water equations for the gutter on the graphics card
## (water/shallow_water.glsl) and hands the result back every tick so the
## boats can float on it and the surface can be drawn from it.
##
## It needs a renderer built on RenderingDevice: Forward+ or Mobile. On the
## Compatibility renderer, or with no display at all, [method start] says no
## and the flow field falls back to still, steady water.

const BRUSHES: int = 12
## The most bits of hull that can hold the water back in one tick.
const PADDLES: int = 48
## Floats in the block of numbers handed to the shader each tick.
const PARAM_FLOATS: int = 548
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
## One set of bindings for stepping from each state texture into the other.
var _sets: Array[RID] = []
## Which state texture holds the latest water.
var _latest: int = 0


## Sets the simulation up for a grid this size. False if it cannot run here.
func start(grid_columns: int, grid_rows: int, shader_file: RDShaderFile) -> bool:
	columns = grid_columns
	rows = grid_rows
	if shader_file == null:
		return false
	_device = RenderingServer.create_local_rendering_device()
	if _device == null:
		return false
	_shader = _device.shader_create_from_spirv(shader_file.get_spirv())
	if not _shader.is_valid():
		_device = null
		return false
	_pipeline = _device.compute_pipeline_create(_shader)
	var blank: PackedByteArray = PackedByteArray()
	blank.resize(columns * rows * 16)
	for index: int in 2:
		_states.append(_texture(blank))
	_bed = _texture(blank)
	_aux = _texture(blank)
	var params: PackedByteArray = PackedByteArray()
	params.resize(PARAM_FLOATS * 4)
	_params = _device.uniform_buffer_create(params.size(), params)
	for index: int in 2:
		var uniforms: Array[RDUniform] = [
			_image(0, _states[index]), _image(1, _states[1 - index]), _image(2, _bed), _image(3, _aux),
		]
		var block: RDUniform = RDUniform.new()
		block.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
		block.binding = 4
		block.add_id(_params)
		uniforms.append(block)
		_sets.append(_device.uniform_set_create(uniforms, _shader, 0))
	return true


func is_running() -> bool:
	return _device != null


## Replaces the bed and everything fixed to it. Four floats a cell each.
func set_maps(bed: PackedFloat32Array, aux: PackedFloat32Array) -> void:
	if _device == null:
		return
	_device.texture_update(_bed, 0, bed.to_byte_array())
	_device.texture_update(_aux, 0, aux.to_byte_array())


## Replaces the water itself. Four floats a cell.
func set_water(state: PackedFloat32Array) -> void:
	if _device == null:
		return
	_device.texture_update(_states[_latest], 0, state.to_byte_array())


## Moves the water on by [param steps] time steps and returns it: four
## floats a cell, as bytes.
func step(params: PackedFloat32Array, steps: int) -> PackedByteArray:
	_device.buffer_update(_params, 0, PARAM_FLOATS * 4, params.to_byte_array())
	@warning_ignore("integer_division")
	var groups_x: int = (columns + 7) / 8
	@warning_ignore("integer_division")
	var groups_y: int = (rows + 7) / 8
	var list: int = _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _pipeline)
	for index: int in steps:
		_device.compute_list_bind_uniform_set(list, _sets[_latest], 0)
		_device.compute_list_dispatch(list, groups_x, groups_y, 1)
		_device.compute_list_add_barrier(list)
		_latest = 1 - _latest
	_device.compute_list_end()
	_device.submit()
	_device.sync()
	return _device.texture_get_data(_states[_latest], 0)


## Lets go of everything on the graphics card.
func stop() -> void:
	if _device == null:
		return
	for resource: RID in _sets + _states + [_bed, _aux, _params, _pipeline, _shader]:
		if resource.is_valid():
			_device.free_rid(resource)
	_device.free()
	_device = null


func _texture(data: PackedByteArray) -> RID:
	var format: RDTextureFormat = RDTextureFormat.new()
	format.width = columns
	format.height = rows
	format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	format.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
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
