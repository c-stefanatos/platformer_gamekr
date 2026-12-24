@tool
extends Area3D

const DamageComponent = preload("res://scripts/components/damage_component.gd")
const EDGE_TIE_DISTANCE := 0.05

var local_bounds: AABB
var approach_sides: Dictionary[Node3D, float] = {}

@export_range(1, 64, 1, "or_greater") var spike_count := 3:
	set(value):
		spike_count = maxi(1, value)
		_refresh()
## Width, height and depth of one tooth. The origin is at the center of the base.
@export var spike_size := Vector3(0.6, 0.65, 3.8):
	set(value):
		spike_size = value.max(Vector3.ONE * 0.01)
		_refresh()
@export_range(1, 10, 1, "or_greater") var damage_amount := 1


func _ready() -> void:
	set_physics_process(not Engine.is_editor_hint())
	_build()
	if not Engine.is_editor_hint():
		# Compare the full strip bounds when choosing a knockback exit.
		add_to_group("spike_hazards")
		body_entered.connect(_remember_approach)
		body_exited.connect(func(body: Node3D): approach_sides.erase(body))


func _refresh() -> void:
	if is_node_ready():
		_build()


func _build() -> void:
	var tooth := PrismMesh.new()
	tooth.size = spike_size
	var teeth := MultiMesh.new()
	teeth.transform_format = MultiMesh.TRANSFORM_3D
	teeth.mesh = tooth
	teeth.instance_count = spike_count

	# Share the exact prism hull across teeth, leaving the gaps between tips clear.
	var hull := tooth.create_convex_shape()
	for owner_id in get_shape_owners():
		remove_shape_owner(owner_id)
	for i in spike_count:
		var x := (i - (spike_count - 1) * 0.5) * spike_size.x
		var pose := Transform3D(Basis.IDENTITY, Vector3(x, spike_size.y * 0.5, 0))
		teeth.set_instance_transform(i, pose)
		var owner_id := create_shape_owner(self)
		shape_owner_add_shape(owner_id, hull)
		shape_owner_set_transform(owner_id, pose)
		if i == 0:
			local_bounds = AABB(pose * hull.points[0], Vector3.ZERO)
		for point in hull.points:
			local_bounds = local_bounds.expand(pose * point)
	$Teeth.multimesh = teeth


func _physics_process(_delta: float) -> void:
	# The player's timer controls repeat hits, including across overlapping areas.
	for body in get_overlapping_bodies():
		if body is CharacterBody3D and body.is_in_group("players"):
			var damage := body.get_node_or_null("DamageComponent") as DamageComponent
			if damage and damage.remaining <= 0.0:
				damage.take_damage(damage_amount, _push_direction(body))


func _remember_approach(body: Node3D) -> void:
	if body is CharacterBody3D and body.is_in_group("players"):
		# Capture actual travel before knockback or later steering changes it.
		approach_sides[body] = -signf(body.get_position_delta().x)


func _push_direction(player: CharacterBody3D) -> float:
	var bounds := global_transform * local_bounds
	var left := absf(player.global_position.x - bounds.position.x)
	var right := absf(player.global_position.x - bounds.end.x)
	var preferred := -1.0 if left <= right else 1.0
	var approach: float = approach_sides.get(player, 0.0)
	if absf(left - right) <= EDGE_TIE_DISTANCE and approach != 0.0:
		preferred = approach

	if not _safe_exit(player, bounds, preferred) and _safe_exit(player, bounds, -preferred):
		return -preferred
	return preferred


func _safe_exit(player: CharacterBody3D, bounds: AABB, side: float) -> bool:
	var edge := bounds.position.x if side < 0.0 else bounds.end.x
	var radius: float = player.get_node("CollisionShape3D").shape.radius
	var ground := Vector3(edge, bounds.position.y, player.global_position.z)
	var space := get_world_3d().direct_space_state
	# Check the near and far sides of a player's footprint just beyond the strip.
	for distance in [0.05, 2.0 * radius + 0.05]:
		var point: Vector3 = ground + Vector3.RIGHT * side * distance
		var ray := PhysicsRayQueryParameters3D.create(
			point + Vector3.UP * 0.2, point + Vector3.DOWN * 0.5, player.collision_mask, [player.get_rid()]
		)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.7 or hit.collider is CharacterBody3D:
			return false

	var center := ground + Vector3.RIGHT * side * (radius + 0.05)
	var landing := AABB(center - Vector3(radius, 0.05, radius), Vector3(radius * 2, 1, radius * 2))
	for other in get_tree().get_nodes_in_group("spike_hazards"):
		if other != self and landing.intersects(other.global_transform * other.local_bounds):
			return false
	return true
