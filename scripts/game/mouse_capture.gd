class_name MouseCapture
extends Node
## Decides when the game has the mouse. While captured, the pointer is hidden
## and its motion steers the local player's view (PlayerInput reads it).
## Esc releases the mouse; a left click in the window captures it again.
## This is the only code that changes Input.mouse_mode.

## The mouse was captured (true) or released (false).
signal capture_changed(captured: bool)

var _captured: bool = false


func capture() -> void:
	_set_captured(true)


func release() -> void:
	_set_captured(false)


## The state the game asked for. Godot cannot capture the mouse in headless
## runs, so tests check this rather than Input.mouse_mode.
func is_captured() -> bool:
	return _captured


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		release()
		get_viewport().set_input_as_handled()
		return

	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and not _captured:
		capture()
		# The click that returns to the game is not also a gameplay click.
		get_viewport().set_input_as_handled()


func _set_captured(captured: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
	if captured != _captured:
		_captured = captured
		capture_changed.emit(captured)
