class_name MovementConfig
extends Resource
## Movement rules shared by every player. These are game rules, not player
## preferences: a future server will own them, so players cannot change them.
## Tune the values in res://resources/player/default_movement.tres.

## Top speed while walking.
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var walk_speed: float = 5.0
## Top speed while sprinting.
@export_range(0.0, 30.0, 0.1, "suffix:m/s") var sprint_speed: float = 8.0
## How fast horizontal speed builds toward the target speed on the ground.
@export_range(0.0, 200.0, 0.5, "suffix:m/s²") var acceleration: float = 35.0
## How fast horizontal speed drops to zero on the ground when no direction is held.
@export_range(0.0, 200.0, 0.5, "suffix:m/s²") var deceleration: float = 45.0
## Share of the ground acceleration and deceleration available in the air.
@export_range(0.0, 1.0, 0.05) var air_control: float = 0.3
## Upward speed applied on jump. 5.0 m/s clears a 1 m crate at default gravity.
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var jump_velocity: float = 5.0
## Furthest the head can look up or down. Applied to every player, so it is a rule.
@export_range(0.0, 90.0, 1.0, "suffix:°") var max_pitch_degrees: float = 89.0
