extends Node3D

@onready var player := $Player
@onready var spawns: Array[Marker3D] = [
	$StartArea/Spawn,
	$MovingPlatforms/Spawn,
	$VerticalMovement/Spawn,
	$UnstablePlatforms/Spawn,
	$ForestTraversal/Spawn,
	$MudCrossing/Spawn,
	$EndArea/Spawn,
]


func _ready() -> void:
	set_process_unhandled_key_input(OS.is_debug_build())


func _unhandled_key_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not event is InputEventKey:
		return
	if not event.pressed or event.echo or event.is_command_or_control_pressed():
		return
	var index: int = event.keycode - KEY_1
	if index < 0 or index >= spawns.size():
		return

	var destination := spawns[index].global_position
	destination.z = player.initial_z
	# Refresh cached floor contact in the clearance above the marker. Otherwise
	# move_and_slide applies one last tick of the old platform's motion.
	if player.is_on_floor():
		player.global_position = destination
		player.velocity = Vector3.ZERO
		player.move_and_slide()
	player.spawn_position = destination
	# The player's reset also signals the camera to snap to the new X position.
	player.respawn()
	player.reset_physics_interpolation()
	$Camera3D.reset_physics_interpolation()
	get_viewport().set_input_as_handled()
