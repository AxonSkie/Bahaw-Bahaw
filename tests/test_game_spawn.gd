extends "res://tests/test_case.gd"
## Phase 2.4: teams, spawn points, PlayerSpawner (spawning, team assignment,
## refusals, overlap, respawning), KillZone, MouseCapture and the debug
## respawn key, then the game scene that ties them together.
## The refusal checks make PlayerSpawner print "PlayerSpawner refused player"
## errors on purpose; those errors are expected.

const LOCAL := PlayerController.ControlMode.LOCAL
const REMOTE := PlayerController.ControlMode.REMOTE
const A := Teams.Id.A
const B := Teams.Id.B
const NONE := Teams.Id.NONE
const PLAYER_WIDTH := 0.8
const GAME_SCENE_PATH := "res://scenes/main/game.tscn"
const TEST_MAP_PATH := "res://scenes/maps/test_map.tscn"

var _arena: Node3D
var _players_root: Node3D
var _points_root: Node
var _spawner: PlayerSpawner
var _spawned: Array = []
var _respawned: Array = []
var _refused: Array = []  # [player_id, reason]


func run() -> void:
	_check_teams_and_spawn_point()
	await _check_spawning_refusals_and_respawn()
	await _check_kill_zone()
	_check_mouse_capture()
	await _check_debug_respawn_key()
	await _check_test_map()
	await _check_game_start()
	await _check_game_configuration()
	await _check_falling_in_game()
	await _check_many_players_in_game()


# --- Building blocks, in an arena built in code ---------------------------------

func _check_teams_and_spawn_point() -> void:
	check(Teams.Id.NONE == 0 and Teams.Id.A == 1 and Teams.Id.B == 2, "teams are NONE (0), A (1) and B (2)")
	check(Teams.name_of(A) == "A" and Teams.name_of(B) == "B", "team names read A and B")
	var point := SpawnPoint.new()
	check(point is Marker3D and point.team == NONE, "a new SpawnPoint is a Marker3D with no team (neutral)")
	point.free()


func _check_spawning_refusals_and_respawn() -> void:
	_new_arena([
		[A, Vector3(-10, 0, 0), 0.0], [A, Vector3(-10, 0, 4), 0.0],
		[B, Vector3(10, 0, 0), 180.0], [B, Vector3(10, 0, 4), 180.0],
	])
	var a_points := _spawner.get_spawn_points(A)
	var b_points := _spawner.get_spawn_points(B)
	check(a_points.size() == 2 and b_points.size() == 2 and _spawner.get_spawn_points(NONE).is_empty(),
			"the spawner finds the 2 Team A and 2 Team B points")

	# Spawning and team assignment. IDs are arbitrary: none of them is 1.
	var local := _spawner.spawn_player(7, A, LOCAL)
	check(local != null and local.get_parent() == _players_root and local.name == "Player_7",
			"spawn_player creates Player_7 under the players node")
	if local == null:
		await _free_arena()
		return
	check(local.player_id == 7 and local.team == A and local.is_local(),
			"the player gets its ID (7), team (A) and LOCAL mode; no ID is special")
	check(_camera_of(local).is_current(), "the LOCAL player's camera is current")
	check(local.global_position.is_equal_approx(a_points[0].global_position) and is_zero_approx(local.rotation.y)
			and is_zero_approx(_head_of(local).rotation.x),
			"it stands on the first Team A point, facing the point's direction, head level")
	var sampled := _input_of(local).sample()
	check(is_zero_approx(sampled.yaw) and is_zero_approx(sampled.pitch), "its PlayerInput look angles match the spawn facing")
	check(_spawned == [local], "player_spawned is emitted once, with the new player")
	check(_spawner.get_player(7) == local and _spawner.get_local_player() == local, "get_player(7) and get_local_player() find it")

	var remote_b := _spawner.spawn_player(3, B, REMOTE)
	var remote_a := _spawner.spawn_player(4, A, REMOTE)
	var remote_b2 := _spawner.spawn_player(5, B, REMOTE)
	if remote_b == null or remote_a == null or remote_b2 == null:
		check(false, "three more players spawn")
		await _free_arena()
		return
	check(remote_b.global_position.is_equal_approx(b_points[0].global_position)
			and is_equal_approx(absf(rad_to_deg(remote_b.rotation.y)), 180.0),
			"a Team B player stands on the first Team B point, facing the other way (180°)")
	check(remote_b.team == B and not remote_b.is_local() and not _camera_of(remote_b).is_current()
			and _camera_of(local).is_current(), "the REMOTE Team B player does not take the camera")
	check(remote_a.global_position.is_equal_approx(a_points[1].global_position),
			"a second Team A player gets the next free Team A point, not the taken one")
	check(remote_b2.global_position.is_equal_approx(b_points[1].global_position),
			"a second Team B player gets the second Team B point")
	var everyone := [local, remote_b, remote_a, remote_b2]
	var own_team := true
	for player: PlayerController in everyone:
		var point := _point_under(player)
		own_team = own_team and point != null and point.team == player.team
	check(own_team, "every player stands on a spawn point of its own team")
	check(_min_distance(everyone) >= PLAYER_WIDTH,
			"no two players overlap (closest pair %.2f m apart; players are 0.8 m wide)" % _min_distance(everyone))
	check(_spawner.get_players().map(func(p: PlayerController) -> int: return p.player_id) == [7, 3, 4, 5],
			"get_players() lists all four in spawn order")

	# Invalid requests are refused: nothing is created, an error says why.
	_expect_spawn_refused(_spawner, 3, A, REMOTE, "already in use", "a duplicate player ID (3) is refused")
	_expect_spawn_refused(_spawner, 0, A, REMOTE, "1 or higher", "player ID 0 is refused")
	_expect_spawn_refused(_spawner, -2, A, REMOTE, "1 or higher", "a negative player ID is refused")
	_expect_spawn_refused(_spawner, 8, B, LOCAL, "already a local player", "a second LOCAL player is refused")
	_expect_spawn_refused(_spawner, 9, A, REMOTE, "taken",
			"a third Team A player is refused while both Team A points are occupied, instead of overlapping")
	_expect_spawn_refused(_spawner, 10, NONE, REMOTE, "no neutral spawn point",
			"a player without a team is refused when the map has no neutral point")

	# Invalid spawn configurations.
	var empty_map := Node3D.new()
	_arena.add_child(empty_map)
	_expect_spawn_refused(_make_spawner(empty_map), 20, A, REMOTE, "no Team A or neutral spawn point",
			"a map without spawn points is refused; nobody is put at the origin")
	var no_root := _make_spawner(_arena)
	no_root.players_root = null
	_expect_spawn_refused(no_root, 21, A, REMOTE, "players_root is not set", "a spawner without a players node is refused")
	var wrong_scene := _make_spawner(_arena)
	wrong_scene.player_scene = _non_player_scene()
	_expect_spawn_refused(wrong_scene, 22, A, REMOTE, "not a PlayerController",
			"a player scene that is not a PlayerController is refused (and nothing is left behind)")
	var spot := local.global_position
	check(not wrong_scene.respawn(local) and "not created by this spawner" in _last_reason() and local.global_position == spot,
			"respawning a player that another spawner created is refused")

	# Neutral points: for players without a team, and a fallback for full teams.
	_add_point(NONE, Vector3(0, 0, -10), 90.0)
	_add_point(NONE, Vector3(0, 0, -14), 90.0)
	_spawner.collect_spawn_points(_arena)
	var n_points := _spawner.get_spawn_points(NONE)
	var no_team := _spawner.spawn_player(10, NONE, REMOTE)
	check(no_team != null and no_team.global_position.is_equal_approx(n_points[0].global_position),
			"a player without a team uses a neutral point")
	var overflow_a := _spawner.spawn_player(9, A, REMOTE)
	check(overflow_a != null and overflow_a.team == A and overflow_a.global_position.is_equal_approx(n_points[1].global_position),
			"a Team A player falls back to a free neutral point when every Team A point is taken")
	_expect_spawn_refused(_spawner, 11, B, REMOTE, "taken",
			"with every team and neutral point taken, the spawn is refused")

	# Respawning a REMOTE player that has wandered off, sprinting and looking around.
	remote_a.reset_to(Transform3D(Basis(), Vector3(-20, 0, 20)))
	remote_a.set_input_state(_state(Vector2(0, -1), true, false, 45.0, 20.0))
	await wait_physics_frames(20)
	var was_moving := remote_a.get_horizontal_speed() > 4.0 and remote_a.is_sprinting()
	var respawns_before := _respawned.size()
	var children_before := _players_root.get_child_count()
	check(was_moving and _spawner.respawn(remote_a), "respawn() succeeds for a player sprinting elsewhere")
	check(_spawner.get_player(4) == remote_a and _players_root.get_child_count() == children_before,
			"respawn reuses the same player node; no player is added or removed")
	var point := _point_under(remote_a)
	check(point != null and point.team == A and _min_distance(_spawner.get_players()) >= PLAYER_WIDTH,
			"it is back on a free Team A point, overlapping nobody")
	check(point != null and remote_a.velocity == Vector3.ZERO and not remote_a.is_sprinting()
			and is_equal_approx(remote_a.rotation.y, point.rotation.y) and is_zero_approx(_head_of(remote_a).rotation.x),
			"respawn resets velocity, sprint, facing (the point's) and head pitch")
	check(_respawned.size() == respawns_before + 1 and _respawned[-1] == remote_a, "player_respawned is emitted once, with that player")
	spot = remote_a.global_position
	await wait_physics_frames(20)
	check(remote_a.global_position.distance_to(spot) < 0.01, "its old input is cleared, so it stays on the spawn point")

	# Respawning the LOCAL player resets its view and its PlayerInput look angles.
	local.reset_to(Transform3D(Basis(), Vector3(-25, 0, -25)))
	_input_of(local).add_look_delta(Vector2(200, -100))
	var local_ok := _spawner.respawn(local)
	var local_point := _point_under(local)
	sampled = _input_of(local).sample()
	check(local_ok and local_point != null and local_point.team == A and local.is_local() and _camera_of(local).is_current(),
			"a LOCAL player respawns on a Team A point and keeps its camera")
	check(is_zero_approx(local.rotation.y) and is_zero_approx(_head_of(local).rotation.x)
			and is_zero_approx(sampled.yaw) and is_zero_approx(sampled.pitch),
			"its view and PlayerInput look angles are reset to the point's facing")

	# A respawn with no free point is refused and leaves the player where it is.
	remote_b.reset_to(Transform3D(Basis(), Vector3(25, 0, 25)))
	var blocker := _spawner.spawn_player(12, B, REMOTE)  # takes the point remote_b left
	spot = remote_b.global_position
	respawns_before = _respawned.size()
	var refusals_before := _refused.size()
	var refused := not _spawner.respawn(remote_b)
	check(blocker != null and refused and _refused.size() == refusals_before + 1 and "taken" in _last_reason()
			and remote_b.global_position == spot and _respawned.size() == respawns_before,
			"respawn is refused when no free point exists, and the player is not moved")
	await _free_arena()


func _check_kill_zone() -> void:
	_new_arena([[A, Vector3(-10, 0, 0), 0.0], [A, Vector3(-10, 0, 4), 0.0]])
	var zone := KillZone.new()
	zone.collision_layer = 0
	zone.set_collision_layer_value(4, true)
	zone.collision_mask = 0
	zone.set_collision_mask_value(2, true)
	zone.monitorable = false
	zone.position = Vector3(0, -15, 0)
	zone.add_child(_box_shape(Vector3(60, 10, 60)))
	_arena.add_child(zone)
	var reported: Array = []
	var touched: Array = []
	zone.player_entered.connect(func(player: PlayerController) -> void: reported.append(player))
	zone.body_entered.connect(func(body: Node3D) -> void: touched.append(body))

	var remote := _spawner.spawn_player(1, A, REMOTE)
	remote.reset_to(Transform3D(Basis(), Vector3(-10, -3, 0)))  # below the floor
	await _wait_until(func() -> bool: return not reported.is_empty(), 150)
	check(reported == [remote], "a REMOTE player falling below the map is reported once by the kill zone")

	var crate := RigidBody3D.new()
	crate.collision_layer = 0
	crate.set_collision_layer_value(2, true)
	crate.collision_mask = 0
	crate.position = Vector3(10, -3, 10)
	crate.add_child(_box_shape(Vector3(1, 1, 1)))
	_arena.add_child(crate)
	await _wait_until(func() -> bool: return crate in touched, 150)
	check(crate in touched and reported.size() == 1, "a falling body that is not a player is detected but not reported")

	var local := _spawner.spawn_player(2, A, LOCAL)
	local.reset_to(Transform3D(Basis(), Vector3(-10, -3, 4)))
	await _wait_until(func() -> bool: return reported.size() == 2, 150)
	check(reported.size() == 2 and reported[1] == local, "a LOCAL player is reported too")
	await _free_arena()


func _check_mouse_capture() -> void:
	var mouse := MouseCapture.new()
	get_tree().root.add_child(mouse)
	var changes: Array = []
	mouse.capture_changed.connect(func(captured: bool) -> void: changes.append(captured))
	check(not mouse.is_captured(), "MouseCapture starts released")
	mouse.capture()
	mouse.capture()
	check(mouse.is_captured() and changes == [true], "capture() captures the mouse and reports it once")
	_push_key(KEY_ESCAPE)
	check(not mouse.is_captured() and changes == [true, false], "Esc releases the mouse")
	_push_key(KEY_ESCAPE)
	_push_click(MOUSE_BUTTON_RIGHT)
	check(not mouse.is_captured() and changes.size() == 2, "Esc again or a right click changes nothing")
	_push_click(MOUSE_BUTTON_LEFT)
	check(mouse.is_captured() and changes == [true, false, true], "a left click captures it again")
	_push_click(MOUSE_BUTTON_LEFT)
	check(mouse.is_captured() and changes.size() == 3, "a left click while captured changes nothing")
	mouse.free()


func _check_debug_respawn_key() -> void:
	check(OS.is_debug_build(), "tests run in a debug build, where the debug respawn key exists")
	var debug := DebugRespawn.new()
	get_tree().root.add_child(debug)
	await get_tree().process_frame
	check(is_instance_valid(debug) and not debug.is_queued_for_deletion(), "in a debug build the DebugRespawn node stays")
	var requests := [0]
	debug.respawn_requested.connect(func() -> void: requests[0] += 1)
	_push_key(KEY_F9)
	check(requests[0] == 1, "F9 requests a respawn")
	_push_key(KEY_F9, true)
	_push_key(KEY_F9, false, false)
	_push_key(KEY_F8)
	check(requests[0] == 1, "a held-key repeat, the key release and other keys do not")
	var f9_bound := false
	for action in InputMap.get_actions():
		for event in InputMap.action_get_events(action):
			var key := event as InputEventKey
			f9_bound = f9_bound or (key != null and (key.physical_keycode == KEY_F9 or key.keycode == KEY_F9))
	check(not f9_bound, "F9 is not bound to any input action, so it is not a gameplay control")
	debug.free()


# --- The test map and the game scene -----------------------------------------------

func _check_test_map() -> void:
	var map := (load(TEST_MAP_PATH) as PackedScene).instantiate() as Node3D
	get_tree().root.add_child(map)
	await wait_physics_frames(2)
	check(map.find_children("*", "CharacterBody3D", true, false).is_empty()
			and map.find_children("*", "CanvasLayer", true, false).is_empty()
			and map.find_children("*", "Camera3D", true, false).is_empty(),
			"test_map.tscn loads on its own as a map only: no player, HUD or camera")

	var points: Array[SpawnPoint] = []
	for node in map.find_children("*", "Marker3D", true, false):
		if node is SpawnPoint:
			points.append(node)
	var counts := {NONE: 0, A: 0, B: 0}
	for point in points:
		counts[point.team] += 1
	check(counts[A] == 3 and counts[B] == 3 and counts[NONE] == 0, "the map has 3 Team A and 3 Team B spawn points")
	check(not points.is_empty() and points[0].team == A and points[0].global_position.is_equal_approx(Vector3(0, 0, 22))
			and points[0].global_basis.is_equal_approx(Basis()),
			"the first Team A point is the Phase 2.1 start: (0, 0, 22), facing -Z")

	var space := map.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var upright := true
	var on_floor := true
	var room := true
	var facing := true
	for point in points:
		var spot := point.global_position
		upright = upright and point.global_basis.y.is_equal_approx(Vector3.UP)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.5, spot + Vector3.DOWN * 0.5, 1))
		on_floor = on_floor and not hit.is_empty() and absf(hit.position.y - spot.y) < 0.02
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform = Transform3D(Basis(), spot + Vector3(0, 0.95, 0))
		query.collision_mask = 1
		room = room and space.intersect_shape(query, 1).is_empty()
		var forward := -point.global_basis.z
		facing = facing and forward.is_equal_approx(Vector3.FORWARD if point.team == A else Vector3.BACK)
	check(upright, "every spawn point is upright (turned only around Y)")
	check(on_floor, "every spawn point stands on the floor")
	check(room, "every spawn point has room for a player: no wall or crate inside the player's capsule")
	check(facing, "Team A points face -Z and Team B points face +Z, towards each other")
	var spawner := PlayerSpawner.new()
	var clearance := spawner.spawn_clearance
	spawner.free()
	check(_min_distance(points) >= clearance,
			"spawn points are at least %.1f m apart, so players spawned together never block each other" % clearance)

	var zones: Array[KillZone] = []
	for node in map.find_children("*", "Area3D", true, false):
		if node is KillZone:
			zones.append(node)
	check(zones.size() == 1, "the map has one kill zone")
	if zones.size() == 1:
		var zone := zones[0]
		check(zone.collision_layer == 8 and zone.collision_mask == 2 and zone.monitoring and not zone.monitorable,
				"the kill zone is on layer 4 (triggers) only and detects only layer 2 (players)")
		var zone_box := _shapes_aabb(zone)
		var map_box := AABB()
		var first := true
		for body in map.find_children("*", "StaticBody3D", true, false):
			map_box = _shapes_aabb(body) if first else map_box.merge(_shapes_aabb(body))
			first = false
		check(zone_box.end.y <= map_box.position.y - 5.0,
				"the kill zone's top (y=%.1f) is at least 5 m below the lowest floor (y=%.1f)" % [zone_box.end.y, map_box.position.y])
		check(zone_box.position.x <= map_box.position.x and zone_box.end.x >= map_box.end.x
				and zone_box.position.z <= map_box.position.z and zone_box.end.z >= map_box.end.z,
				"the kill zone covers the whole map footprint")
	map.queue_free()
	await get_tree().process_frame


func _check_game_start() -> void:
	var main_path: String = ProjectSettings.get_setting("application/run/main_scene", "")
	check(main_path == GAME_SCENE_PATH, "the main scene is game.tscn")
	var game := _new_game()
	await wait_physics_frames(2)
	var names := game.get_children().map(func(node: Node) -> String: return String(node.name))
	check(names == ["Map", "Players", "PlayerSpawner", "MouseCapture", "DebugRespawn", "HUD"],
			"the game scene holds Map, Players, PlayerSpawner, MouseCapture, DebugRespawn and HUD")
	check(game.get_node("Map").scene_file_path == TEST_MAP_PATH, "its map is test_map.tscn")
	var local := game.get_local_player()
	check(local != null and game.get_spawner().get_players().size() == 1 and _players_root.get_child_count() == 1
			and local.get_parent() == _players_root, "at start the spawner creates exactly one player, under Players")
	if local == null:
		await _free_game(game)
		return
	check(local.is_local() and local.team == A and local.player_id == game.local_player_id,
			"it is the LOCAL Team A player, with the game's local_player_id")
	check(_camera_of(local).is_current() and game.get_mouse_capture().is_captured(),
			"its camera is current and the game has captured the mouse")
	check(local.global_position.is_equal_approx(Vector3(0, 0, 22)) and is_zero_approx(local.rotation.y),
			"it starts where Phase 2.1 started: (0, 0, 22), facing -Z")
	await _free_game(game)


func _check_game_configuration() -> void:
	var game := _new_game(_use_id_42_on_team_b)
	var local := game.get_local_player()
	check(local != null and local.player_id == 42 and local.name == "Player_42", "the local player ID is configurable (42)")
	var point := _point_under(local) if local != null else null
	check(point != null and point.name == "TeamB_1" and is_equal_approx(absf(rad_to_deg(local.rotation.y)), 180.0),
			"with local_team B the local player starts on the first Team B point, facing +Z")
	await _free_game(game)

	game = _new_game(_use_id_0)
	check(game.get_local_player() == null and _players_root.get_child_count() == 0 and not game.get_mouse_capture().is_captured()
			and "1 or higher" in _last_reason(),
			"an invalid local player ID is refused: no player, mouse left alone (\"%s\")" % _last_reason())
	await _free_game(game)

	game = _new_game(_use_empty_map)
	check(game.get_local_player() == null and _players_root.get_child_count() == 0 and "no Team A or neutral spawn point" in _last_reason(),
			"a map without spawn points is refused with a clear error; nobody is put at the origin (\"%s\")" % _last_reason())
	await _free_game(game)


func _check_falling_in_game() -> void:
	var game := _new_game()
	var local := game.get_local_player()
	var snapshots: Array = []
	game.get_spawner().player_respawned.connect(func(player: PlayerController) -> void: snapshots.append(_snapshot(player)))
	await wait_physics_frames(30)

	# Fall out of the map below the floor, turned and looking up.
	local.reset_to(Transform3D(Basis(), Vector3(10, -3, 10)))
	_input_of(local).add_look_delta(Vector2(150, -100))
	var lowest := local.global_position.y
	for i in 180:
		await get_tree().physics_frame
		if not snapshots.is_empty():
			break
		lowest = minf(lowest, local.global_position.y)
	check(snapshots.size() == 1 and lowest < -10.0,
			"a local player falling out of the map reaches the kill zone (y=%.1f) and is respawned once" % lowest)
	if snapshots.is_empty():
		await _free_game(game)
		return
	var snap: Dictionary = snapshots[0]
	var point := _point_at(snap["position"])
	check(game.get_local_player() == local and _players_root.get_child_count() == 1,
			"the same player node is reused; no player is added")
	check(point != null and point.team == A, "it respawns on a Team A spawn point (%s)" % (point.name if point else "none"))
	check(point != null and snap["velocity"] == Vector3.ZERO and is_equal_approx(snap["yaw"], point.rotation.y)
			and is_zero_approx(snap["pitch"]), "the fall speed is gone, and it faces the point's direction with the head level")
	check(point != null and is_equal_approx(snap["input_yaw"], point.rotation.y) and is_zero_approx(snap["input_pitch"]),
			"PlayerInput's look angles match the new facing")
	check(local.is_local() and _camera_of(local).is_current() and game.get_mouse_capture().is_captured(),
			"it is still the LOCAL player, with its camera and the captured mouse")

	await wait_physics_frames(20)
	Input.action_press("move_forward")
	await wait_physics_frames(40)
	release_player_actions()
	check(local.velocity.z < -4.9 and absf(local.velocity.x) < 0.05, "W then walks along the spawn facing (v=%s)" % local.velocity)
	_input_of(local).add_look_delta(Vector2(100, 0))
	check(is_equal_approx(rad_to_deg(local.rotation.y), -15.0),
			"mouse look continues from the spawn facing (yaw %.2f°)" % rad_to_deg(local.rotation.y))

	local.reset_to(Transform3D(Basis(), Vector3(-10, -3, -10)))
	await _wait_until(func() -> bool: return snapshots.size() == 2, 180)
	check(snapshots.size() == 2 and _point_at(snapshots[1]["position"]) != null and _point_at(snapshots[1]["position"]).team == A,
			"falling a second time respawns it again")

	# Development-only respawn key.
	local.reset_to(Transform3D(Basis(Vector3.UP, 1.0), Vector3.ZERO))
	await wait_physics_frames(10)
	_push_key(KEY_F9)
	await wait_physics_frames(2)
	point = _point_under(local)
	check(snapshots.size() == 3 and point != null and point.team == A,
			"F9 (debug builds only) respawns the local player on a Team A point")
	await _free_game(game)


func _check_many_players_in_game() -> void:
	var game := _new_game()
	var spawner := game.get_spawner()
	var joined := true
	for id in [101, 102]:
		joined = joined and spawner.spawn_player(id, A, REMOTE) != null
	for id in [201, 202, 203]:
		joined = joined and spawner.spawn_player(id, B, REMOTE) != null
	var everyone := spawner.get_players()
	check(joined and everyone.size() == 6, "five REMOTE players join the local player: two more in Team A, three in Team B")
	var own_team := true
	for player in everyone:
		var point := _point_under(player)
		own_team = own_team and point != null and point.team == player.team
	check(own_team and _min_distance(everyone) >= PLAYER_WIDTH,
			"all six stand on different spawn points of their own team; none overlap (closest %.1f m)" % _min_distance(everyone))
	_expect_spawn_refused(spawner, 103, A, REMOTE, "taken",
			"a fourth Team A player is refused while all 3 Team A points are occupied")

	var faller := spawner.get_player(101)
	var respawns_before := _respawned.size()
	faller.reset_to(Transform3D(Basis(), Vector3(-20, -3, 0)))
	await _wait_until(func() -> bool: return _respawned.size() > respawns_before, 180)
	var point := _point_under(faller)
	check(_respawned.size() == respawns_before + 1 and point != null and point.team == A
			and _min_distance(spawner.get_players()) >= PLAYER_WIDTH,
			"a REMOTE Team A player that falls respawns on the free Team A point, overlapping nobody")
	faller = spawner.get_player(201)
	faller.reset_to(Transform3D(Basis(), Vector3(20, -3, 0)))
	await _wait_until(func() -> bool: return _respawned.size() > respawns_before + 1, 180)
	point = _point_under(faller)
	check(point != null and point.team == B, "a REMOTE Team B player that falls respawns on a Team B point")
	await _free_game(game)


# --- Helpers ------------------------------------------------------------------------

# Instances the game scene; setup (if given) runs before it enters the tree.
func _new_game(setup: Callable = Callable()) -> Game:
	_spawned.clear()
	_respawned.clear()
	_refused.clear()
	var game := (load(GAME_SCENE_PATH) as PackedScene).instantiate() as Game
	if setup.is_valid():
		setup.call(game)
	_watch(game.get_node("PlayerSpawner") as PlayerSpawner)
	_players_root = game.get_node("Players") as Node3D
	_points_root = game
	get_tree().root.add_child(game)
	return game


func _free_game(game: Game) -> void:
	release_player_actions()
	game.queue_free()
	await get_tree().process_frame


func _use_id_42_on_team_b(game: Game) -> void:
	game.local_player_id = 42
	game.local_team = B


func _use_id_0(game: Game) -> void:
	game.local_player_id = 0


func _use_empty_map(game: Game) -> void:
	var map := game.get_node("Map")
	game.remove_child(map)
	map.free()
	var empty := Node3D.new()
	empty.name = "Map"
	game.add_child(empty)
	game.move_child(empty, 0)


func _snapshot(player: PlayerController) -> Dictionary:
	var sampled := _input_of(player).sample()
	return {
		"position": player.global_position, "velocity": player.velocity,
		"yaw": player.rotation.y, "pitch": _head_of(player).rotation.x,
		"input_yaw": sampled.yaw, "input_pitch": sampled.pitch,
	}


# World-space box around all box-shaped collision shapes of a body or area.
func _shapes_aabb(node: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for child in node.get_children():
		var shape_node := child as CollisionShape3D
		var box := shape_node.shape as BoxShape3D if shape_node != null else null
		if box == null:
			continue
		var aabb := shape_node.global_transform * AABB(-box.size * 0.5, box.size)
		result = aabb if first else result.merge(aabb)
		first = false
	return result

func _new_arena(points: Array) -> void:
	_spawned.clear()
	_respawned.clear()
	_refused.clear()
	_arena = Node3D.new()
	_arena.name = "SpawnArena"
	var ground := StaticBody3D.new()
	var ground_shape := _box_shape(Vector3(200, 1, 200))
	ground_shape.position = Vector3(0, -0.5, 0)
	ground.add_child(ground_shape)
	_arena.add_child(ground)
	_players_root = Node3D.new()
	_players_root.name = "Players"
	_arena.add_child(_players_root)
	_points_root = _arena
	get_tree().root.add_child(_arena)
	for spec: Array in points:
		_add_point(spec[0], spec[1], spec[2])
	_spawner = _make_spawner(_arena)


func _free_arena() -> void:
	release_player_actions()
	_arena.queue_free()
	await get_tree().process_frame


func _add_point(team: Teams.Id, pos: Vector3, yaw_degrees: float) -> void:
	var point := SpawnPoint.new()
	point.team = team
	point.position = pos
	point.rotation.y = deg_to_rad(yaw_degrees)
	_arena.add_child(point)


# A spawner using the arena's players node, with its signals recorded.
func _make_spawner(map: Node) -> PlayerSpawner:
	var spawner := PlayerSpawner.new()
	spawner.players_root = _players_root
	_arena.add_child(spawner)
	spawner.collect_spawn_points(map)
	_watch(spawner)
	return spawner


func _watch(spawner: PlayerSpawner) -> void:
	spawner.player_spawned.connect(func(player: PlayerController) -> void: _spawned.append(player))
	spawner.player_respawned.connect(func(player: PlayerController) -> void: _respawned.append(player))
	spawner.spawn_refused.connect(func(id: int, reason: String) -> void: _refused.append([id, reason]))


# Checks that a spawn request is refused with the expected reason and that
# nothing was created: no player, no signal, no leftover node.
func _expect_spawn_refused(spawner: PlayerSpawner, player_id: int, team: Teams.Id,
		mode: PlayerController.ControlMode, reason_part: String, description: String) -> void:
	var players_before := spawner.get_players().size()
	var children_before := _players_root.get_child_count()
	var spawned_before := _spawned.size()
	var refused_before := _refused.size()
	var orphans_before := _orphan_count()
	var result := spawner.spawn_player(player_id, team, mode)
	var reported: bool = _refused.size() == refused_before + 1 and _refused[-1][0] == player_id and reason_part in _last_reason()
	var nothing_made := result == null and spawner.get_players().size() == players_before \
			and _players_root.get_child_count() == children_before and _spawned.size() == spawned_before \
			and _orphan_count() == orphans_before
	var reason := _last_reason() if _refused.size() > refused_before else "not refused"
	check(reported and nothing_made, "%s (\"%s\")" % [description, reason])


func _last_reason() -> String:
	return _refused[-1][1] if not _refused.is_empty() else ""


func _orphan_count() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _non_player_scene() -> PackedScene:
	var node := Node3D.new()
	var scene := PackedScene.new()
	scene.pack(node)
	node.free()
	return scene


func _box_shape(size: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	return shape


# The spawn point a player is standing on, or null.
func _point_under(player: PlayerController) -> SpawnPoint:
	return _point_at(player.global_position)


func _point_at(spot: Vector3) -> SpawnPoint:
	for node in _points_root.find_children("*", "Marker3D", true, false):
		var point := node as SpawnPoint
		if point != null and spot.distance_to(point.global_position) < 0.05:
			return point
	return null


# Smallest distance across the ground between any two of the players.
func _min_distance(players: Array) -> float:
	var smallest := INF
	for i in players.size():
		for j in range(i + 1, players.size()):
			var offset: Vector3 = players[i].global_position - players[j].global_position
			smallest = minf(smallest, Vector2(offset.x, offset.z).length())
	return smallest


func _wait_until(condition: Callable, max_frames: int) -> void:
	for i in max_frames:
		if condition.call():
			return
		await get_tree().physics_frame


func _push_key(code: Key, echo: bool = false, pressed: bool = true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	get_tree().root.push_input(event)


func _push_click(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	get_tree().root.push_input(event)


func _input_of(player: PlayerController) -> PlayerInput:
	return player.get_node("PlayerInput") as PlayerInput


func _camera_of(player: PlayerController) -> Camera3D:
	return player.get_node("Head/Camera3D") as Camera3D


func _head_of(player: PlayerController) -> Node3D:
	return player.get_node("Head") as Node3D


func _state(move: Vector2 = Vector2.ZERO, sprint: bool = false, jump: bool = false,
		yaw_degrees: float = 0.0, pitch_degrees: float = 0.0) -> PlayerInputState:
	var state := PlayerInputState.new()
	state.move = move
	state.sprint = sprint
	state.jump = jump
	state.yaw = deg_to_rad(yaw_degrees)
	state.pitch = deg_to_rad(pitch_degrees)
	return state
