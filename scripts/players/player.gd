extends CharacterBody3D

signal respawned

const BouncePlatform = preload("res://scripts/platforms/bounce_platform.gd")
const FallingPlatform = preload("res://scripts/platforms/falling_platform.gd")
const SwingingVine = preload("res://scripts/movement/swinging_vine.gd")
const EXIT_BRAKE_TIME := 0.36
const Ladder = preload("res://scripts/movement/ladder.gd")

enum InputProfile { SINGLE_PLAYER, PLAYER_1, PLAYER_2 }

@export var input_profile := InputProfile.SINGLE_PLAYER
@export var movement_speed: float = 5.0
@export var jump_velocity: float = 6.0
@export var fall_limit: float = -10.0
@export var auto_jump_enabled: bool = true
@export var jump_buffer_time: float = 0.15
@export var coyote_time: float = 0.12
@export var fall_gravity_multiplier: float = 1.5
@export var jump_cut_multiplier: float = 0.5
## Briefly ignore inward movement held through a hazard's targeted knockback.
@export_range(0.0, 2.0, 0.05, "suffix:s") var post_knockback_input_duration := 0.5

var initial_z: float
var spawn_position: Vector3
var jump_buffer_timer: float = 0.0
var coyote_timer: float = 0.0
var bounce_ascending := false
var floor_probe := KinematicCollision3D.new()
var vine: SwingingVine
var vine_cooldown := 0.0
var vine_jump_armed := false
var vine_flight := false
var grip_fraction := 1.0
var grip_offset := Vector3.ZERO
var grab_elapsed := 0.0
var grab_displacement := Vector3.ZERO
var grab_relative_velocity := Vector3.ZERO
var ladder: Ladder
var ladder_exit := Vector3.INF
var ladder_cooldown := 0.0
var suppress_auto_jump := false
@onready var foot_offset: float = $CollisionShape3D.shape.height * 0.5
var surface_query := PhysicsPointQueryParameters3D.new()
var jump_speed_multiplier := 1.0
var knockback_active := false
# Only hazards with a validated exit request distance-based steering lock.
var knockback_target_x := INF
var exit_velocity_x := 0.0
var exit_time_left := 0.0
var recovering_steering := false
var control_lock_remaining := 0.0
var blocked_until_release: Array[String] = []
var held_inward: Array[String] = []
var inward_time_left := 0.0


func _ready() -> void:
	_block_held_inputs()
	$DamageComponent.knockback_requested.connect(_apply_knockback)
	spawn_position = global_position
	initial_z = global_position.z
	surface_query.collide_with_areas = true
	surface_query.collide_with_bodies = false


func _surface_multipliers() -> Vector2:
	# Only sample grounded feet. Airborne movement uses the takeoff speed factor.
	surface_query.position = global_position - Vector3.UP * foot_offset
	var factors := Vector2.ONE
	for hit in get_world_3d().direct_space_state.intersect_point(surface_query):
		if hit.collider.has_method("surface_multipliers"):
			var surface: Vector2 = hit.collider.surface_multipliers()
			factors = factors.min(surface)
	return factors


func _block_held_inputs() -> void:
	blocked_until_release.clear()
	for prefix in ["p1_", "p2_"]:
		for action in ["move_left", "move_right", "move_up", "move_down"]:
			var binding: String = prefix + action
			if Input.is_action_pressed(binding):
				blocked_until_release.append(binding)


func _available(binding: String) -> bool:
	if binding in blocked_until_release or binding in held_inward:
		return false
	if binding.begins_with("p1_"):
		return input_profile != InputProfile.PLAYER_2
	return input_profile != InputProfile.PLAYER_1


func _strength(action: String) -> float:
	var strength := 0.0
	if _available("p1_" + action):
		strength = Input.get_action_strength("p1_" + action)
	if _available("p2_" + action):
		strength = maxf(strength, Input.get_action_strength("p2_" + action))
	return strength


func _just_pressed(action: String) -> bool:
	return (
		(_available("p1_" + action) and Input.is_action_just_pressed("p1_" + action))
		or (_available("p2_" + action) and Input.is_action_just_pressed("p2_" + action))
	)


func _up_released() -> bool:
	# In single player, releasing one key while holding the other keeps the jump going.
	return _strength("move_up") == 0.0 and (
		(_available("p1_move_up") and Input.is_action_just_released("p1_move_up"))
		or (_available("p2_move_up") and Input.is_action_just_released("p2_move_up"))
	)


func _apply_knockback(impulse: Vector2, lock_duration: float) -> void:
	knockback_target_x = INF
	held_inward.clear()
	ladder = null
	ladder_exit = Vector3.INF
	ladder_cooldown = maxf(ladder_cooldown, lock_duration)
	if is_instance_valid(vine):
		vine_cooldown = vine.regrab_cooldown
	vine = null
	vine_flight = false
	vine_cooldown = maxf(vine_cooldown, lock_duration)
	bounce_ascending = false
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	jump_speed_multiplier = 1.0
	control_lock_remaining = lock_duration
	knockback_active = true
	recovering_steering = true
	velocity = Vector3(impulse.x, impulse.y, 0.0)


# Called after the damage signal supplies the launch impulse.
func begin_knockback_exit(target_x: float) -> void:
	knockback_target_x = target_x
	exit_velocity_x = velocity.x
	# Only keys held continuously from impact qualify for the short restriction.
	var inward := "move_left" if exit_velocity_x > 0.0 else "move_right"
	for prefix in ["p1_", "p2_"]:
		var binding: String = prefix + inward
		if _available(binding) and Input.is_action_pressed(binding):
			held_inward.append(binding)
	# Constant speed followed by a linear brake adds half the braking time.
	var travel_time := absf(target_x - global_position.x) / maxf(absf(exit_velocity_x), 0.01)
	exit_time_left = clampf(travel_time + EXIT_BRAKE_TIME * 0.5 + 0.25, 0.5, 2.0)


func _exit_speed(delta: float) -> float:
	var distance := absf(knockback_target_x - global_position.x)
	# Brake from the launch speed so slide contacts cannot compound the slowdown.
	var speed := absf(exit_velocity_x)
	var braking_speed := sqrt(2.0 * (speed / EXIT_BRAKE_TIME) * distance)
	return signf(exit_velocity_x) * minf(minf(speed, braking_speed), distance / delta)


func _check_knockback_exit(delta: float) -> void:
	exit_time_left -= delta
	var side := signf(exit_velocity_x)
	var reached := (knockback_target_x - global_position.x) * side <= 0.0001
	if not reached and not is_on_wall() and exit_time_left > 0.0:
		return

	inward_time_left = post_knockback_input_duration if reached else 0.0
	if inward_time_left <= 0.0:
		held_inward.clear()
	knockback_target_x = INF
	control_lock_remaining = 0.0
	recovering_steering = false


func _remove_released(bindings: Array[String]) -> void:
	for i in range(bindings.size() - 1, -1, -1):
		var binding := bindings[i]
		if not Input.is_action_pressed(binding) or Input.is_action_just_released(binding):
			bindings.remove_at(i)


func _physics_process(delta: float) -> void:
	_remove_released(blocked_until_release)
	_remove_released(held_inward)
	ladder_cooldown = maxf(0.0, ladder_cooldown - delta)
	if _strength("move_up") == 0.0:
		suppress_auto_jump = false
	vine_cooldown = maxf(0.0, vine_cooldown - delta)
	if is_instance_valid(vine):
		_ride_vine(delta)
		return

	var direction := _strength("move_right") - _strength("move_left")
	var exiting := is_finite(knockback_target_x)
	if not exiting and not held_inward.is_empty():
		inward_time_left -= delta
		if inward_time_left <= 0.000001:
			held_inward.clear()
	var locked := exiting or control_lock_remaining > 0.0
	control_lock_remaining = maxf(0.0, control_lock_remaining - delta)
	if is_zero_approx(control_lock_remaining):
		control_lock_remaining = 0.0
	if not locked and _handle_ladder(delta, direction):
		return

	# Floor contact from the previous tick must not cancel an upward impulse.
	var on_floor := is_on_floor() and not bounce_ascending and not knockback_active
	var factors := _surface_multipliers() if on_floor else Vector2(jump_speed_multiplier, 1.0)
	var target_speed := direction * movement_speed * factors.x
	if exiting:
		velocity.x = _exit_speed(delta)
	elif recovering_steering:
		if not locked:
			velocity.x = move_toward(velocity.x, target_speed, 20.0 * delta)
			recovering_steering = not is_equal_approx(velocity.x, target_speed)
	elif not vine_flight:
		velocity.x = target_speed
	elif direction != 0.0:
		velocity.x = move_toward(velocity.x, direction * movement_speed, 20.0 * delta)
	velocity.z = 0.0

	if on_floor:
		coyote_timer = coyote_time
	else:
		coyote_timer = max(coyote_timer - delta, 0.0)

	if not locked and _just_pressed("move_up"):
		jump_buffer_timer = jump_buffer_time
	else:
		jump_buffer_timer = max(jump_buffer_timer - delta, 0.0)

	var jump_requested := jump_buffer_timer > 0.0 and coyote_timer > 0.0
	var can_auto_jump := auto_jump_enabled and not suppress_auto_jump and not locked
	if can_auto_jump and on_floor and _strength("move_up") > 0.0:
		jump_requested = true

	if jump_requested:
		jump_speed_multiplier = factors.x
		velocity.y = jump_velocity * factors.y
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

	var normal_jump := not knockback_active and not vine_flight and not bounce_ascending
	if normal_jump and velocity.y > 0.0 and _up_released():
		velocity.y *= jump_cut_multiplier

	var falling := velocity.y < 0.0
	var leave_mode := platform_on_leave
	if knockback_active:
		platform_on_leave = PLATFORM_ON_LEAVE_DO_NOTHING
	# A descending platform can otherwise cancel the entire jump impulse.
	if jump_requested and on_floor and get_platform_velocity().y < 0.0:
		var reach := absf(get_platform_velocity().y) * delta + 0.01
		if test_move(global_transform, Vector3.DOWN * reach, floor_probe):
			if floor_probe.get_collider() is FallingPlatform:
				platform_on_leave = PLATFORM_ON_LEAVE_ADD_UPWARD_VELOCITY
	global_position.z = initial_z
	move_and_slide()
	platform_on_leave = leave_mode
	if exiting:
		_check_knockback_exit(delta)
	global_position.z = initial_z

	if velocity.y <= 0.0:
		bounce_ascending = false
	if is_on_floor() and not bounce_ascending:
		knockback_active = false
		jump_speed_multiplier = 1.0
		vine_flight = false
		_try_bounce(falling)


func can_record_safe_ground() -> bool:
	return (
		is_on_floor() and not is_instance_valid(ladder) and not is_instance_valid(vine)
		and not bounce_ascending and not vine_flight and not knockback_active
		and not recovering_steering and control_lock_remaining <= 0.0
	)


func _handle_ladder(delta: float, direction: float) -> bool:
	var vertical := _strength("move_up") - _strength("move_down")
	var feet := global_position - Vector3.UP * foot_offset
	if is_instance_valid(ladder) and ladder_exit.is_finite():
		# Finish stepping off even if Up was released at the last rung.
		var motion := global_position.move_toward(ladder_exit, movement_speed * delta) - global_position
		if move_and_collide(motion):
			ladder_exit = Vector3.INF
		elif global_position.is_equal_approx(ladder_exit):
			ladder_exit = Vector3.INF
			ladder = null
			suppress_auto_jump = _strength("move_up") > 0.0
			apply_floor_snap()
		return true
	if not is_instance_valid(ladder):
		ladder_exit = Vector3.INF
		if ladder_cooldown > 0.0 or vertical == 0.0 or bounce_ascending:
			return false
		if not _just_pressed("move_up" if vertical > 0 else "move_down"):
			return false
		for node in get_tree().get_nodes_in_group("ladders"):
			var candidate := node as Ladder
			if candidate and candidate.overlaps_body(self) and candidate.can_enter(feet, vertical):
				ladder = candidate
				jump_speed_multiplier = 1.0
				break
		if not ladder:
			return false
		knockback_active = false
		recovering_steering = false
		vine_flight = false
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
	elif direction != 0.0 and _just_pressed("move_up"):
		ladder = null
		ladder_cooldown = 0.3
		velocity = Vector3(direction * movement_speed, jump_velocity, 0)
		move_and_slide()
		global_position.z = initial_z
		return true

	velocity = Vector3.ZERO
	if vertical == 0.0:
		return true

	var bottom := ladder.global_position
	var top := bottom.y + ladder.ladder_height
	var step := ladder.climb_speed * delta
	feet.x = move_toward(feet.x, bottom.x, movement_speed * delta)
	if is_equal_approx(feet.x, bottom.x):
		feet.y = clampf(feet.y + vertical * step, bottom.y, top)
		if is_equal_approx(feet.y, bottom.y) and vertical < 0:
			ladder = null
	global_position = Vector3(feet.x, feet.y + foot_offset, initial_z)
	if vertical > 0 and is_equal_approx(feet.y, top):
		ladder_exit = ladder.find_landing(self, $CollisionShape3D.shape.radius)
	return true


func try_grab_vine(candidate: SwingingVine) -> void:
	if is_finite(knockback_target_x):
		return
	if is_instance_valid(ladder) or is_instance_valid(vine) or is_on_floor() or vine_cooldown > 0.0:
		return
	vine = candidate
	knockback_active = false
	recovering_steering = false
	jump_speed_multiplier = 1.0
	grab_elapsed = 0.0
	grip_fraction = vine.grip_fraction(global_position)
	var separation := global_position - vine.grip_position(grip_fraction)
	separation.z = 0.0
	# Keep the grip within the capsule without dragging its center across the stem.
	grip_offset = separation.limit_length(0.35)
	grab_displacement = separation - grip_offset
	grab_relative_velocity = velocity - vine.tip_velocity * grip_fraction
	vine_jump_armed = _strength("move_up") == 0.0
	vine_flight = false
	bounce_ascending = false
	jump_buffer_timer = 0.0
	coyote_timer = 0.0


func _ride_vine(delta: float) -> void:
	var target := vine.grip_position(grip_fraction) + grip_offset
	var duration := vine.grab_transition_duration
	if grab_elapsed < duration:
		grab_elapsed = minf(grab_elapsed + delta, duration)
		var t := grab_elapsed / duration
		# Cubic Hermite in the moving grip's frame. Both offset and relative
		# velocity reach zero at the end, with no trailing follow error.
		var tangent := (grab_relative_velocity * duration).limit_length(1.5)
		target += (1.0 - t) * (1.0 - t) * ((1.0 + 2.0 * t) * grab_displacement + t * tangent)
	target.z = initial_z
	velocity = (target - global_position) / delta
	global_position = target
	var jump_off := vine_jump_armed and _just_pressed("move_up")
	if _strength("move_up") == 0.0:
		vine_jump_armed = true
	var drop := _just_pressed("move_down")
	if not drop and not jump_off:
		return
	velocity = vine.tip_velocity * vine.momentum_multiplier
	if not drop:
		velocity.y += vine.release_jump_strength
	vine_cooldown = vine.regrab_cooldown
	vine_flight = true
	vine = null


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


func respawn(destination: Vector3 = spawn_position) -> void:
	_block_held_inputs()
	held_inward.clear()
	knockback_target_x = INF
	knockback_active = false
	recovering_steering = false
	control_lock_remaining = 0.0
	ladder_exit = Vector3.INF
	jump_speed_multiplier = 1.0
	ladder = null
	ladder_cooldown = 0.0
	suppress_auto_jump = false
	vine = null
	vine_flight = false
	vine_jump_armed = false
	grab_elapsed = 0.0
	grab_displacement = Vector3.ZERO
	grab_relative_velocity = Vector3.ZERO
	grip_offset = Vector3.ZERO
	grip_fraction = 1.0
	vine_cooldown = 0.0
	bounce_ascending = false
	destination.z = initial_z
	global_position = destination
	# Flush cached platform velocity before it can move us at the new location.
	if is_on_floor():
		velocity = Vector3.ZERO
		move_and_slide()
		global_position = destination
	velocity = Vector3.ZERO
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	reset_physics_interpolation()
	respawned.emit()
