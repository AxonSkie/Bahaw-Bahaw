class_name KillZone
extends Area3D
## Reports players that fall out of the playable area. Place it below a map
## with a CollisionShape3D child that covers the whole map.
##
## It only reports; the game scene decides what happens (a respawn for now).
## Collision: put it on layer 4 (triggers) and detect layer 2 (players).

## A player body entered the zone.
signal player_entered(player: PlayerController)

const PLAYERS_LAYER := 2


func _ready() -> void:
	if not get_collision_mask_value(PLAYERS_LAYER):
		push_warning("KillZone '%s' does not detect layer %d (players), so it will never fire." % [name, PLAYERS_LAYER])
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	var player := body as PlayerController
	if player != null:
		player_entered.emit(player)
