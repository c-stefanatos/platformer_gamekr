extends Node

## Zero saves on the first fully supported physics tick, including auto-jump landings.
@export_range(0.0, 3.0, 0.05, "or_greater", "suffix:s") var minimum_grounded_time := 0.0
@export_range(0.0, 2.0, 0.05, "or_greater", "suffix:m") var edge_margin := 0.25
@export_range(0.0, 2.0, 0.05, "or_greater", "suffix:m") var hazard_margin := 0.5

@onready var player := get_parent() as CharacterBody3D
@onready var lives := $"../LivesComponent"
@onready var damage := $"../DamageComponent"
@onready var capsule: CapsuleShape3D = $"../CollisionShape3D".shape
@onready var initial_spawn := player.global_position
@onready var last_safe_position := initial_spawn

var grounded_time := 0.0
var pending := false
var charge_life := false
var knockback_fall_protected := false
var clearance := BoxShape3D.new()

# Opt-in observations of the existing checks. Only the debug test level enables them.
var debug_tracking := false
var debug_reason := ""
var debug_respawn := "None yet"
var debug_ground := ""
var debug_saved_ground := ""


func _ready() -> void:
	# Read this tick's floor contacts after the player's move_and_slide().
	process_physics_priority = player.process_physics_priority + 1
	damage.knockback_requested.connect(_on_knockback)
	player.respawned.connect(_on_respawned)


func _on_knockback(_impulse: Vector2, _lock_duration: float) -> void:
	# A fall can outlast the damage timer. Discard any pre-hit grounding time.
	knockback_fall_protected = true
	grounded_time = 0.0
	charge_life = false


func _on_respawned() -> void:
	knockback_fall_protected = false


func set_safe_spawn(destination: Vector3) -> void:
	if debug_tracking and not pending:
		debug_respawn = "Debug teleport"
		debug_saved_ground = ""
	last_safe_position = destination
	grounded_time = 0.0
	pending = false


func request_respawn() -> void:
	# Area callbacks only queue the request. Resolve it once, after player movement.
	if pending or lives.current_lives <= 0:
		return
	pending = true
	charge_life = damage.remaining <= 0.0 and not knockback_fall_protected


func _physics_process(delta: float) -> void:
	if debug_tracking:
		debug_ground = ""
		debug_reason = ""
	if lives.current_lives <= 0:
		if debug_tracking:
			debug_reason = "No lives remaining"
		pending = false
		grounded_time = 0.0
		return
	if player.global_position.y < player.fall_limit:
		request_respawn()
	if pending:
		if debug_tracking:
			debug_reason = "Respawn pending"
		_return_to_safety()
		return
	# Wait for floor contact and control recovery, excluding the initial hit frame.
	if not player.can_record_safe_ground():
		if debug_tracking:
			debug_reason = _movement_reason()
		grounded_time = 0.0
		return
	# Landing ends the knockback fall even where it would be unsafe to respawn.
	knockback_fall_protected = false
	if not _is_safe(player.global_position):
		grounded_time = 0.0
		return
	grounded_time += delta
	if grounded_time >= minimum_grounded_time:
		last_safe_position = player.global_position
		if debug_tracking:
			debug_saved_ground = debug_ground
	elif debug_tracking:
		debug_reason = "Minimum grounded time not reached"


func _movement_reason() -> String:
	if is_instance_valid(player.ladder):
		return "Climbing ladder"
	if is_instance_valid(player.vine):
		return "Attached to vine"
	if player.bounce_ascending:
		return "Bounce ascent"
	if player.vine_flight:
		return "Vine release"
	if player.knockback_active or player.control_lock_remaining > 0.0:
		return "Knockback or control lock"
	if player.recovering_steering:
		return "Recovering steering"
	return "Airborne"


func _reject(reason: String) -> bool:
	if debug_tracking:
		debug_reason = reason
	return false


func _is_safe(at: Vector3) -> bool:
	var space := player.get_world_3d().direct_space_state
	var feet := at - Vector3.UP * capsule.height * 0.5
	var ray := PhysicsRayQueryParameters3D.new()
	ray.exclude = [player.get_rid()]
	ray.collision_mask = player.collision_mask
	# Require support under the center and beyond both sides of the footprint.
	var reach := capsule.radius + edge_margin
	for offset in [0.0, -reach, reach]:
		var point: Vector3 = feet + Vector3.RIGHT * offset
		ray.from = point + Vector3.UP * 0.05
		ray.to = point + Vector3.DOWN * 0.2
		var hit := space.intersect_ray(ray)
		var probe := "Center" if offset == 0 else ("Left" if offset < 0 else "Right")
		if hit.is_empty():
			return _reject(probe + " probe missed ground")
		if debug_tracking and offset == 0:
			debug_ground = hit.collider.name
		if hit.normal.y < 0.99:
			return _reject("%s probe: steep normal on %s" % [probe, hit.collider.name])
		if not hit.collider is StaticBody3D or hit.collider is AnimatableBody3D:
			return _reject("%s probe: %s is not static" % [probe, hit.collider.name])
		if not hit.collider.is_in_group("safe_ground"):
			return _reject("%s probe: %s lacks safe_ground" % [probe, hit.collider.name])

	# Check the entire standing volume, including a small clearance above the head.
	var query := PhysicsShapeQueryParameters3D.new()
	query.exclude = [player.get_rid()]
	clearance.size = Vector3(capsule.radius * 2, capsule.height, capsule.radius * 2)
	query.shape = clearance
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.02)
	var blockers := space.intersect_shape(query, 1)
	if not blockers.is_empty():
		return _reject("Clearance blocked by %s" % blockers[0].collider.name)

	# Mud and hazards are non-solid. Include the surface below a raised spawn marker.
	query.collide_with_bodies = false
	query.collide_with_areas = true
	clearance.size += Vector3(hazard_margin * 2, 0.25, 0)
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.DOWN * 0.1)
	for hit in space.intersect_shape(query):
		if hit.collider.is_in_group("respawn_hazards") or hit.collider.has_method("surface_multipliers"):
			return _reject("Hazard or surface proximity: %s" % hit.collider.name)
	return true


func _return_to_safety() -> void:
	# A fatal fall needs no destination, even if every spawn is obstructed.
	if charge_life and lives.current_lives == 1:
		pending = false
		charge_life = false
		lives.lose_life()
		return
	# A second player or a moving obstacle may now occupy the saved position.
	var destinations := [last_safe_position, player.spawn_position, initial_spawn]
	# Allow two players to share a spawn without placing their capsules inside each other.
	var spacing := Vector3.RIGHT * (capsule.radius * 2.0 + 0.1)
	destinations.append(initial_spawn + spacing)
	destinations.append(initial_spawn - spacing)
	var saved_rejection := ""
	for index in destinations.size():
		var destination: Vector3 = destinations[index]
		if not _is_safe(destination):
			if debug_tracking and index == 0:
				saved_rejection = debug_reason
			continue
		if debug_tracking:
			var sources := ["Saved position", "Section spawn", "Initial spawn", "Initial + X", "Initial - X"]
			debug_respawn = sources[index] if index == 0 else "Fallback %s (%s)" % [sources[index], saved_rejection]
			debug_saved_ground = debug_ground
			debug_ground = ""
			debug_reason = "Respawning"
		damage.activate_invulnerability(1.0)
		if charge_life:
			lives.lose_life()
		set_safe_spawn(destination)
		player.respawn(destination)
		return
	# Leave the request pending while all destinations are obstructed.
	if debug_tracking:
		debug_respawn = "Waiting for clearance (%s)" % saved_rejection
		debug_ground = ""
