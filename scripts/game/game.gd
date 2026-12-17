class_name Game
extends Node3D
## Root of a running game: owns the map, the players and the HUD, and connects
## them. It decides who the local player is and what happens to a player that
## falls out of the map. Movement lives in the player; gameplay rules (tagging,
## prisoners, bases) will live in separate systems.
##
## Hierarchy (res://scenes/main/game.tscn):
##   Game
##     Map             a map-only scene: geometry, SpawnPoints, KillZones
##     Players         PlayerSpawner adds every player here
##     PlayerSpawner
##     MouseCapture
##     DebugRespawn    development builds only (F9)
##     HUD

## ID for this computer's player: any number of 1 or more. It has no special
## meaning; networking will hand out real IDs later.
@export var local_player_id: int = 1
## Team for this computer's player.
@export var local_team: Teams.Id = Teams.Id.A

@onready var _map: Node3D = $Map
@onready var _spawner: PlayerSpawner = $PlayerSpawner
@onready var _mouse_capture: MouseCapture = $MouseCapture


func _ready() -> void:
	_spawner.collect_spawn_points(_map)
	for node in _map.find_children("*", "Area3D", true, false):
		var zone := node as KillZone
		if zone != null:
			zone.player_entered.connect(_on_player_fell)
	var debug := get_node_or_null("DebugRespawn") as DebugRespawn
	if debug != null:
		debug.respawn_requested.connect(_on_debug_respawn_requested)

	var local_player := _spawner.spawn_player(local_player_id, local_team, PlayerController.ControlMode.LOCAL)
	if local_player != null:
		_mouse_capture.capture()


func get_local_player() -> PlayerController:
	return _spawner.get_local_player()


func get_spawner() -> PlayerSpawner:
	return _spawner


func get_mouse_capture() -> MouseCapture:
	return _mouse_capture


## The one place that decides to respawn a player. Online play will make this
## the server's decision. Deferred, so a player is never moved from inside a
## physics callback such as a kill zone's body_entered.
func request_respawn(player: PlayerController) -> void:
	_spawner.respawn.call_deferred(player)


func _on_player_fell(player: PlayerController) -> void:
	request_respawn(player)


func _on_debug_respawn_requested() -> void:
	var player := get_local_player()
	if player != null:
		request_respawn(player)
