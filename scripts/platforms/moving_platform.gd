extends AnimatableBody3D

## Displacement from the starting position in the parent's XY plane.
@export var movement_offset := Vector2(-4.0, 0.0)
@export_range(0.0, 10.0, 0.1, "or_greater", "suffix:m/s") var movement_speed := 2.0
@export_range(0.0, 10.0, 0.05, "or_greater", "suffix:s") var endpoint_wait_time := 1.0

@onready var start_position := position
var moving_outward := true
var wait_remaining := 0.0


func _physics_process(delta: float) -> void:
	if movement_speed <= 0.0 or movement_offset == Vector2.ZERO:
		return

	if wait_remaining > 0.0:
		wait_remaining = maxf(0.0, wait_remaining - delta)
		return

	var target := start_position
	if moving_outward:
		target += Vector3(movement_offset.x, movement_offset.y, 0.0)

	# Physics synchronization can defer the visible position change.
	var next_position := position.move_toward(target, movement_speed * delta)
	position = next_position
	if next_position == target:
		moving_outward = not moving_outward
		wait_remaining = endpoint_wait_time
