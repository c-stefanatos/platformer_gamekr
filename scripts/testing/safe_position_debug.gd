extends CanvasLayer

var player: CharacterBody3D
var respawn: Node
var marker := MeshInstance3D.new()
var label := Label.new()
var floor_time := 0.0
var previous_contact := ""
var last_landing := "None yet"
var saved_ground := ""


func _init(target: CharacterBody3D) -> void:
	player = target
	respawn = player.get_node("RespawnComponent")
	respawn.debug_tracking = true
	process_physics_priority = 100
	layer = 10
	visible = false


func _ready() -> void:
	player.respawned.connect(_reset_contact)
	var dot := SphereMesh.new()
	dot.radius = 0.12
	dot.height = 0.24
	var green := StandardMaterial3D.new()
	green.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	green.no_depth_test = true
	green.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	green.render_priority = 127
	green.albedo_color = Color("#38ff74")
	dot.material = green
	marker.mesh = dot
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	marker.visible = visible
	visibility_changed.connect(func(): marker.visible = visible)

	var panel := PanelContainer.new()
	panel.position = Vector2(16, 60)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.05, 0.08, 0.9)
	style.set_content_margin_all(10)
	style.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 14)
	panel.add_child(label)


func _reset_contact() -> void:
	floor_time = 0.0
	saved_ground = ""


func _ground_below(at: Vector3) -> String:
	var feet: Vector3 = at - Vector3.UP * player.foot_offset
	var ray := PhysicsRayQueryParameters3D.create(
		feet + Vector3.UP * 0.05, feet + Vector3.DOWN * 0.2, player.collision_mask, [player.get_rid()]
	)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	return "No center hit" if hit.is_empty() else str(hit.collider.name)


func _physics_process(delta: float) -> void:
	var grounded := player.is_on_floor()
	var ground: String = respawn.debug_ground
	if grounded and ground.is_empty():
		# The capsule can still touch an edge after its center passes it.
		for i in player.get_slide_collision_count():
			var contact := player.get_slide_collision(i)
			for j in contact.get_collision_count():
				if contact.get_normal(j).y >= cos(player.floor_max_angle):
					ground = contact.get_collider(j).name
					break
			if not ground.is_empty():
				break
		if ground.is_empty():
			ground = _ground_below(player.global_position)
	if respawn.debug_saved_ground != "":
		saved_ground = respawn.debug_saved_ground
	elif saved_ground.is_empty() or marker.global_position != respawn.last_safe_position:
		saved_ground = _ground_below(respawn.last_safe_position)
	marker.global_position = respawn.last_safe_position

	var reason: String = respawn.debug_reason
	if grounded:
		floor_time += delta
		previous_contact = "%s, %.3f s — %s" % [ground, floor_time, "saved" if reason.is_empty() else reason]
	else:
		if floor_time > 0.0:
			last_landing = previous_contact
		floor_time = 0.0
	if not visible:
		return
	label.text = "\n".join([
		"LAST SAFE POSITION     [H] hide",
		"Grounded  %s     Floor  %s" % [grounded, ground if grounded else "—"],
		"Saved  %s   (%.2f, %.2f, %.2f)" % [saved_ground, marker.position.x, marker.position.y, marker.position.z],
		"Grounded  %.3f s     Qualifying  %.3f / %.3f s" % [floor_time, respawn.grounded_time, respawn.minimum_grounded_time],
		"Eligible  Yes" if reason.is_empty() else "Eligible  No — " + reason,
		"Last contact  " + last_landing,
		"Last respawn  " + respawn.debug_respawn,
	])
