class_name DebugRespawn
extends Node
## DEVELOPMENT ONLY. Press F9 to respawn the local player, so respawning can
## be tried by hand in maps you cannot fall out of.
##
## Not a gameplay feature: the key is not in the input map, the HUD does not
## mention it, and in release exports (OS.is_debug_build() is false) this node
## removes itself. Temporary: remove it once maps or debug tools replace it.

## The respawn key was pressed. The game scene decides what happens.
signal respawn_requested

## Key that requests the respawn, by physical key position.
@export var respawn_key: Key = KEY_F9


func _ready() -> void:
	if not OS.is_debug_build():
		set_process_unhandled_input(false)
		queue_free()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == respawn_key:
		respawn_requested.emit()
		get_viewport().set_input_as_handled()
