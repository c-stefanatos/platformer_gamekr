extends Camera3D

@export var target: Node3D
@export var follow_speed: float = 5.0
@export var dead_zone_half_width: float = 3.0


func _ready() -> void:
	if not _has_valid_target():
		return

	global_position.x = target.global_position.x
	if target.has_signal("respawned"):
		target.connect("respawned", _on_target_respawned)


func _process(delta: float) -> void:
	if not _has_valid_target():
		return

	var target_x := target.global_position.x
	var horizontal_offset := target_x - global_position.x
	var desired_x := global_position.x

	if abs(horizontal_offset) > dead_zone_half_width:
		desired_x = target_x - sign(horizontal_offset) * dead_zone_half_width

	var interpolation_weight := 1.0 - exp(-follow_speed * delta)
	global_position.x = lerp(global_position.x, desired_x, interpolation_weight)


func _has_valid_target() -> bool:
	return target != null and is_instance_valid(target)


func _on_target_respawned() -> void:
	if not _has_valid_target():
		return

	# Snap only horizontally after respawning; preserve the camera's fixed height and depth.
	global_position.x = target.global_position.x
