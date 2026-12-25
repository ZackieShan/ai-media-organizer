class_name PointerInput
extends Node
## The one place raw input becomes pointer events. Game code only ever hears
## "the pointer is here", "it pressed", "it dragged" and "it let go", in
## screen pixels. The mouse feeds it for now. Touch or a controller cursor
## can feed it later by calling the same four feed methods.

## The pointer went down at [param screen_position].
signal pressed(screen_position: Vector2)
## The pointer moved to [param screen_position] while held down.
signal dragged(screen_position: Vector2, movement: Vector2)
## The pointer was let go at [param screen_position].
signal released(screen_position: Vector2)

## The pointer everyone sees: big and bright, so a small child does not lose it.
const CURSOR: Texture2D = preload("res://art/ui/cursor.png")
## Where its tip is in the picture, as a share of its size.
const CURSOR_TIP: Vector2 = Vector2(0.07, 0.05)

@export var tuning: Tuning

## Where the pointer is now, in screen pixels.
var screen_position: Vector2 = Vector2.ZERO
## True while the pointer is held down.
var is_down: bool = false


func _ready() -> void:
	# The pointer stays inside the game, so a click near the edge cannot
	# land on the window's frame and drag or shrink it.
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED
	var tall: int = clampi(int(float(DisplayServer.screen_get_size().y) * tuning.cursor_size), 24, 256)
	var picture: Image = CURSOR.get_image()
	picture.resize(tall, tall, Image.INTERPOLATE_LANCZOS)
	var shown: ImageTexture = ImageTexture.create_from_image(picture)
	for shape: Input.CursorShape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND, Input.CURSOR_DRAG, Input.CURSOR_CAN_DROP]:
		Input.set_custom_mouse_cursor(shown, shape, CURSOR_TIP * float(tall))


func _unhandled_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			feed_press(button.position)
		else:
			feed_release(button.position)
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		feed_move(motion.position)


## The pointer moved. Call this for hovering as well as dragging.
func feed_move(to: Vector2) -> void:
	var movement: Vector2 = to - screen_position
	screen_position = to
	if is_down:
		dragged.emit(to, movement)


## The pointer went down.
func feed_press(at: Vector2) -> void:
	screen_position = at
	is_down = true
	pressed.emit(at)


## The pointer was let go.
func feed_release(at: Vector2) -> void:
	screen_position = at
	if is_down:
		is_down = false
		released.emit(at)
