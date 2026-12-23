@tool
extends AnimatableBody3D

enum State { READY, WAITING, FALLING, HIDDEN }

@export_range(0, 30, 0.05, "or_greater", "suffix:s") var fall_delay := 0.5
@export_range(0.1, 50, 0.1, "or_greater", "suffix:m/s²") var fall_acceleration := 6.0
@export_range(0.1, 50, 0.1, "or_greater", "suffix:m/s") var max_fall_speed := 8.0
@export_range(0.1, 50, 0.1, "or_greater", "suffix:m") var fall_distance := 10.0
@export_range(0, 30, 0.05, "or_greater", "suffix:s") var respawn_delay := 3.0
@export var auto_respawn := true
@export var platform_size := Vector3(3, 0.5, 4):
	set(value):
		platform_size = value.max(Vector3.ONE * 0.01)
		if is_node_ready():
			_update_size()

var state := State.READY
var remaining := 0.0
var speed := 0.0
var distance := 0.0
var floor_hit := KinematicCollision3D.new()

@onready var start_position := global_position
@onready var collider: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	_update_size()
	set_physics_process(not Engine.is_editor_hint())


func _update_size() -> void:
	($MeshInstance3D.mesh as BoxMesh).size = platform_size
	(collider.shape as BoxShape3D).size = platform_size


func _physics_process(delta: float) -> void:
	match state:
		State.READY:
			if _supports_player():
				remaining = fall_delay
				state = State.WAITING
		State.WAITING:
			remaining -= delta
			if remaining <= 0.0:
				state = State.FALLING
		State.FALLING:
			speed = minf(speed + fall_acceleration * delta, max_fall_speed)
			distance = minf(distance + speed * delta, fall_distance)
			global_position = start_position + Vector3.DOWN * distance
			if distance >= fall_distance:
				hide()
				collider.disabled = true
				remaining = respawn_delay
				state = State.HIDDEN
		State.HIDDEN:
			if not auto_respawn:
				return
			remaining -= delta
			# Return while non-solid so the reset cannot carry or launch a rider.
			if distance > 0.0:
				global_position = start_position
				distance = 0.0
				speed = 0.0
				return
			if remaining <= 0.0 and not _occupied():
				collider.disabled = false
				show()
				state = State.READY


func _supports_player() -> bool:
	for node in get_tree().get_nodes_in_group("players"):
		var player := node as CharacterBody3D
		if not player or not player.is_on_floor():
			continue
		if player.test_move(player.global_transform, Vector3.DOWN * 0.01, floor_hit):
			if floor_hit.get_collider() == self and floor_hit.get_normal().dot(Vector3.UP) > 0.99:
				return true
	return false


func _occupied() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collider.shape
	query.transform = collider.global_transform
	query.exclude = [get_rid()]
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		if hit.collider is CharacterBody3D:
			return true
	return false
