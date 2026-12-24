extends Node3D

const DamageComponent = preload("res://scripts/components/damage_component.gd")
enum ActivationMode { PROXIMITY, PERIODIC, TRIGGERED }
enum AppearanceMode { VISIBLE, OFFSCREEN }
enum State { IDLE, WARNING, FALLING, INACTIVE }

@export var activation_mode: ActivationMode = ActivationMode.PROXIMITY
@export var appearance_mode: AppearanceMode = AppearanceMode.VISIBLE
@export_range(0.0, 10.0, 0.1, "or_greater", "suffix:m") var offscreen_margin := 1.0
## Optional centered mesh, two units tall before object_radius is applied.
@export var mesh_override: Mesh
## Horizontal reach on either side of the drop line.
@export_range(0.1, 20, 0.1, "or_greater", "suffix:m") var activation_distance := 1.8
@export_range(0, 10, 0.05, "or_greater", "suffix:s") var warning_duration := 0.6
@export_range(0, 1, 0.01, "suffix:m") var shake_strength := 0.08
@export_range(0.1, 10, 0.1, "or_greater") var gravity_multiplier := 1.5
@export_range(0.1, 50, 0.1, "or_greater", "suffix:m/s") var max_fall_speed := 16.0
@export_range(1, 10, 1, "or_greater") var damage := 1
@export_range(0, 20, 0.1, "suffix:m/s") var knockback_strength := 4.0
@export var respawn_enabled := true
@export_range(0, 60, 0.1, "or_greater", "suffix:s") var respawn_delay := 3.0
## Minimum time between the starts of periodic warnings.
@export_range(0.1, 60, 0.1, "or_greater", "suffix:s") var interval := 4.0
@export_range(0, 60, 0.1, "or_greater", "suffix:s") var initial_delay := 1.0
@export var show_shadow := true
@export_range(0.1, 4, 0.05, "suffix:m") var object_radius := 0.55
@export var fall_limit := -10.0

@onready var rock: MeshInstance3D = $Rock
@onready var shadow: MeshInstance3D = $Shadow
@onready var detection: Area3D = $Detection
var state := State.IDLE
var remaining := 0.0
var next_cycle := 0.0
var start_y: float
var speed := 0.0
var hit_players := {}
var sweep := CapsuleShape3D.new()


func _ready() -> void:
	if mesh_override:
		rock.mesh = mesh_override
	rock.visible = appearance_mode == AppearanceMode.VISIBLE
	start_y = global_position.y
	rock.scale = Vector3.ONE * object_radius
	next_cycle = initial_delay
	var height := maxf(global_position.y - fall_limit, 0.1)
	var reach := object_radius
	if activation_mode == ActivationMode.PROXIMITY:
		reach = activation_distance
		detection.body_entered.connect(_on_entry)
	# Reserve the drop lane for the existing respawn safety query in every mode.
	$Detection/Shape.shape.size = Vector3(reach * 2, height, object_radius * 2)
	$Detection/Shape.position.y = -height * 0.5


func _on_entry(body: Node3D) -> void:
	if body.is_in_group("players"):
		trigger()


func trigger() -> void:
	if state != State.IDLE:
		return
	state = State.WARNING
	remaining = warning_duration
	next_cycle = interval


func _physics_process(delta: float) -> void:
	if activation_mode == ActivationMode.PERIODIC:
		next_cycle = maxf(0.0, next_cycle - delta)
		if state == State.IDLE and next_cycle <= 0.0:
			trigger()

	if state == State.IDLE:
		return
	if state == State.INACTIVE:
		remaining -= delta
		if remaining <= 0.0:
			rock.position = Vector3.ZERO
			rock.visible = appearance_mode == AppearanceMode.VISIBLE
			speed = 0.0
			hit_players.clear()
			state = State.IDLE
		return

	if state == State.WARNING:
		if appearance_mode == AppearanceMode.OFFSCREEN:
			if not _place_above_view():
				shadow.hide()
				return
		else:
			rock.position.x = sin(remaining * 64.0) * shake_strength
		remaining -= delta
		if remaining <= 0.0:
			rock.position.x = 0.0
			start_y = rock.global_position.y
			rock.reset_physics_interpolation()
			rock.show()
			state = State.FALLING

	var ground := _ground_below()
	if state == State.FALLING:
		var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
		speed = minf(speed + gravity * gravity_multiplier * delta, max_fall_speed)
		var start := rock.global_position
		var stop_y := fall_limit
		if not ground.is_empty():
			stop_y = ground.position.y + object_radius
		var travel := clampf(start.y - stop_y, 0.0, speed * delta)
		rock.global_position = start + Vector3.DOWN * travel
		_damage_along_path(start, travel)
		if rock.global_position.y <= stop_y + 0.0001:
			_impact()
			return
	_update_shadow(ground)


func _place_above_view() -> bool:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return false
	# Two rays along the viewport's top edge define its upper clipping plane.
	var view := get_viewport().get_visible_rect()
	var left := camera.project_ray_origin(view.position)
	var right := camera.project_ray_origin(Vector2(view.end.x, view.position.y))
	var top := Plane(left, right, left + camera.project_ray_normal(view.position))
	if is_zero_approx(top.normal.y):
		return false
	# Lift the mesh's lowest projected corner above that plane, even with camera tilt.
	var bounds := rock.get_aabb()
	var lift := -INF
	for i in 8:
		var corner := global_position + rock.global_basis * bounds.get_endpoint(i)
		lift = maxf(lift, -top.distance_to(corner) / top.normal.y)
	rock.global_position = global_position + Vector3.UP * (lift + offscreen_margin)
	start_y = rock.global_position.y
	return true


func _ground_below() -> Dictionary:
	var from := Vector3(global_position.x, rock.global_position.y, global_position.z)
	if from.y <= fall_limit:
		return {}
	var ray := PhysicsRayQueryParameters3D.create(from, Vector3(from.x, fall_limit, from.z))
	var excluded: Array[RID] = []
	for player in get_tree().get_nodes_in_group("players"):
		if player is PhysicsBody3D:
			excluded.append(player.get_rid())
	ray.exclude = excluded
	return get_world_3d().direct_space_state.intersect_ray(ray)


func _update_shadow(ground: Dictionary) -> void:
	shadow.visible = show_shadow and not ground.is_empty()
	if not shadow.visible:
		return
	var point: Vector3 = ground.position
	shadow.global_position = point + Vector3.UP * 0.015
	var height := maxf(start_y - point.y - object_radius, 0.01)
	var progress := clampf((start_y - rock.global_position.y) / height, 0.0, 1.0)
	var offscreen := appearance_mode == AppearanceMode.OFFSCREEN
	var size := object_radius * lerpf(1.05 if offscreen else 0.55, 1.55 if offscreen else 1.25, progress)
	shadow.scale = Vector3(size, 1, size)


func _damage_along_path(start: Vector3, travel: float) -> void:
	# A swept sphere is a capsule. This catches contacts even on the impact tick.
	sweep.radius = object_radius
	sweep.height = object_radius * 2.0 + travel
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sweep
	query.transform = Transform3D(Basis.IDENTITY, start + Vector3.DOWN * travel * 0.5)
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		var body: Node3D = hit.collider
		if not body.is_in_group("players") or hit_players.has(body.get_instance_id()):
			continue
		var target := body.get_node_or_null("DamageComponent") as DamageComponent
		if target:
			var side := -1.0 if body.global_position.x < start.x else 1.0
			if target.take_damage(damage, side, knockback_strength):
				hit_players[body.get_instance_id()] = true


func _impact() -> void:
	rock.hide()
	shadow.hide()
	state = State.INACTIVE
	remaining = respawn_delay
	if not respawn_enabled:
		detection.set_deferred("monitorable", false)
		detection.set_deferred("collision_layer", 0)
		detection.set_deferred("monitoring", false)
		set_physics_process(false)
