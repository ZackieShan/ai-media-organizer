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

## Where the pointer is now, in screen pixels.
var screen_position: Vector2 = Vector2.ZERO
## True while the pointer is held down.
var is_down: bool = false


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
