@tool
extends StaticBody3D

enum State { READY, SHAKING, COLLAPSED }

@export_range(0, 30, 0.05, "or_greater", "suffix:s") var collapse_delay := 1.0
@export_range(0, 30, 0.05, "or_greater", "suffix:s") var respawn_delay := 3.0
@export var auto_respawn := true
@export_range(0, 0.5, 0.005, "or_greater", "suffix:m") var shake_intensity := 0.045
@export var platform_size := Vector3(3, 0.5, 4):
	set(value):
		platform_size = value.max(Vector3.ONE * 0.01)
		if is_node_ready():
			_update_size()

var state := State.READY
var remaining := 0.0
var floor_hit := KinematicCollision3D.new()

@onready var visual: MeshInstance3D = $MeshInstance3D
@onready var collider: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	_update_size()
	set_physics_process(not Engine.is_editor_hint())


func _update_size() -> void:
	(visual.mesh as BoxMesh).size = platform_size
	(collider.shape as BoxShape3D).size = platform_size


func _physics_process(delta: float) -> void:
	match state:
		State.READY:
			if not _supports_player():
				return
			state = State.SHAKING
			remaining = collapse_delay
		State.SHAKING:
			remaining -= delta
		State.COLLAPSED:
			remaining -= delta
			if auto_respawn and remaining <= 0.0 and not _occupied():
				collider.disabled = false
				show()
				state = State.READY
			return

	if remaining <= 0.0:
		visual.position.x = 0.0
		hide()
		collider.disabled = true
		state = State.COLLAPSED
		remaining = respawn_delay
	else:
		visual.position.x = shake_intensity * sin(remaining * TAU * 14.0)


func _supports_player() -> bool:
	for node in get_tree().get_nodes_in_group("players"):
		var player := node as CharacterBody3D
		if not player or not player.is_on_floor():
			continue
		# Stationary characters may have no slide collisions. Probe just below their feet.
		if player.test_move(player.global_transform, Vector3.DOWN * 0.01, floor_hit):
			if floor_hit.get_collider() == self and floor_hit.get_normal().dot(Vector3.UP) > 0.99:
				return true
	return false


func _occupied() -> bool:
	# Query the full solid volume even while the platform's collision is disabled.
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collider.shape
	query.transform = collider.global_transform
	query.exclude = [get_rid()]
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		if hit.collider is CharacterBody3D:
			return true
	return false
