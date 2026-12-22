extends CharacterBody3D

signal respawned

@export var movement_speed: float = 5.0
@export var jump_velocity: float = 6.0
@export var fall_limit: float = -10.0
@export var auto_jump_enabled: bool = true
@export var jump_buffer_time: float = 0.15
@export var coyote_time: float = 0.12
@export var fall_gravity_multiplier: float = 1.5
@export var jump_cut_multiplier: float = 0.5

var initial_z: float
var spawn_position: Vector3
var jump_buffer_timer: float = 0.0
var coyote_timer: float = 0.0


func _ready() -> void:
	spawn_position = global_position
	initial_z = global_position.z


func _physics_process(delta: float) -> void:
	var direction := Input.get_axis("move_left", "move_right")
	velocity.x = direction * movement_speed
	velocity.z = 0.0

	var on_floor := is_on_floor()
	if on_floor:
		coyote_timer = coyote_time
	else:
		coyote_timer = max(coyote_timer - delta, 0.0)

	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = jump_buffer_time
	else:
		jump_buffer_timer = max(jump_buffer_timer - delta, 0.0)

	var jump_requested := jump_buffer_timer > 0.0 and coyote_timer > 0.0
	if auto_jump_enabled and Input.is_action_pressed("jump") and on_floor:
		jump_requested = true

	if jump_requested:
		velocity.y = jump_velocity
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
	else:
		var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
		if not on_floor:
			if velocity.y < 0.0:
				gravity *= fall_gravity_multiplier
			velocity.y -= gravity * delta
		else:
			velocity.y = 0.0

	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= jump_cut_multiplier

	global_position.z = initial_z
	move_and_slide()
	global_position.z = initial_z

	if global_position.y < fall_limit:
		respawn()


func respawn() -> void:
	global_position = spawn_position
	velocity = Vector3.ZERO
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	respawned.emit()
