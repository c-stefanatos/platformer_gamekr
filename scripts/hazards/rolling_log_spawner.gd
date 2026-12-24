extends Node3D

const RollingLog = preload("res://scripts/hazards/rolling_log.gd")

@export var log_scene: PackedScene = preload("res://scenes/hazards/rolling_log.tscn")
@export_range(0.1, 60, 0.1, "or_greater", "suffix:s") var spawn_interval := 5.0
@export_range(0, 60, 0.1, "or_greater", "suffix:s") var initial_delay := 1.0
@export var enabled := true
@export_range(1, 32, 1, "or_greater") var max_active_logs := 1

## Horizontal distance from the spawn point at which the timer starts.
@export_range(1, 100, 1, "or_greater", "suffix:m") var activation_distance := 32.0
@export_range(0.1, 10, 0.1, "or_greater", "suffix:m") var safety_margin := 1.5

@export_group("Log")
@export var movement_mode: RollingLog.MovementMode = RollingLog.MovementMode.GRAVITY
@export_range(0.1, 25, 0.1, "suffix:m/s") var speed := 3.0
@export var direction: RollingLog.Direction = RollingLog.Direction.LEFT
@export_range(0.1, 3, 0.05, "suffix:m") var radius := 0.45
@export_range(0.1, 10, 0.1, "suffix:m") var depth := 3.0
@export_range(0.1, 100, 0.1, "or_greater", "suffix:m") var max_distance := 9.0
@export_range(1, 10, 1, "or_greater") var damage := 1
@export_range(0, 20, 0.1, "suffix:m/s") var knockback_strength := 5.0
@export var fall_limit := -10.0

var remaining: float
var active := 0


func _ready() -> void:
	remaining = initial_delay


func _physics_process(delta: float) -> void:
	if not enabled or not log_scene:
		return
	if not _player_nearby():
		remaining = initial_delay
		return
	remaining = maxf(remaining - delta, 0.0)
	if remaining > 0.0 or active >= max_active_logs or not _offscreen():
		return
	remaining = spawn_interval

	var instance := log_scene.instantiate()
	if not instance is RollingLog:
		instance.free()
		enabled = false
		push_error("Log scene must have a RollingLog root.")
		return
	var rolling_log := instance as RollingLog
	rolling_log.movement_mode = movement_mode
	rolling_log.speed = speed
	rolling_log.direction = direction
	rolling_log.radius = radius
	rolling_log.depth = depth
	rolling_log.max_distance = max_distance
	rolling_log.damage = damage
	rolling_log.knockback_strength = knockback_strength
	rolling_log.fall_limit = fall_limit
	# Scene reload frees the entire spawner branch, including logs in flight.
	active += 1
	rolling_log.tree_exited.connect(_on_log_removed, CONNECT_ONE_SHOT)
	add_child(rolling_log)


func _on_log_removed() -> void:
	active -= 1


func _player_nearby() -> bool:
	for player in get_tree().get_nodes_in_group("players"):
		var ahead: float = (player.global_position.x - global_position.x) * direction
		if ahead >= 0.0 and ahead <= activation_distance:
			return true
	return false


func _offscreen() -> bool:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return false
	var view := get_viewport().get_visible_rect()
	var bounds := RollingLog.screen_bounds(camera, global_position, radius + safety_margin, depth)
	# Only spawn beyond the incoming side, never behind the player.
	if direction == RollingLog.Direction.LEFT:
		return bounds.position.x > view.end.x
	return bounds.end.x < view.position.x
