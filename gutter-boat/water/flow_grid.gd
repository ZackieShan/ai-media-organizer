class_name FlowGrid
extends RefCounted
## A grid of FlowCells laid over the gutter, by distance along it and offset
## from the curb. Obstacles are baked into it once, and again whenever one of
## them changes. The flow field reads it with [method sample] and the water
## shader reads the very same numbers from [member texture], so the physics
## and the picture cannot drift apart.

const CHANNELS: int = 4

## Size of one grid square in metres.
var cell_size: float = 0.1
## Number of grid points along the gutter.
var columns: int = 0
## Number of grid points across the gutter.
var rows: int = 0
## The grid as a texture: red depth scale, green speed scale, blue roughness, alpha side push.
var texture: ImageTexture = null

var _values: PackedFloat32Array = PackedFloat32Array()
var _image: Image = null
var _image_stale: bool = false


func _init(length: float, reach: float, grid_cell_size: float) -> void:
	cell_size = grid_cell_size
	columns = int(ceilf(length / cell_size)) + 2
	rows = int(ceilf(reach / cell_size)) + 2
	_values.resize(columns * rows * CHANNELS)
	_image = Image.create_empty(columns, rows, false, Image.FORMAT_RGBAH)
	var neutral: FlowCell = FlowCell.new()
	for column: int in columns:
		for row: int in rows:
			write(column, row, neutral)
	texture = ImageTexture.create_from_image(_image)
	_image_stale = false


## Stores one grid point.
func write(column: int, row: int, cell: FlowCell) -> void:
	var index: int = (row * columns + column) * CHANNELS
	_values[index] = cell.depth_scale
	_values[index + 1] = cell.speed_scale
	_values[index + 2] = cell.roughness
	_values[index + 3] = cell.side_push
	_image.set_pixel(
		column, row, Color(cell.depth_scale, cell.speed_scale, cell.roughness, cell.side_push)
	)
	_image_stale = true


## Sends any changes to the texture the shader reads.
func refresh_texture() -> void:
	if _image_stale and texture != null:
		texture.update(_image)
		_image_stale = false


## Reads the grid at a spot, blending the four nearest points, into [param cell].
func sample(distance: float, offset: float, cell: FlowCell) -> void:
	var x: float = clampf(distance / cell_size, 0.0, float(columns - 1) - 0.001)
	var y: float = clampf(offset / cell_size, 0.0, float(rows - 1) - 0.001)
	var column: int = int(x)
	var row: int = int(y)
	var along: float = x - float(column)
	var across: float = y - float(row)
	var near: int = (row * columns + column) * CHANNELS
	var far: int = near + columns * CHANNELS
	var w00: float = (1.0 - along) * (1.0 - across)
	var w10: float = along * (1.0 - across)
	var w01: float = (1.0 - along) * across
	var w11: float = along * across
	cell.depth_scale = (
		_values[near] * w00 + _values[near + 4] * w10 + _values[far] * w01 + _values[far + 4] * w11
	)
	cell.speed_scale = (
		_values[near + 1] * w00 + _values[near + 5] * w10
		+ _values[far + 1] * w01 + _values[far + 5] * w11
	)
	cell.roughness = (
		_values[near + 2] * w00 + _values[near + 6] * w10
		+ _values[far + 2] * w01 + _values[far + 6] * w11
	)
	cell.side_push = (
		_values[near + 3] * w00 + _values[near + 7] * w10
		+ _values[far + 3] * w01 + _values[far + 7] * w11
	)
