class_name PlayerInput
extends Node
## Reads this computer's keyboard and mouse into a PlayerInputState.
## Only the locally controlled player activates it; remote players are driven
## through PlayerController.set_input_state() instead.
##
## Mouse look updates the view on every mouse event, at full frame rate, and
## keeps the absolute angles that the next sample() hands to the simulation.
## Mouse motion is read only while the mouse is captured. This node never
## captures or releases the mouse: the game scene's MouseCapture decides that.

## Emitted on every mouse-look change, so the view turns without waiting
## for the next physics step.
signal look_changed(yaw: float, pitch: float)

## Degrees of rotation per pixel of mouse movement. Player preference.
@export_range(0.01, 1.0, 0.01) var mouse_sensitivity: float = 0.15
## Flips vertical mouse look. Player preference.
@export var invert_y: bool = false

## Pitch limit in degrees. Set by PlayerController from its MovementConfig.
var max_pitch_degrees: float = 89.0

var _active: bool = false
var _yaw: float = 0.0
var _pitch: float = 0.0


func _ready() -> void:
	# Inactive until the owning player is set up as the local player.
	set_process_unhandled_input(false)


## Turns local input on or off. It does not capture or release the mouse.
func set_active(active: bool) -> void:
	_active = active
	set_process_unhandled_input(active)


func is_active() -> bool:
	return _active


## Returns this physics step's input. Call it from _physics_process so that
## "jump pressed this step" lines up with the physics step.
func sample() -> PlayerInputState:
	var state := PlayerInputState.new()
	state.yaw = _yaw
	state.pitch = _pitch
	if not _active:
		return state
	state.move = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	state.jump = Input.is_action_just_pressed("jump")
	state.sprint = Input.is_action_pressed("sprint")
	return state


## Applies a mouse movement in pixels: sensitivity, invert Y and pitch limit.
## Ignored while inactive, so a remote player never turns from local input.
func add_look_delta(mouse_delta: Vector2) -> void:
	if not _active:
		return
	var radians_per_pixel := deg_to_rad(mouse_sensitivity)
	var pitch_sign := 1.0 if invert_y else -1.0
	var max_pitch := deg_to_rad(max_pitch_degrees)
	_yaw -= mouse_delta.x * radians_per_pixel
	_pitch = clampf(_pitch + mouse_delta.y * radians_per_pixel * pitch_sign, -max_pitch, max_pitch)
	look_changed.emit(_yaw, _pitch)


## Overwrites the stored look angles, for example after a teleport, so the
## next sample() does not turn the player back.
func sync_look(yaw: float, pitch: float) -> void:
	_yaw = yaw
	_pitch = pitch


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# screen_relative ignores the window stretch scale, so sensitivity
		# feels the same at every window size and resolution.
		add_look_delta(motion.screen_relative)
