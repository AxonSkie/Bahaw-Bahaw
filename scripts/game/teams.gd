class_name Teams
extends RefCounted
## Team identifiers, the single list of teams in the game.
## A and B are placeholder names; real team names and colours come later.

enum Id {
	NONE,  ## No team. On a SpawnPoint: a neutral point any team may use.
	A,
	B,
}


## Readable name for messages, for example "A".
static func name_of(team: Id) -> String:
	var key: Variant = Id.find_key(team)
	return key if key != null else "unknown (%d)" % team
