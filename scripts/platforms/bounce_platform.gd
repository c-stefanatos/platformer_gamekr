@tool
extends StaticBody3D

## Upward launch speed in meters per second. The default player jumps at 6 m/s.
@export_range(6.1, 20.0, 0.1, "or_greater", "suffix:m/s") var bounce_strength := 8.0

## Width, height and depth. The origin stays on the supporting floor.
@export var pad_size := Vector3(1.6, 0.06, 1.6):
	set(value):
		pad_size = value.max(Vector3.ONE * 0.01)
		if is_node_ready():
			_update_geometry()


func _ready() -> void:
	_update_geometry()


func _update_geometry() -> void:
	var visual: MeshInstance3D = $MeshInstance3D
	var collider: CollisionShape3D = $CollisionShape3D
	(visual.mesh as BoxMesh).size = pad_size
	(collider.shape as BoxShape3D).size = pad_size
	visual.position.y = pad_size.y * 0.5
	collider.position.y = visual.position.y


func is_top_contact(normal: Vector3, max_angle: float = 0.01) -> bool:
	return normal.dot(global_basis.y.normalized()) >= cos(max_angle)
