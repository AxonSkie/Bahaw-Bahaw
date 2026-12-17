extends "res://tests/test_case.gd"
## Phase 2.3 player foundation: movement config, input separated from the
## simulation, local and remote modes, movement-state signals, reset_to()
## and physics layers. Players run on a flat arena built in code, so results
## do not depend on the test map's layout.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const DEFAULT_MOVEMENT_PATH := "res://resources/player/default_movement.tres"
const LOCAL := PlayerController.ControlMode.LOCAL
const REMOTE := PlayerController.ControlMode.REMOTE
const PHASE_2_1_MOVEMENT := {
	"walk_speed": 5.0, "sprint_speed": 8.0, "acceleration": 35.0, "deceleration": 45.0,
	"air_control": 0.3, "jump_velocity": 5.0, "max_pitch_degrees": 89.0,
}

var _arena: Node3D


func run() -> void:
	_check_movement_config()
	_check_input_state()
	_check_physics_layers()
	await _check_local_mode()
	await _check_remote_mode()
	await _check_local_and_remote_together()
	await _check_repeatable_simulation()
	await _check_signals()
	await _check_reset_local()
	await _check_reset_remote()
	await _check_mode_switching()


# --- Configuration and data ---------------------------------------------------

func _check_movement_config() -> void:
	var config := load(DEFAULT_MOVEMENT_PATH) as MovementConfig
	check(config != null, "default_movement.tres loads as a MovementConfig")
	for key: String in PHASE_2_1_MOVEMENT:
		check(is_equal_approx(config.get(key), PHASE_2_1_MOVEMENT[key]),
				"default %s is the Phase 2.1 value %s (got %s)" % [key, PHASE_2_1_MOVEMENT[key], config.get(key)])
	var player := PLAYER_SCENE.instantiate() as PlayerController
	check(player.movement != null and player.movement.resource_path == DEFAULT_MOVEMENT_PATH,
			"player.tscn uses default_movement.tres")
	var input := player.get_node_or_null("PlayerInput") as PlayerInput
	check(input != null, "player.tscn has a PlayerInput node")
	check(is_equal_approx(input.mouse_sensitivity, 0.15) and not input.invert_y,
			"PlayerInput preference defaults: sensitivity 0.15, invert Y off")
	player.free()


func _check_input_state() -> void:
	var state := PlayerInputState.new()
	check(state.move == Vector2.ZERO and state.yaw == 0.0 and state.pitch == 0.0 and not state.jump and not state.sprint,
			"a new PlayerInputState is neutral")
	state.move = Vector2(0, -1)
	state.jump = true
	var duplicate := state.copy()
	duplicate.move = Vector2.ZERO
	duplicate.jump = false
	check(state.move == Vector2(0, -1) and state.jump, "PlayerInputState.copy() is independent of the original")


func _check_physics_layers() -> void:
	var names := {1: "world", 2: "players", 3: "interactables", 4: "triggers"}
	for layer: int in names:
		var actual: String = ProjectSettings.get_setting("layer_names/3d_physics/layer_%d" % layer, "")
		check(actual == names[layer], "physics layer %d is named '%s' (got '%s')" % [layer, names[layer], actual])
	var player := PLAYER_SCENE.instantiate() as PlayerController
	check(player.collision_layer == 2, "player is on layer 2 (players) only (got %d)" % player.collision_layer)
	check(player.collision_mask == 3, "player collides with layers 1 and 2: world and players (got %d)" % player.collision_mask)
	player.free()
	var map := (load("res://scenes/maps/test_map.tscn") as PackedScene).instantiate()
	var bodies := map.find_children("*", "StaticBody3D", true, false)
	var all_world := not bodies.is_empty()
	for node in bodies:
		all_world = all_world and (node as CollisionObject3D).collision_layer == 1
	check(all_world, "all %d test-map bodies are on layer 1 (world)" % bodies.size())
	map.free()


# --- Local and remote modes -----------------------------------------------------

func _check_local_mode() -> void:
	_new_arena()
	var player := _spawn(LOCAL, Vector3.ZERO)
	var input := _input_of(player)
	await wait_physics_frames(30)
	check(player.is_local(), "LOCAL player reports is_local()")
	check(input.is_active() and input.is_processing_unhandled_input(),
			"LOCAL player's PlayerInput is active and receives input events")
	check(_camera_of(player).is_current(), "LOCAL player's camera is the current camera")

	Input.action_press("move_forward")
	await wait_physics_frames(40)
	check(absf(player.get_horizontal_speed() - 5.0) < 0.05,
			"LOCAL player walks at 5.0 m/s from the keyboard (got %.2f)" % player.get_horizontal_speed())
	release_player_actions()

	input.add_look_delta(Vector2(100, 0))
	check(is_equal_approx(rad_to_deg(player.rotation.y), -15.0),
			"LOCAL mouse look turns the view at once, before the next physics step (yaw %.2f°)" % rad_to_deg(player.rotation.y))
	await _free_arena()


func _check_remote_mode() -> void:
	_new_arena()
	var player := _spawn(REMOTE, Vector3.ZERO)
	var input := _input_of(player)
	var head := player.get_node("Head") as Node3D
	await wait_physics_frames(30)
	check(not player.is_local(), "REMOTE player reports not local")
	check(not input.is_active() and not input.is_processing_unhandled_input(),
			"REMOTE player's PlayerInput is inactive and receives no input events")
	check(not _camera_of(player).is_current(), "REMOTE player's camera is not used")

	var start := player.global_position
	Input.action_press("move_forward")
	Input.action_press("sprint")
	Input.action_press("jump")
	await wait_physics_frames(30)
	release_player_actions()
	check(player.global_position.distance_to(start) < 0.001 and player.is_on_floor(),
			"REMOTE player ignores the keyboard (moved %.4f m)" % player.global_position.distance_to(start))
	input.add_look_delta(Vector2(300, 300))
	check(is_zero_approx(player.rotation.y) and is_zero_approx(head.rotation.x), "REMOTE player ignores mouse look")

	player.set_input_state(_state(Vector2(0, -1)))
	await wait_physics_frames(40)
	check(absf(player.get_horizontal_speed() - 5.0) < 0.05,
			"REMOTE player walks at 5.0 m/s from set_input_state() (got %.2f)" % player.get_horizontal_speed())
	player.set_input_state(_state(Vector2(0, -1), true))
	await wait_physics_frames(40)
	check(absf(player.get_horizontal_speed() - 8.0) < 0.05,
			"REMOTE player sprints at 8.0 m/s from set_input_state() (got %.2f)" % player.get_horizontal_speed())

	player.set_input_state(_state(Vector2.ZERO, false, false, 90.0))
	await wait_physics_frames(40)
	check(is_equal_approx(rad_to_deg(player.rotation.y), 90.0), "REMOTE player faces the yaw it is given (90°)")
	player.set_input_state(_state(Vector2(0, -1), false, false, 90.0))
	await wait_physics_frames(40)
	check(player.velocity.x < -4.9 and absf(player.velocity.z) < 0.05,
			"REMOTE player moves along its given facing (yaw 90° moves toward -X, v=%s)" % player.velocity)

	player.set_input_state(_state(Vector2.ZERO, false, false, 0.0, 120.0))
	await wait_physics_frames(1)
	check(is_equal_approx(rad_to_deg(head.rotation.x), 89.0),
			"pitch beyond the limit is clamped to 89° (asked for 120°, got %.2f°)" % rad_to_deg(head.rotation.x))

	player.set_input_state(_state())
	await wait_physics_frames(30)
	player.set_input_state(_state(Vector2.ZERO, false, true))
	var takeoffs := await _count_takeoffs(player, 150)
	check(takeoffs == 1, "a REMOTE jump request is used once, not repeated (%d take-offs)" % takeoffs)
	await _free_arena()


func _check_local_and_remote_together() -> void:
	_new_arena()
	var remote := _spawn(REMOTE, Vector3(20, 0, 0))  # added first on purpose
	var local := _spawn(LOCAL, Vector3(-20, 0, 0))
	await wait_physics_frames(30)
	check(_camera_of(local).is_current() and not _camera_of(remote).is_current(),
			"with both present, only the LOCAL camera is current (REMOTE was added first)")

	var remote_start := remote.global_position
	Input.action_press("move_forward")
	await wait_physics_frames(40)
	release_player_actions()
	check(absf(local.get_horizontal_speed() - 5.0) < 0.05 and remote.global_position.distance_to(remote_start) < 0.001,
			"the keyboard moves only the LOCAL player")
	await wait_physics_frames(30)

	var local_start := local.global_position
	remote.set_input_state(_state(Vector2(0, -1)))
	await wait_physics_frames(40)
	check(absf(remote.get_horizontal_speed() - 5.0) < 0.05 and local.global_position.distance_to(local_start) < 0.001,
			"set_input_state() moves only the REMOTE player")
	remote.set_input_state(_state())

	_input_of(local).add_look_delta(Vector2(200, 0))
	check(is_equal_approx(rad_to_deg(local.rotation.y), -30.0) and is_zero_approx(remote.rotation.y),
			"LOCAL mouse look turns only the LOCAL player")

	# Keyboard input and the equivalent PlayerInputState must feel identical.
	local.reset_to(Transform3D(Basis(), Vector3(-20, 0, 10)))
	remote.reset_to(Transform3D(Basis(), Vector3(20, 0, 10)))
	await wait_physics_frames(30)
	var local_speeds: Array[float] = []
	var remote_speeds: Array[float] = []
	Input.action_press("move_forward")
	Input.action_press("sprint")
	remote.set_input_state(_state(Vector2(0, -1), true))
	for i in 20:
		await get_tree().physics_frame
		local_speeds.append(local.get_horizontal_speed())
		remote_speeds.append(remote.get_horizontal_speed())
	release_player_actions()
	var identical := true
	for i in local_speeds.size():
		identical = identical and absf(local_speeds[i] - remote_speeds[i]) < 0.0001
	check(identical and local_speeds[-1] > 7.9,
			"keyboard and the same PlayerInputState give identical speed at every step (end %.2f vs %.2f m/s)" % [local_speeds[-1], remote_speeds[-1]])
	await _free_arena()


# --- Simulation, signals, reset -------------------------------------------------

func _check_repeatable_simulation() -> void:
	_new_arena()
	var player := _spawn(REMOTE, Vector3.ZERO)
	await wait_physics_frames(30)
	var start := Transform3D(Basis(Vector3.UP, deg_to_rad(20)), Vector3.ZERO)
	var first := await _run_input_script(player, start)
	var second := await _run_input_script(player, start)
	check(first.distance_to(start.origin) > 5.0, "the scripted input moves the player (%.2f m)" % first.distance_to(start.origin))
	check(first.distance_to(second) < 0.001,
			"the same input sequence from the same reset ends at the same place (difference %.6f m)" % first.distance_to(second))
	await _free_arena()


func _check_signals() -> void:
	_new_arena()
	var player := _spawn(REMOTE, Vector3.ZERO)
	await wait_physics_frames(30)
	var counts := {"jumped": 0, "landed": 0, "sprint_on": 0, "sprint_off": 0}
	player.jumped.connect(func() -> void: counts["jumped"] += 1)
	player.landed.connect(func() -> void: counts["landed"] += 1)
	player.sprint_changed.connect(func(on: bool) -> void: counts["sprint_on" if on else "sprint_off"] += 1)

	player.set_input_state(_state(Vector2.ZERO, false, true))
	for i in 150:
		await get_tree().physics_frame
		if counts["landed"] > 0:
			break
	check(counts["jumped"] == 1, "jumped is emitted once per jump (%d)" % counts["jumped"])
	check(counts["landed"] == 1, "landed is emitted once when the jump lands (%d)" % counts["landed"])
	await wait_physics_frames(30)
	check(counts["landed"] == 1, "landed is not emitted while standing still (%d)" % counts["landed"])

	player.set_input_state(_state(Vector2(0, -1), true))
	await wait_physics_frames(5)
	check(counts["sprint_on"] == 1 and player.is_sprinting(), "sprint_changed(true) is emitted once when sprinting starts")
	player.set_input_state(_state(Vector2(0, -1), false))
	await wait_physics_frames(5)
	check(counts["sprint_off"] == 1 and not player.is_sprinting(), "sprint_changed(false) is emitted once when sprint is released")
	player.set_input_state(_state(Vector2.ZERO, true))
	await wait_physics_frames(5)
	check(counts["sprint_on"] == 1 and not player.is_sprinting(), "holding sprint without moving is not sprinting")

	var local := _spawn(LOCAL, Vector3(10, 0, 0))
	await wait_physics_frames(30)
	var local_jumps := [0]
	local.jumped.connect(func() -> void: local_jumps[0] += 1)
	Input.action_press("jump")
	await wait_physics_frames(1)
	Input.action_release("jump")
	await wait_physics_frames(5)
	check(local_jumps[0] == 1 and counts["jumped"] == 1,
			"a keyboard jump emits jumped on the LOCAL player only")
	await _free_arena()


func _check_reset_local() -> void:
	_new_arena()
	var player := _spawn(LOCAL, Vector3.ZERO)
	var input := _input_of(player)
	var head := player.get_node("Head") as Node3D
	var camera := _camera_of(player)
	await wait_physics_frames(30)

	input.add_look_delta(Vector2(266.6667, -200))  # yaw -40°, pitch +30°
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await wait_physics_frames(20)
	release_player_actions()
	var was_moving := player.get_horizontal_speed() > 4.0 and player.is_sprinting()
	var sprint_offs := [0]
	player.sprint_changed.connect(func(on: bool) -> void: sprint_offs[0] += 0 if on else 1)

	var target := Transform3D(Basis(Vector3.UP, deg_to_rad(135)), Vector3(5, 0, -7))
	player.reset_to(target)
	var forward := Vector3(-sin(deg_to_rad(135)), 0, -cos(deg_to_rad(135)))
	check(was_moving, "before the reset the player was sprinting with the view turned and tilted")
	check(player.global_position.is_equal_approx(target.origin), "reset_to moves the player to the target position")
	check(is_equal_approx(rad_to_deg(player.rotation.y), 135.0), "reset_to faces the target's yaw (135°)")
	check(is_zero_approx(head.rotation.x), "reset_to levels the head (pitch 0)")
	check(player.velocity == Vector3.ZERO, "reset_to clears velocity")
	check(not player.is_sprinting() and sprint_offs[0] == 1, "reset_to ends sprinting and reports it once")
	var sampled := input.sample()
	check(is_equal_approx(rad_to_deg(sampled.yaw), 135.0) and is_zero_approx(sampled.pitch),
			"reset_to updates PlayerInput's stored look (yaw 135°, pitch 0)")
	check((-camera.global_transform.basis.z).distance_to(forward) < 0.001,
			"the camera looks level along the new facing")

	await wait_physics_frames(10)
	check(is_equal_approx(rad_to_deg(player.rotation.y), 135.0) and is_zero_approx(head.rotation.x),
			"after physics steps the view stays at the reset angles (no snap back)")
	Input.action_press("move_forward")
	await wait_physics_frames(40)
	release_player_actions()
	var direction := Vector3(player.velocity.x, 0, player.velocity.z).normalized()
	check(direction.distance_to(forward) < 0.01, "W after the reset moves along the new facing")
	input.add_look_delta(Vector2(100, 0))
	check(is_equal_approx(rad_to_deg(player.rotation.y), 120.0),
			"mouse look continues from the reset facing (135° - 15° = 120°, got %.2f°)" % rad_to_deg(player.rotation.y))

	var tilted := Basis.from_euler(Vector3(deg_to_rad(20), deg_to_rad(30), deg_to_rad(10)))
	player.reset_to(Transform3D(tilted, Vector3(0, 0, 5)))
	check(is_equal_approx(rad_to_deg(player.rotation.y), 30.0) and is_zero_approx(player.rotation.x) and is_zero_approx(player.rotation.z),
			"a tilted target only sets yaw (30°); the body stays level")
	await _free_arena()


func _check_reset_remote() -> void:
	_new_arena()
	var player := _spawn(REMOTE, Vector3.ZERO)
	var head := player.get_node("Head") as Node3D
	await wait_physics_frames(30)
	player.set_input_state(_state(Vector2(0, -1), true, false, 45.0, 20.0))
	await wait_physics_frames(30)
	var target := Transform3D(Basis(Vector3.UP, deg_to_rad(-60)), Vector3(-6, 0, 3))
	player.reset_to(target)
	await wait_physics_frames(20)
	check(player.global_position.distance_to(target.origin) < 0.01,
			"REMOTE reset_to clears pending input, so the player stays put (moved %.4f m)" % player.global_position.distance_to(target.origin))
	check(is_equal_approx(rad_to_deg(player.rotation.y), -60.0) and is_zero_approx(head.rotation.x),
			"REMOTE reset_to keeps the new facing; the old input does not turn it back")
	await _free_arena()


func _check_mode_switching() -> void:
	_new_arena()
	var player := _spawn(LOCAL, Vector3.ZERO)
	var input := _input_of(player)
	var camera := _camera_of(player)
	await wait_physics_frames(30)
	input.add_look_delta(Vector2(-200, 0))  # yaw +30°

	player.setup_remote()
	check(not player.is_local() and not input.is_active() and not camera.is_current(),
			"setup_remote() turns off local input and the camera")
	Input.action_press("move_forward")
	await wait_physics_frames(20)
	release_player_actions()
	check(player.get_horizontal_speed() < 0.001, "after setup_remote() the keyboard no longer moves the player")
	check(is_equal_approx(rad_to_deg(player.rotation.y), 30.0), "setup_remote() keeps the current facing")

	player.setup_local()
	check(player.is_local() and input.is_active() and camera.is_current(),
			"setup_local() turns local input and the camera back on")
	await wait_physics_frames(5)
	check(is_equal_approx(rad_to_deg(player.rotation.y), 30.0), "setup_local() keeps the current facing (no snap)")
	await _free_arena()


# --- Helpers ----------------------------------------------------------------------

func _new_arena() -> void:
	_arena = Node3D.new()
	_arena.name = "TestArena"
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	_arena.add_child(ground)
	get_tree().root.add_child(_arena)


func _free_arena() -> void:
	release_player_actions()
	_arena.queue_free()
	await get_tree().process_frame


func _spawn(mode: PlayerController.ControlMode, pos: Vector3) -> PlayerController:
	var player := PLAYER_SCENE.instantiate() as PlayerController
	player.control_mode = mode
	player.position = pos
	_arena.add_child(player)
	return player


func _input_of(player: PlayerController) -> PlayerInput:
	return player.get_node("PlayerInput") as PlayerInput


func _camera_of(player: PlayerController) -> Camera3D:
	return player.get_node("Head/Camera3D") as Camera3D


func _state(move: Vector2 = Vector2.ZERO, sprint: bool = false, jump: bool = false,
		yaw_degrees: float = 0.0, pitch_degrees: float = 0.0) -> PlayerInputState:
	var state := PlayerInputState.new()
	state.move = move
	state.sprint = sprint
	state.jump = jump
	state.yaw = deg_to_rad(yaw_degrees)
	state.pitch = deg_to_rad(pitch_degrees)
	return state


func _count_takeoffs(player: PlayerController, frames: int) -> int:
	var takeoffs := 0
	var was_on_floor := player.is_on_floor()
	for i in frames:
		await get_tree().physics_frame
		if was_on_floor and not player.is_on_floor():
			takeoffs += 1
		was_on_floor = player.is_on_floor()
	return takeoffs


# Resets to start, then plays a fixed input sequence and returns the end position.
func _run_input_script(player: PlayerController, start: Transform3D) -> Vector3:
	player.reset_to(start)
	await wait_physics_frames(10)
	var steps := [
		[20, _state(Vector2(0, -1), false, false, 20.0)],
		[20, _state(Vector2(0, -1), true, false, 20.0)],
		[1, _state(Vector2(0, -1), true, true, 20.0)],
		[40, _state(Vector2(1, -1).normalized(), true, false, 50.0)],
		[30, _state(Vector2.ZERO, false, false, 50.0)],
	]
	for step in steps:
		player.set_input_state(step[1])
		await wait_physics_frames(step[0])
	return player.global_position
