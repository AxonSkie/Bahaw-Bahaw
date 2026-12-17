class_name HUD
extends CanvasLayer
## Heads-up display root. Owns the HUD widgets and shows the ones that fit
## the current state. Future widgets (team status, prisoner count, timers)
## go here as children.

@onready var _crosshair: Control = $Crosshair
@onready var _resume_hint: Label = $ResumeHint


func _process(_delta: float) -> void:
	# The crosshair only makes sense while the mouse is steering the camera.
	# When the mouse is released (Esc), show how to get back into the game.
	var playing := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_crosshair.visible = playing
	_resume_hint.visible = not playing
