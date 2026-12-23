extends CharacterBody3D

signal respawned

const BouncePlatform = preload("res://scripts/platforms/bounce_platform.gd")
const FallingPlatform = preload("res://scripts/platforms/falling_platform.gd")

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
var bounce_ascending := false
var floor_probe := KinematicCollision3D.new()


func _ready() -> void:
	spawn_position = global_position
	initial_z = global_position.z


func _physics_process(delta: float) -> void:
	var direction := Input.get_axis("move_left", "move_right")
	velocity.x = direction * movement_speed
	velocity.z = 0.0

	# The landing still counts as floor contact on the first tick of a bounce.
	var on_floor := is_on_floor() and not bounce_ascending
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

	if not bounce_ascending and Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= jump_cut_multiplier

	var falling := velocity.y < 0.0
	var leave_mode := platform_on_leave
	# A descending platform can otherwise cancel the entire jump impulse.
	if jump_requested and on_floor and get_platform_velocity().y < 0.0:
		var reach := absf(get_platform_velocity().y) * delta + 0.01
		if test_move(global_transform, Vector3.DOWN * reach, floor_probe):
			if floor_probe.get_collider() is FallingPlatform:
				platform_on_leave = PLATFORM_ON_LEAVE_ADD_UPWARD_VELOCITY
	global_position.z = initial_z
	move_and_slide()
	platform_on_leave = leave_mode
	global_position.z = initial_z

	if velocity.y <= 0.0:
		bounce_ascending = false
	if is_on_floor() and not bounce_ascending:
		_try_bounce(falling)

	if global_position.y < fall_limit:
		respawn()


func _try_bounce(falling: bool) -> void:
	if falling:
		# A capsule landing near the rim can have a tilted floor normal.
		for index in get_slide_collision_count():
			var contact := get_slide_collision(index)
			for hit in contact.get_collision_count():
				var platform := contact.get_collider(hit) as BouncePlatform
				if platform and platform.is_top_contact(contact.get_normal(hit), floor_max_angle):
					_launch_from(platform)
					return

	# Walking onto a low pad can produce no downward slide collision.
	if test_move(global_transform, -up_direction * 0.01, floor_probe):
		var pad := floor_probe.get_collider() as BouncePlatform
		if pad and pad.is_top_contact(floor_probe.get_normal()):
			_launch_from(pad)


func _launch_from(platform: BouncePlatform) -> void:
	velocity.y = platform.bounce_strength
	bounce_ascending = true
	jump_buffer_timer = 0.0
	coyote_timer = 0.0


func respawn() -> void:
	bounce_ascending = false
	global_position = spawn_position
	velocity = Vector3.ZERO
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	respawned.emit()
