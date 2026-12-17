class_name PlayerInputState
extends RefCounted
## One physics step of player input. The movement simulation reads only this,
## never the keyboard, so the same simulation can later run from network input.
## Look angles are absolute, not mouse deltas, so a lost or repeated state
## still says exactly where the player is facing.

## Movement direction from the keys, length 0 to 1: x is right, y is backward.
var move: Vector2 = Vector2.ZERO
## Facing around the vertical axis, in radians.
var yaw: float = 0.0
## Head tilt in radians. Positive looks up.
var pitch: float = 0.0
## True only on the physics step the jump was pressed.
var jump: bool = false
## True while sprint is requested.
var sprint: bool = false


func copy() -> PlayerInputState:
	var result := PlayerInputState.new()
	result.move = move
	result.yaw = yaw
	result.pitch = pitch
	result.jump = jump
	result.sprint = sprint
	return result
