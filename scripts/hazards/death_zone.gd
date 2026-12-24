@tool
extends Area3D

@export var zone_size := Vector3(6, 2, 6):
	set(value):
		zone_size = value.max(Vector3.ONE * 0.01)
		if is_node_ready():
			$CollisionShape3D.shape.size = zone_size


func _ready() -> void:
	$CollisionShape3D.shape.size = zone_size
	if not Engine.is_editor_hint():
		body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("players"):
		var respawn := body.get_node_or_null("RespawnComponent")
		if respawn:
			respawn.request_respawn()
