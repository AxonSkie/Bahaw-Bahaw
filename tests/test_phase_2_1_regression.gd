extends "res://tests/test_case.gd"
## Phase 2.1 regression: the 52 first-person prototype checks, run against the
## real main scene with simulated key presses. Expected values are the Phase 2.1
## numbers, so any change to movement feel or controls fails here.
## Since Phase 2.4 the main scene is the game scene, and the player is the
## local player its spawner creates at the old start position.

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
const MOUSE_SENSITIVITY := 0.15  # degrees per pixel
const MAX_PITCH_DEGREES := 89.0

const BINDINGS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_backward": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"sprint": [KEY_SHIFT],
}

var _game: Game
var _player: PlayerController
var _head: Node3D


func run() -> void:
	_check_input_map()

	var main_path: String = ProjectSettings.get_setting("application/run/main_scene", "")
	check(main_path == "res://scenes/main/game.tscn", "main scene is game.tscn (got '%s')" % main_path)
	var packed := load(main_path) as PackedScene
	check(packed != null, "main scene loads as PackedScene")
	if packed == null:
		return
	_game = packed.instantiate() as Game
	get_tree().root.add_child(_game)
	await get_tree().process_frame

	_check_player_hierarchy()
	_check_hud()
	await _check_movement()
	await _check_jumping()
	await _check_collision()
	_check_mouse_look()
	await _check_turned_movement()

	release_player_actions()
	_game.queue_free()


func _check_input_map() -> void:
	for action: String in BINDINGS:
		check(InputMap.has_action(action), "input action exists: %s" % action)
		if not InputMap.has_action(action):
			continue
		var codes: Array = []
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				codes.append((event as InputEventKey).physical_keycode)
		for code: int in BINDINGS[action]:
			check(code in codes, "%s bound to %s" % [action, OS.get_keycode_string(code)])


func _check_player_hierarchy() -> void:
	_player = _game.get_local_player()
	check(_player is CharacterBody3D, "Player is a CharacterBody3D")
	check(_player.get_script() != null and _player.get_script().get_global_name() == &"PlayerController",
			"Player uses PlayerController script")
	check(_player.get_node_or_null("CollisionShape3D") is CollisionShape3D, "Player/CollisionShape3D exists")
	check(_player.get_node_or_null("Head") is Node3D, "Player/Head is Node3D")
	check(_player.get_node_or_null("Head/Camera3D") is Camera3D, "Player/Head/Camera3D exists")
	check((_player.get_node("Head/Camera3D") as Camera3D).is_current(), "player camera is the current camera")
	_head = _player.get_node("Head") as Node3D


func _check_hud() -> void:
	var hud := _game.get_node_or_null("HUD")
	check(hud is CanvasLayer, "HUD is a CanvasLayer")
	check(hud.get_node_or_null("Crosshair") is Control, "HUD/Crosshair exists")
	var crosshair := hud.get_node("Crosshair") as Control
	var centre := Vector2(_game.get_viewport().get_visible_rect().size) * 0.5
	check(crosshair.get_global_rect().position.is_equal_approx(centre),
			"crosshair origin is at screen centre %s (got %s)" % [centre, crosshair.get_global_rect().position])
	check(crosshair.mouse_filter == Control.MOUSE_FILTER_IGNORE, "crosshair ignores mouse input")


func _check_movement() -> void:
	await wait_physics_frames(60)
	check(_player.is_on_floor(), "player lands on the ground")
	check(absf(_player.global_position.y) < 0.05, "player rests at ground height (y=%.3f)" % _player.global_position.y)

	Input.action_press("move_forward")
	await wait_physics_frames(2)
	var early := _hspeed()
	check(early > 0.1 and early < WALK_SPEED - 0.5,
			"speed ramps up instead of jumping to max (%.2f m/s after 2 frames)" % early)
	await wait_physics_frames(40)
	check(absf(_hspeed() - WALK_SPEED) < 0.05, "reaches walk speed %.1f (got %.2f)" % [WALK_SPEED, _hspeed()])
	check(_player.velocity.z < -4.9 and absf(_player.velocity.x) < 0.05, "W moves toward -Z (forward)")

	Input.action_press("sprint")
	await wait_physics_frames(40)
	check(absf(_hspeed() - SPRINT_SPEED) < 0.05, "reaches sprint speed %.1f (got %.2f)" % [SPRINT_SPEED, _hspeed()])

	release_player_actions()
	await wait_physics_frames(2)
	var mid := _hspeed()
	check(mid > 0.5 and mid < SPRINT_SPEED, "speed eases down after release (%.2f m/s)" % mid)
	await wait_physics_frames(30)
	check(_hspeed() < 0.01, "comes to a stop (%.3f m/s)" % _hspeed())

	Input.action_press("move_right")
	Input.action_press("move_forward")
	await wait_physics_frames(40)
	check(absf(_hspeed() - WALK_SPEED) < 0.05, "diagonal speed is not faster than walk speed (%.2f)" % _hspeed())
	release_player_actions()


func _check_jumping() -> void:
	_teleport(Vector3(-20, 0, 20))
	await wait_physics_frames(30)
	var start_y := _player.global_position.y
	Input.action_press("jump")
	await wait_physics_frames(1)
	Input.action_release("jump")
	var apex := start_y
	var left_ground := false
	var relanded := false
	for i in 120:
		await get_tree().physics_frame
		apex = maxf(apex, _player.global_position.y)
		if not _player.is_on_floor():
			left_ground = true
		elif left_ground:
			relanded = true
			break
	check(left_ground, "Space makes the player leave the ground")
	check(apex - start_y > 1.1 and apex - start_y < 1.4, "jump height %.2f m clears a 1 m crate" % (apex - start_y))
	check(relanded, "player lands again after jumping")

	Input.action_press("jump")
	var takeoffs := 0
	var was_on_floor := true
	for i in 120:
		await get_tree().physics_frame
		if was_on_floor and not _player.is_on_floor():
			takeoffs += 1
		was_on_floor = _player.is_on_floor()
	Input.action_release("jump")
	check(takeoffs <= 1, "holding Space jumps once, not repeatedly (%d take-offs)" % takeoffs)


func _check_collision() -> void:
	_teleport(Vector3(0, 0, -27))
	await wait_physics_frames(30)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await wait_physics_frames(120)
	release_player_actions()
	var z := _player.global_position.z
	check(z > -30.7 and z < -30.4, "north wall stops the player (z=%.3f, wall face at -31)" % z)

	_teleport(Vector3(-3, 0, 13))
	await wait_physics_frames(30)
	Input.action_press("move_forward")
	await wait_physics_frames(90)
	release_player_actions()
	z = _player.global_position.z
	check(z > 10.8 and z < 11.0, "small crate blocks the player (z=%.3f, crate face at 10.5)" % z)

	_teleport(Vector3(-3, 2, 10))
	await wait_physics_frames(90)
	check(_player.is_on_floor() and absf(_player.global_position.y - 1.0) < 0.05,
			"player can stand on a 1 m crate (y=%.3f)" % _player.global_position.y)

	_teleport(Vector3(12, 0, -3))
	await wait_physics_frames(30)
	Input.action_press("move_forward")
	for i in 300:
		await get_tree().physics_frame
		if _player.global_position.z < -13.5:
			break
	release_player_actions()
	await wait_physics_frames(30)
	check(_player.is_on_floor() and absf(_player.global_position.y - 2.0) < 0.05,
			"walks up the 20° ramp onto the 2 m platform (y=%.3f z=%.2f)" % [_player.global_position.y, _player.global_position.z])


func _check_mouse_look() -> void:
	_teleport(_player.global_position, 0.0)
	_mouse_look(Vector2(100, 0))
	check(is_equal_approx(rad_to_deg(_player.rotation.y), -100 * MOUSE_SENSITIVITY),
			"mouse right turns body right (yaw %.2f°)" % rad_to_deg(_player.rotation.y))
	check(is_zero_approx(_head.rotation.y) and is_zero_approx(_player.rotation.x), "yaw only rotates the body")
	_mouse_look(Vector2(0, -50))
	check(rad_to_deg(_head.rotation.x) > 0.0, "mouse up looks up (pitch %.2f°)" % rad_to_deg(_head.rotation.x))
	check(is_zero_approx(_player.rotation.x), "pitch only rotates the head, body stays level")
	_mouse_look(Vector2(0, -100000))
	check(is_equal_approx(rad_to_deg(_head.rotation.x), MAX_PITCH_DEGREES), "pitch clamps at +%.0f°" % MAX_PITCH_DEGREES)
	_mouse_look(Vector2(0, 100000))
	check(is_equal_approx(rad_to_deg(_head.rotation.x), -MAX_PITCH_DEGREES), "pitch clamps at -%.0f°" % MAX_PITCH_DEGREES)


func _check_turned_movement() -> void:
	_teleport(Vector3(-20, 0, 20), -90.0)  # yaw -90° faces +X
	await wait_physics_frames(30)
	Input.action_press("move_forward")
	await wait_physics_frames(40)
	release_player_actions()
	check(_player.velocity.x > 4.9 and absf(_player.velocity.z) < 0.05,
			"after turning 90° right, W moves toward +X (v=%s)" % _player.velocity)


func _hspeed() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()


# Teleports the player, facing yaw_degrees, with the head level and no velocity.
func _teleport(pos: Vector3, yaw_degrees: float = 0.0) -> void:
	release_player_actions()
	_player.reset_to(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_degrees)), pos))


# Applies a mouse movement in pixels, exactly as the local mouse does.
func _mouse_look(mouse_delta: Vector2) -> void:
	(_player.get_node("PlayerInput") as PlayerInput).add_look_delta(mouse_delta)
