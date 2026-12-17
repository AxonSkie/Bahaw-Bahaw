class_name PlayerSpawner
extends Node
## Creates every player, places it at a spawn point, and respawns it.
## Players are never placed in a scene by hand: this is the only code that
## adds them, so networking can build on it later.
##
## Choosing a spawn point: a player uses the SpawnPoints of its own team in
## turn, skipping any point another player is standing on. If none is free,
## it uses a free neutral point (team NONE). If there is still none, the
## request is refused: nothing is created or moved, an error is reported and
## spawn_refused is emitted. A player is never put at a fallback position.

## A new player was created and placed.
signal player_spawned(player: PlayerController)
## An existing player was moved back to a spawn point.
signal player_respawned(player: PlayerController)
## A spawn or respawn was refused; nothing was created or moved.
signal spawn_refused(player_id: int, reason: String)

## Another player within this height above or below a point does not block it.
const BLOCKING_HEIGHT := 2.0

## Scene created for each player. Its root must be a PlayerController.
@export var player_scene: PackedScene = preload("res://scenes/player/player.tscn")
## Players are added as children of this node. Keep it at the origin without
## rotation, because a player's facing is applied relative to it.
@export var players_root: Node3D
## A spawn point is taken while another player stands closer than this,
## in metres across the ground. Players are 0.8 m wide.
@export var spawn_clearance: float = 1.0

var _spawn_points: Array[SpawnPoint] = []
var _players: Dictionary[int, PlayerController] = {}
var _next_point: Dictionary[int, int] = {}  # team -> index of the point to try first


## Uses the SpawnPoints found under the given node, usually the map,
## replacing any found before.
func collect_spawn_points(from: Node) -> void:
	_spawn_points.clear()
	_next_point.clear()
	for node in from.find_children("*", "Marker3D", true, false):
		if node is SpawnPoint:
			_spawn_points.append(node)


## The spawn points of one team, in scene order.
func get_spawn_points(team: Teams.Id) -> Array[SpawnPoint]:
	var result: Array[SpawnPoint] = []
	for point in _spawn_points:
		if is_instance_valid(point) and point.team == team:
			result.append(point)
	return result


## Creates a player and places it at a spawn point for its team.
## player_id is any number of 1 or more that no other player is using; this
## spawner gives no ID a special meaning. Returns null if the spawn is refused.
func spawn_player(player_id: int, team: Teams.Id, mode: PlayerController.ControlMode) -> PlayerController:
	if player_id < 1:
		_refuse(player_id, "player IDs must be 1 or higher")
		return null
	if get_player(player_id) != null:
		_refuse(player_id, "player ID %d is already in use" % player_id)
		return null
	if mode == PlayerController.ControlMode.LOCAL and get_local_player() != null:
		_refuse(player_id, "there is already a local player (%s)" % get_local_player().name)
		return null
	if players_root == null:
		_refuse(player_id, "players_root is not set")
		return null
	var instance: Node = player_scene.instantiate() if player_scene != null else null
	var player := instance as PlayerController
	if player == null:
		if instance != null:
			instance.free()
		_refuse(player_id, "player_scene is not a PlayerController scene")
		return null
	var point := _pick_spawn_point(team, null)
	if point == null:
		player.free()
		_refuse(player_id, _no_point_reason(team))
		return null

	player.name = "Player_%d" % player_id
	player.player_id = player_id
	player.team = team
	player.control_mode = mode
	players_root.add_child(player)
	player.reset_to(point.global_transform)
	_players[player_id] = player
	player.tree_exiting.connect(_forget_player.bind(player_id), CONNECT_ONE_SHOT)
	player_spawned.emit(player)
	return player


## Moves one of this spawner's players back to a free spawn point for its
## team. The same node is reused; reset_to() resets position, facing,
## velocity and input. Returns false if refused, and the player is not moved.
func respawn(player: PlayerController) -> bool:
	if not is_instance_valid(player):
		_refuse(0, "the player no longer exists")
		return false
	if get_player(player.player_id) != player:
		_refuse(player.player_id, "%s was not created by this spawner" % player.name)
		return false
	var point := _pick_spawn_point(player.team, player)
	if point == null:
		_refuse(player.player_id, _no_point_reason(player.team))
		return false
	player.reset_to(point.global_transform)
	player_respawned.emit(player)
	return true


func get_player(player_id: int) -> PlayerController:
	var player: Variant = _players.get(player_id)
	return player if is_instance_valid(player) else null


## Every player, in the order they were spawned.
func get_players() -> Array[PlayerController]:
	var result: Array[PlayerController] = []
	for player: Variant in _players.values():
		if is_instance_valid(player):
			result.append(player)
	return result


## The player controlled by this computer, or null if there is none.
func get_local_player() -> PlayerController:
	for player in get_players():
		if player.is_local():
			return player
	return null


func _pick_spawn_point(team: Teams.Id, ignore: PlayerController) -> SpawnPoint:
	var point := _next_free_point(team, ignore)
	if point == null and team != Teams.Id.NONE:
		point = _next_free_point(Teams.Id.NONE, ignore)
	return point


# Tries the team's points in turn, starting after the one used last.
func _next_free_point(team: Teams.Id, ignore: PlayerController) -> SpawnPoint:
	var points := get_spawn_points(team)
	var start: int = _next_point.get(team, 0)
	for i in points.size():
		var index := (start + i) % points.size()
		if not _is_taken(points[index], ignore):
			_next_point[team] = (index + 1) % points.size()
			return points[index]
	return null


func _is_taken(point: SpawnPoint, ignore: PlayerController) -> bool:
	var spot := point.global_position
	for player in get_players():
		if player == ignore:
			continue
		var offset := player.global_position - spot
		if Vector2(offset.x, offset.z).length() < spawn_clearance and absf(offset.y) < BLOCKING_HEIGHT:
			return true
	return false


func _no_point_reason(team: Teams.Id) -> String:
	var usable := get_spawn_points(team).size()
	var which := "neutral"
	if team != Teams.Id.NONE:
		usable += get_spawn_points(Teams.Id.NONE).size()
		which = "Team %s or neutral" % Teams.name_of(team)
	if usable == 0:
		return "the map has no %s spawn point" % which
	return "all %d %s spawn points are taken by other players" % [usable, which]


func _refuse(player_id: int, reason: String) -> void:
	push_error("PlayerSpawner refused player %d: %s." % [player_id, reason])
	spawn_refused.emit(player_id, reason)


func _forget_player(player_id: int) -> void:
	_players.erase(player_id)
