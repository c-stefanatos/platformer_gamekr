@tool
extends Area3D

@export_range(0.0, 1.0, 0.05) var speed_multiplier := 0.5
@export_range(0.0, 1.0, 0.05) var jump_multiplier := 0.75
@export_color_no_alpha var mud_color := Color(0.42, 0.19, 0.075):
	set(value):
		mud_color = value
		if is_node_ready():
			_update_color()

## Width, thickness and depth. Place the origin on the solid floor.
@export var mud_size := Vector3(2.4, 0.08, 3.9):
	set(value):
		mud_size = value.max(Vector3.ONE * 0.01)
		if is_node_ready():
			_update_size()


func _ready() -> void:
	_update_size()
	_update_color()


func _update_color() -> void:
	($MeshInstance3D.mesh.material as StandardMaterial3D).albedo_color = mud_color


func _update_size() -> void:
	($MeshInstance3D.mesh as BoxMesh).size = mud_size
	$MeshInstance3D.position.y = mud_size.y * 0.5
	# Straddle the floor slightly to include feet resting at the physics margin.
	($CollisionShape3D.shape as BoxShape3D).size = mud_size + Vector3.UP * 0.04
	$CollisionShape3D.position.y = mud_size.y * 0.5


func surface_multipliers() -> Vector2:
	return Vector2(speed_multiplier, jump_multiplier)
