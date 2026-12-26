@tool
extends Node3D

enum CollapseMode { CHAIN_REACTION, INDIVIDUAL }
enum State { READY, WAITING, FALLING, GONE }

@export var collapse_mode: CollapseMode = CollapseMode.CHAIN_REACTION
@export_range(1, 128, 1, "or_greater") var plank_count := 12:
	set(value):
		plank_count = maxi(1, value)
		_refresh()
@export_range(0.1, 5, 0.01, "or_greater", "suffix:m") var plank_width := 0.8:
	set(value):
		plank_width = value
		_refresh()
@export_range(0.1, 10, 0.05, "or_greater", "suffix:m") var plank_depth := 4.0:
	set(value):
		plank_depth = value
		_refresh()
@export_range(0.05, 2, 0.01, "or_greater", "suffix:m") var plank_thickness := 0.25:
	set(value):
		plank_thickness = value
		_refresh()
@export_range(0, 0.3, 0.01, "suffix:m") var plank_gap := 0.03:
	set(value):
		plank_gap = value
		_refresh()
@export_range(0, 10, 0.05, "or_greater", "suffix:s") var initial_collapse_delay := 0.6
@export_range(0.01, 5, 0.01, "or_greater", "suffix:s") var chain_interval := 0.15
@export_range(0, 10, 0.05, "or_greater", "suffix:s") var individual_collapse_delay := 0.4
@export_range(0, 2, 0.01, "suffix:s") var shake_duration := 0.22
@export_range(0, 0.2, 0.005, "suffix:m") var shake_strength := 0.035
@export_range(0.1, 50, 0.1, "or_greater", "suffix:m/s²") var fall_gravity := 14.0
@export var respawn_enabled := true
@export_range(0, 60, 0.1, "or_greater", "suffix:s") var respawn_delay := 3.0
@export var enabled := true:
	set(value):
		enabled = value
		if is_node_ready():
			_reset()

class Plank:
	var body := StaticBody3D.new()
	var visual := MeshInstance3D.new()
	var collider := CollisionShape3D.new()
	var state := State.READY
	var remaining := 0.0
	var speed := 0.0
	var spin := 0.0

var planks: Array[Plank] = []
var entrants: Dictionary[CharacterBody3D, bool] = {}
var floor_hit := KinematicCollision3D.new()
var chain_started := false
@onready var zone: Area3D = $EntryZone


func _ready() -> void:
	_build()
	if not Engine.is_editor_hint():
		zone.body_entered.connect(_entered)
		zone.body_exited.connect(_left)


func _refresh() -> void:
	if is_node_ready():
		_build()


func _build() -> void:
	for plank in planks:
		plank.body.free()
	planks.clear()
	var pitch := plank_width + plank_gap
	var span := pitch * plank_count
	$EntryZone/Shape.shape.size = Vector3(span, 8, plank_depth)
	var shape := BoxShape3D.new()
	# Adjacent collision faces meet even though the boards have visible seams.
	shape.size = Vector3(pitch, plank_thickness, plank_depth)
	for i in plank_count:
		var plank := Plank.new()
		plank.body.name = "Plank%02d" % (i + 1)
		plank.body.position = Vector3((i + 0.5) * pitch - span * 0.5, -plank_thickness * 0.5, 0)
		plank.collider.shape = shape
		plank.spin = 0.55 if i % 2 == 0 else -0.65
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color("#985832").lightened(float((i * 3) % 7) * 0.018)
		var mesh := BoxMesh.new()
		mesh.size = Vector3(plank_width, plank_thickness, plank_depth)
		mesh.material = wood
		plank.visual.mesh = mesh
		plank.body.add_child(plank.collider)
		plank.body.add_child(plank.visual)
		add_child(plank.body)
		planks.append(plank)
	_reset()


func _reset() -> void:
	chain_started = false
	for plank in planks:
		_restore(plank)
	set_physics_process(enabled and not Engine.is_editor_hint() and not entrants.is_empty())


func _entered(body: Node3D) -> void:
	if body is CharacterBody3D and body.is_in_group("players"):
		entrants[body as CharacterBody3D] = to_local(body.global_position).x <= 0.0
		if enabled:
			set_physics_process(true)


func _left(body: Node3D) -> void:
	if body is CharacterBody3D:
		entrants.erase(body)


func _check_steps() -> void:
	for player in entrants:
		if not player.is_on_floor():
			continue
		# A stationary player can have no slide collisions on the current tick.
		if not player.test_move(player.global_transform, Vector3.DOWN * 0.01, floor_hit):
			continue
		if floor_hit.get_normal().y < 0.99:
			continue
		var support := floor_hit.get_collider()
		for plank in planks:
			if plank.body != support or plank.state != State.READY:
				continue
			if collapse_mode == CollapseMode.INDIVIDUAL:
				plank.state = State.WAITING
				plank.remaining = individual_collapse_delay
				break
			chain_started = true
			for i in plank_count:
				var order := i if entrants[player] else plank_count - 1 - i
				planks[i].state = State.WAITING
				planks[i].remaining = initial_collapse_delay + order * chain_interval
			return


func _physics_process(delta: float) -> void:
	if not chain_started:
		_check_steps()
	var busy := false
	var all_due := chain_started
	for plank in planks:
		if plank.state == State.READY:
			continue
		plank.remaining -= delta
		if plank.state == State.WAITING:
			if plank.remaining <= 0.000001:
				plank.state = State.FALLING
				plank.collider.disabled = true
				plank.visual.position = Vector3.ZERO
				plank.remaining = respawn_delay
			elif plank.remaining <= shake_duration:
				plank.visual.position.x = shake_strength * sin(plank.remaining * TAU * 14.0)
		if plank.state == State.FALLING:
			plank.speed += fall_gravity * delta
			plank.visual.position.y -= plank.speed * delta
			plank.visual.rotate_z(plank.spin * delta)
			if _below_view(plank.visual):
				plank.visual.hide()
				plank.state = State.GONE
		if plank.state != State.GONE or plank.remaining > 0.0:
			all_due = false
		elif not chain_started and respawn_enabled and not _occupied(plank):
			_restore(plank)
		if plank.state != State.GONE or respawn_enabled:
			busy = true

	if all_due and respawn_enabled:
		for plank in planks:
			if _occupied(plank):
				return
		_reset()
	elif not busy and (entrants.is_empty() or chain_started):
		set_physics_process(false)


func _below_view(visual: MeshInstance3D) -> bool:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return visual.position.y < -15.0
	var top := visual.global_position + Vector3.UP * visual.get_aabb().size.length() * 0.5
	return camera.unproject_position(top).y > get_viewport().get_visible_rect().end.y


func _occupied(plank: Plank) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = plank.collider.shape
	query.transform = plank.collider.global_transform
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		if hit.collider is CharacterBody3D:
			return true
	return false


func _restore(plank: Plank) -> void:
	plank.state = State.READY
	plank.speed = 0.0
	plank.visual.transform = Transform3D.IDENTITY
	plank.visual.show()
	plank.collider.disabled = false
