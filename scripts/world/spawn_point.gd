class_name SpawnPoint
extends Marker3D
## A place where PlayerSpawner may put a player. Add these to a map.
##
## Only the position and the facing (rotation around Y) are used: players
## always appear upright, with the head level. Put the marker on the floor.
## A point with team NONE is neutral: players without a team use it, and
## other teams fall back to it when all of their own points are taken.

@export var team: Teams.Id = Teams.Id.NONE
