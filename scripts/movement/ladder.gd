@tool
extends Area3D

## Align the ladder top with the walking surface of a ledge on either side.
const EXIT_REACH := 2.25

@export_range(0.5, 20, 0.05, "or_greater", "suffix:m") var ladder_height := 3.0:
	set(value):
		ladder_height = value
		_refresh()
@export_range(0.4, 3, 0.05, "or_greater", "suffix:m") var ladder_width := 1.1:
	set(value):
		ladder_width = value
		_refresh()
@export_range(0.1, 10, 0.1, "or_greater", "suffix:m/s") var climb_speed := 3.0
@export_range(0.15, 1, 0.05, "or_greater", "suffix:m") var rung_spacing := 0.4:
	set(value):
		rung_spacing = value
		_refresh()


func _ready() -> void:
	_build()


func _refresh() -> void:
	if is_node_ready():
		_build()


func _build() -> void:
	var half := ladder_width * 0.5
	$LeftRail.position = Vector3(-half, ladder_height * 0.5, -0.25)
	$RightRail.position = Vector3(half, ladder_height * 0.5, -0.25)
	$LeftRail.scale.y = ladder_height
	$RightRail.scale.y = ladder_height

	var rungs := MultiMesh.new()
	rungs.transform_format = MultiMesh.TRANSFORM_3D
	var step := BoxMesh.new()
	step.size = Vector3(ladder_width, 0.09, 0.12)
	rungs.mesh = step
	rungs.instance_count = maxi(1, floori(ladder_height / rung_spacing))
	var first := (ladder_height - (rungs.instance_count - 1) * rung_spacing) * 0.5
	for index in rungs.instance_count:
		var center := Vector3(0, first + index * rung_spacing, -0.25)
		rungs.set_instance_transform(index, Transform3D(Basis.IDENTITY, center))
	$Rungs.multimesh = rungs

	# Include the standing player on the landing as well as the vertical shaft.
	var reach := maxf(EXIT_REACH, half + 0.2)
	$CollisionShape3D.position = Vector3(0, (ladder_height + 1.0) * 0.5, 0)
	$CollisionShape3D.shape.size = Vector3(2.0 * reach, ladder_height + 1.0, 1.2)


func can_enter(feet: Vector3, vertical: float) -> bool:
	var offset := feet - global_position
	if offset.y < -0.05 or offset.y > ladder_height + 0.05:
		return false
	if vertical < 0 and offset.y >= ladder_height - 0.01:
		return absf(offset.x) <= EXIT_REACH
	if absf(offset.x) > ladder_width * 0.5 + 0.2:
		return false
	return offset.y < ladder_height - 0.01 if vertical > 0 else offset.y > 0.01


func find_landing(player: CharacterBody3D, radius: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var top := global_position + Vector3.UP * ladder_height
	top.z = player.global_position.z
	var start := top + Vector3.DOWN * 0.05
	var ray := PhysicsRayQueryParameters3D.create(start, start, player.collision_mask, [player.get_rid()])
	for side in [Vector3.RIGHT, Vector3.LEFT]:
		# Find the lip just below the top, then verify floor under the capsule.
		ray.from = start
		ray.to = start + side * EXIT_REACH
		var edge := space.intersect_ray(ray)
		if edge.is_empty():
			continue
		var landing: Vector3 = edge.position + side * (radius + 0.05)
		if absf(landing.x - top.x) > EXIT_REACH:
			continue
		ray.from = landing + Vector3.UP * 0.1
		ray.to = landing
		var floor_hit := space.intersect_ray(ray)
		if floor_hit.is_empty() or floor_hit.normal.y < 0.99:
			continue
		if absf(floor_hit.position.y - top.y) > 0.01:
			continue
		var target := player.global_position
		target.x = landing.x
		if not player.test_move(player.global_transform, target - player.global_position):
			return target
	return Vector3.INF
