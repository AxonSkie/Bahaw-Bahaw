extends Node
## Base for headless test files run by res://tests/run_tests.gd.
## A test file extends this script, overrides run() and may await frames.

const PLAYER_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_backward", &"move_left", &"move_right", &"jump", &"sprint",
]

var passed: int = 0
var failed: int = 0


## Runs every check in the file. Override in each test file.
func run() -> void:
	pass


func check(condition: bool, description: String) -> void:
	if condition:
		passed += 1
		print("  PASS  ", description)
	else:
		failed += 1
		print("  FAIL  ", description)


func wait_physics_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func release_player_actions() -> void:
	for action in PLAYER_ACTIONS:
		Input.action_release(action)
