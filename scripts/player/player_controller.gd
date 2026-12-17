class_name PlayerController
extends CharacterBody3D
## First-person player body. simulate() is the only code that moves the player.
##
## Hierarchy (res://scenes/player/player.tscn):
##   Player (CharacterBody3D)   this script; yaw turns the whole body
##     CollisionShape3D
##     Head (Node3D)            pitch turns only the head
##       Camera3D
##     PlayerInput (Node)       this computer's keyboard and mouse
##
## Control modes:
##   LOCAL   input comes from the PlayerInput child, and this player's camera is used.
##   REMOTE  input comes from set_input_state() (tests now; the network and
##           scripted dummies later). The keyboard, mouse and view are left alone.
## Because the body only turns around Y, movement always stays level.
## Players are created and placed by PlayerSpawner, never by hand.
## Gameplay rules (tagging, prisoners, bases) belong in separate systems.

## A jump started this physics step.
signal jumped
## The player touched the floor after being in the air.
signal landed
## Sprinting started or stopped.
signal sprint_changed(sprinting: bool)

enum ControlMode { LOCAL, REMOTE }

const DEFAULT_MOVEMENT: MovementConfig = preload("res://resources/player/default_movement.tres")

## Movement rules, shared by every player. Tune them in the resource file.
@export var movement: MovementConfig
## Who controls this player. Applied when the player enters the scene tree;
## change it later with setup_local() or setup_remote().
@export var control_mode: ControlMode = ControlMode.LOCAL

## Identity, set by PlayerSpawner before the player enters the scene tree.
## Movement never reads these; gameplay systems (teams, tagging) will.
var player_id: int = 0
var team: Teams.Id = Teams.Id.NONE

var _remote_input := PlayerInputState.new()
var _was_on_floor: bool = true
var _sprinting: bool = false

@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera3D
@onready var _input: PlayerInput = $PlayerInput


func _ready() -> void:
	if movement == null:
		movement = DEFAULT_MOVEMENT
	_input.max_pitch_degrees = movement.max_pitch_degrees
	_input.look_changed.connect(_apply_look)
	if control_mode == ControlMode.LOCAL:
		setup_local()
	else:
		setup_remote()


## Makes this the player controlled by this computer: keyboard, mouse and camera.
func setup_local() -> void:
	control_mode = ControlMode.LOCAL
	_input.sync_look(rotation.y, _head.rotation.x)
	_input.set_active(true)
	_camera.make_current()


## Makes this a player controlled from elsewhere. It ignores the keyboard and
## mouse and never uses its own camera.
func setup_remote() -> void:
	control_mode = ControlMode.REMOTE
	_input.set_active(false)
	_camera.current = false
	_remote_input = PlayerInputState.new()
	_remote_input.yaw = rotation.y
	_remote_input.pitch = _head.rotation.x


func is_local() -> bool:
	return control_mode == ControlMode.LOCAL


## Sets the input a REMOTE player uses from the next physics step on. A jump
## request is used once. LOCAL players ignore it and read PlayerInput.
func set_input_state(state: PlayerInputState) -> void:
	_remote_input = state.copy()


## Speed across the ground, ignoring vertical speed.
func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## True while sprint is requested and the player is trying to move.
func is_sprinting() -> bool:
	return _sprinting


## Places the player at a transform. Position and facing (yaw) come from it;
## the head is levelled, velocity and pending input are cleared, and the
## stored look angles are updated so the view does not turn back.
func reset_to(target: Transform3D) -> void:
	var yaw := target.basis.orthonormalized().get_euler().y
	global_position = target.origin
	velocity = Vector3.ZERO
	_apply_look(yaw, 0.0)
	_input.sync_look(yaw, 0.0)
	_remote_input = PlayerInputState.new()
	_remote_input.yaw = yaw
	_was_on_floor = true
	_set_sprinting(false)
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if control_mode == ControlMode.LOCAL:
		simulate(_input.sample(), delta)
	else:
		simulate(_remote_input, delta)
		_remote_input.jump = false


## Advances the player by one physics step from the given input. This is the
## only code that moves the player, so a server can later run it unchanged.
## Call it once per physics step with the physics delta: move_and_slide()
## always uses the engine's physics step.
func simulate(input: PlayerInputState, delta: float) -> void:
	_apply_look(input.yaw, input.pitch)
	_apply_gravity(delta)
	var jumped_now := _try_jump(input)
	_apply_horizontal_movement(input, delta)
	move_and_slide()
	_update_movement_state(input, jumped_now)


func _apply_look(yaw: float, pitch: float) -> void:
	var max_pitch := deg_to_rad(movement.max_pitch_degrees)
	rotation.y = yaw
	_head.rotation.x = clampf(pitch, -max_pitch, max_pitch)


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta


func _try_jump(input: PlayerInputState) -> bool:
	if input.jump and is_on_floor():
		velocity.y = movement.jump_velocity
		return true
	return false


func _apply_horizontal_movement(input: PlayerInputState, delta: float) -> void:
	# The body only ever rotates around Y, so its basis keeps this direction level.
	var direction := transform.basis * Vector3(input.move.x, 0.0, input.move.y)

	var target_speed: float = movement.sprint_speed if input.sprint else movement.walk_speed
	var target_velocity := direction * target_speed

	var rate: float = movement.deceleration if input.move.is_zero_approx() else movement.acceleration
	if not is_on_floor():
		rate *= movement.air_control

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(target_velocity, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _update_movement_state(input: PlayerInputState, jumped_now: bool) -> void:
	if jumped_now:
		jumped.emit()
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		landed.emit()
	_was_on_floor = on_floor
	_set_sprinting(input.sprint and not input.move.is_zero_approx())


func _set_sprinting(sprinting: bool) -> void:
	if sprinting != _sprinting:
		_sprinting = sprinting
		sprint_changed.emit(sprinting)
