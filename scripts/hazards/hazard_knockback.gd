@tool
extends RefCounted

const DamageComponent = preload("res://scripts/components/damage_component.gd")

var entry_sides: Dictionary[CharacterBody3D, float] = {}
var footprint: Area3D
var half_width: float


func _init(area: Area3D) -> void:
	footprint = area


# Remember the first approach across jumps and reversals. Dropping entries
# outside the lane also clears players removed between physics steps.
func track(width_from_center: float, center_side: float = -1.0) -> void:
	half_width = width_from_center
	var inside: Dictionary[CharacterBody3D, float] = {}
	for node in footprint.get_tree().get_nodes_in_group("players"):
		var player := node as CharacterBody3D
		if not player:
			continue
		var collider := player.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if not collider or not collider.shape is CapsuleShape3D:
			continue
		var offset: float = player.global_position.x - footprint.global_position.x
		if absf(offset) > half_width + collider.shape.radius:
			continue
		var side: float = entry_sides.get(player, signf(offset))
		inside[player] = center_side if is_zero_approx(side) else side
	entry_sides = inside


func hit_player(player: CharacterBody3D, damage: int, knockback_strength: float, safety_margin: float) -> void:
	if not entry_sides.has(player):
		return
	var side := entry_sides[player]
	var capsule := player.get_node("CollisionShape3D").shape as CapsuleShape3D
	var clearance := half_width + capsule.radius + safety_margin
	var target := player.get_node_or_null("DamageComponent") as DamageComponent
	if not target or target.remaining > 0.0:
		return
	if not player.has_method("begin_knockback_exit"):
		target.take_damage(damage, side, knockback_strength)
		return
	if is_finite(player.knockback_target_x):
		return

	for direction in [side, -side]:
		var exit_x: float = footprint.global_position.x + direction * clearance
		# Allow room to brake without turning a long return into a high-speed launch.
		var distance := absf(exit_x - player.global_position.x)
		var speed := minf(9.0, maxf(knockback_strength, distance / 0.62))
		# Reject a route too long to finish before the steering timeout.
		if distance > speed * 1.8 or not _safe_exit(player, capsule, exit_x):
			continue
		if target.take_damage(damage, direction, speed) and target.knockback_enabled:
			player.begin_knockback_exit(exit_x)
		return

	# With no supported exit, avoid launching the player into a wall or pit.
	target.take_damage(damage, 0.0, 0.0)


func _safe_exit(player: CharacterBody3D, capsule: CapsuleShape3D, exit_x: float) -> bool:
	var start := player.global_transform
	start.origin.y += 0.02
	if player.test_move(start, Vector3.RIGHT * (exit_x - start.origin.x)):
		return false

	var space := footprint.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.exclude = [player.get_rid()]
	ray.collision_mask = player.collision_mask
	var landing := Vector3(exit_x, start.origin.y, start.origin.z)
	# Find the landing floor and verify support beneath both sides of the feet.
	for dx in [0.0, -capsule.radius, capsule.radius]:
		ray.from = Vector3(exit_x + dx, start.origin.y, start.origin.z)
		ray.to = ray.from + Vector3.DOWN * (capsule.height * 0.5 + 2.0)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.99 or not hit.collider.is_in_group("safe_ground"):
			return false
		var center_y: float = hit.position.y + capsule.height * 0.5 + 0.02
		if dx == 0.0:
			landing.y = center_y
		elif absf(landing.y - center_y) > 0.05:
			return false

	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(Basis.IDENTITY, landing)
	query.exclude = [player.get_rid(), footprint.get_rid()]
	query.collide_with_areas = true
	for hit in space.intersect_shape(query):
		var obstacle: Node3D = hit.collider
		if obstacle is PhysicsBody3D or obstacle.is_in_group("respawn_hazards") or obstacle.has_method("surface_multipliers"):
			return false
	return true
