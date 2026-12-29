extends Node3D

const ScoreRules = preload("res://scripts/scoring/score_rules.gd")
@export var score_rules: ScoreRules = ScoreRules.new()
@onready var scores := get_node("/root/ScoreManager")

@export var ground_material: Material

@onready var crystal_world: String = $LungingPlant/ForestCrystal.world_id
@onready var player := $Player
var safe_debug: CanvasLayer
@onready var spawns: Array[Marker3D] = [
	$StartArea/Spawn,
	$MovingPlatforms/Spawn,
	$VerticalExploration/Spawn,
	$MudCrossing/Spawn,
	$SpikeSection/Spawn,
	$UnstablePlatforms/Spawn,
	$ForestCrossing/Spawn,
	$MixedChallenge/Spawn,
	$FinalArea/Spawn,
	$RollingLogs/Spawn,
	$FallingObjects/Spawn,
	$RetractableSpikes/Spawn,
	$SwingingHazards/Spawn,
	$CollapsingBridges/Spawn,
	$LungingPlant/Spawn,
	$VerticalExploration/UpperSpawn,
]


func _ready() -> void:
	scores.start_attempt("forest.test", score_rules)
	$Player/LivesComponent.life_lost.connect(scores.record_damage)
	tree_exiting.connect(scores.discard_attempt)
	for ground in get_tree().get_nodes_in_group("safe_ground"):
		if is_ancestor_of(ground) and ground.has_node("MeshInstance3D"):
			ground.get_node("MeshInstance3D").material_override = ground_material
	set_process_unhandled_key_input(OS.is_debug_build())
	if OS.is_debug_build():
		safe_debug = preload("res://scripts/testing/safe_position_debug.gd").new(player)
		add_child(safe_debug)


func _unhandled_key_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not event is InputEventKey:
		return
	if not event.pressed or event.echo or event.is_command_or_control_pressed():
		return
	match event.keycode:
		KEY_V:
			_simulate_completion()
		KEY_I:
			_teleport(15)
		KEY_P:
			_teleport(14)
		KEY_C:
			_teleport(13)
		KEY_Y:
			_teleport(12)
		KEY_T:
			_teleport(11)
		KEY_B:
			_teleport(10)
		KEY_G:
			_teleport(9)
		KEY_H:
			safe_debug.visible = not safe_debug.visible
		KEY_0:
			# Keep the original spike shortcut as an alias for section 5.
			_teleport(4)
		KEY_K:
			$Player/LivesComponent.lose_life()
		KEY_L:
			$Player/LivesComponent.add_life()
		KEY_R:
			$Player/LivesComponent.reset_lives()
		_:
			var index: int = event.keycode - KEY_1
			if event.keycode < KEY_1 or event.keycode > KEY_9:
				return
			_teleport(index)
	get_viewport().set_input_as_handled()


func _simulate_completion() -> void:
	if not scores.complete_attempt($Player/LivesComponent.eligible_hearts):
		return
	if not get_node("/root/CrystalManager").confirm_level_completion(crystal_world):
		print("No pending crystal to confirm (%s)." % crystal_world)
	print("Score breakdown ", scores.breakdown)
	print("Total %d | Stars %d/3 | Time %.2fs | Best %d" % [
		scores.current_score, scores.stars, scores.elapsed_time, scores.best_scores[scores.level_id]])


func _teleport(index: int) -> void:
	var destination := spawns[index].global_position
	destination.z = player.initial_z
	player.spawn_position = destination
	player.get_node("RespawnComponent").set_safe_spawn(destination)
	# The player's reset also signals the camera to snap to the new X position.
	player.respawn()
	$Camera3D.reset_physics_interpolation()
