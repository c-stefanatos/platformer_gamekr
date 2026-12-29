@tool
extends "res://scripts/collectibles/floating_pickup.gd"

const LivesComponent = preload("res://scripts/components/lives_component.gd")

@export_range(1, 5, 1, "or_greater") var amount := 1
@export_range(0.1, 3, 0.05, "or_greater", "suffix:m") var heart_size := 0.8:
	set(size):
		heart_size = size
		_refresh()


func _refresh() -> void:
	if is_node_ready():
		visual.scale = Vector3.ONE * heart_size
		$Pickup.shape.radius = heart_size * 0.5


func _grant(body: Node3D) -> bool:
	var lives := body.get_node_or_null("LivesComponent") as LivesComponent
	if lives == null:
		return false

	var starting_count := lives.current_lives
	for _heart in range(amount):
		var before := lives.current_lives
		lives.add_life()
		if lives.current_lives == before:
			break
	return lives.current_lives > starting_count
