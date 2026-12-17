class_name PlayerController
extends CharacterBody3D
## First-person player: walking, sprinting, jumping, gravity and mouse look.
##
## Expected hierarchy (see res://scenes/player/player.tscn):
##   Player (CharacterBody3D)
##     CollisionShape3D
##     Head (Node3D)
##       Camera3D
##
## Mouse yaw turns the whole body and mouse pitch turns only the Head, so the
## body's basis always stays level and movement stays on the ground plane.
## This script only reads local input. Networking and gameplay rules (tagging,
## prisoners, bases) belong in separate systems.

@export_group("Movement")
## Top speed while walking.
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var walk_speed: float = 5.0
## Top speed while the sprint action is held.
@export_range(0.0, 30.0, 0.1, "suffix:m/s") var sprint_speed: float = 8.0
## How fast horizontal speed builds toward the target speed on the ground.
@export_range(0.0, 200.0, 0.5, "suffix:m/s²") var acceleration: float = 35.0
## How fast horizontal speed drops to zero on the ground when no direction is held.
@export_range(0.0, 200.0, 0.5, "suffix:m/s²") var deceleration: float = 45.0
## Share of the ground acceleration and deceleration available in the air.
@export_range(0.0, 1.0, 0.05) var air_control: float = 0.3
## Upward speed applied on jump. 5.0 m/s clears a 1 m crate at default gravity.
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var jump_velocity: float = 5.0

@export_group("Mouse Look")
## Degrees of rotation per pixel of mouse movement.
@export_range(0.01, 1.0, 0.01) var mouse_sensitivity: float = 0.15
## Flips vertical mouse look.
@export var invert_y: bool = false
## Furthest the camera can look up or down.
@export_range(0.0, 90.0, 1.0, "suffix:°") var max_pitch_degrees: float = 89.0

@onready var _head: Node3D = $Head


func _ready() -> void:
	_capture_mouse()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_release_mouse()
		get_viewport().set_input_as_handled()
		return

	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT \
			and not _is_mouse_captured():
		_capture_mouse()
		get_viewport().set_input_as_handled()
		return

	var motion := event as InputEventMouseMotion
	if motion != null and _is_mouse_captured():
		# screen_relative ignores the window stretch scale, so sensitivity
		# feels the same at every window size and resolution.
		_rotate_view(motion.screen_relative)


func _physics_process(delta: float) -> void:
	_apply_gravity(delta)
	_handle_jump()
	_apply_horizontal_movement(delta)
	move_and_slide()


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta


func _handle_jump() -> void:
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity


func _apply_horizontal_movement(delta: float) -> void:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	# The body only ever rotates around Y, so its basis keeps this direction level.
	var direction := transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)

	var target_speed: float = sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var target_velocity := direction * target_speed

	var rate: float = deceleration if input_dir.is_zero_approx() else acceleration
	if not is_on_floor():
		rate *= air_control

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(target_velocity, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _rotate_view(mouse_delta: Vector2) -> void:
	var radians_per_pixel := deg_to_rad(mouse_sensitivity)
	var pitch_sign := 1.0 if invert_y else -1.0
	var max_pitch := deg_to_rad(max_pitch_degrees)

	rotation.y -= mouse_delta.x * radians_per_pixel
	_head.rotation.x = clampf(
		_head.rotation.x + mouse_delta.y * radians_per_pixel * pitch_sign,
		-max_pitch,
		max_pitch
	)


# Mouse capture lives here while the prototype has no menus. When a pause menu
# arrives, move it to that menu or a game-state system.
func _capture_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _release_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _is_mouse_captured() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
