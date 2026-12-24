@tool
extends CharacterBody3D

const DamageComponent = preload("res://scripts/components/damage_component.gd")
enum MovementMode { FIXED_PATH, GRAVITY }
enum Direction { LEFT = -1, RIGHT = 1 }

@export var movement_mode: MovementMode = MovementMode.FIXED_PATH
@export_range(0.1, 25, 0.1, "suffix:m/s") var speed := 3.0
@export var direction: Direction = Direction.LEFT
@export_range(0.1, 3, 0.05, "suffix:m") var radius := 0.45:
	set(value):
		radius = value
		if is_node_ready():
			_resize()
@export_range(0.1, 10, 0.1, "suffix:m") var depth := 3.0:
	set(value):
		depth = value
		if is_node_ready():
			_resize()
## Fixed path only. Continue past this distance until clear of the outgoing screen edge.
@export_range(0.1, 100, 0.1, "or_greater", "suffix:m") var max_distance := 9.0
@export_range(1, 10, 1, "or_greater") var damage := 1
## Horizontal launch speed. Vertical knockback comes from the target.
@export_range(0, 20, 0.1, "suffix:m/s") var knockback_strength := 5.0
@export var fall_limit := -10.0

var origin: Vector3
var distance := 0.0


func _ready() -> void:
	_resize()
	set_physics_process(not Engine.is_editor_hint())
	if Engine.is_editor_hint():
		return
	origin = global_position
	if movement_mode == MovementMode.GRAVITY:
		for player in get_tree().get_nodes_in_group("players"):
			_ignore_player(player)
		get_tree().node_added.connect(_ignore_player)


func _ignore_player(node: Node) -> void:
	if node is PhysicsBody3D and node.is_in_group("players"):
		add_collision_exception_with(node)


func _resize() -> void:
	var mesh: CylinderMesh = $Roll/Wood.mesh
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = depth
	var cylinder: CylinderShape3D = $Terrain.shape
	cylinder.radius = radius
	cylinder.height = depth
	$Contact/Shape.shape = cylinder
	$Roll/Knot.position = Vector3(radius * 0.48, 0, depth * 0.5 + 0.002)
	$Roll/Knot.scale = Vector3(radius, radius, 1)


func _physics_process(delta: float) -> void:
	# Area contacts describe the last completed physics step.
	for body in $Contact.get_overlapping_bodies():
		if not body.is_in_group("players"):
			continue
		var target := body.get_node_or_null("DamageComponent") as DamageComponent
		if target:
			var side := signf(body.global_position.x - global_position.x)
			target.take_damage(damage, float(direction) if side == 0 else side, knockback_strength)

	var previous_x := global_position.x
	var step := speed * delta
	if movement_mode == MovementMode.FIXED_PATH:
		global_position = Vector3(previous_x + direction * step, origin.y, origin.z)
	else:
		velocity.x = direction * step / delta
		velocity.y += get_gravity().y * delta
		velocity.z = 0.0
		move_and_slide()
		global_position.z = origin.z
		if is_on_wall():
			direction = Direction.RIGHT if direction == Direction.LEFT else Direction.LEFT
		if not is_on_floor() and velocity.y < 0.0:
			var camera := get_viewport().get_camera_3d()
			if camera:
				var bounds := screen_bounds(camera, global_position, radius, depth)
				if bounds.position.y > camera.get_viewport().get_visible_rect().end.y:
					queue_free()
			elif global_position.y < fall_limit:
				queue_free()

	var dx := global_position.x - previous_x
	$Roll.rotate_z(-dx / radius)
	distance += absf(dx)
	# A fixed path has no fall. Keep travelling until the entire log exits the view.
	if movement_mode == MovementMode.FIXED_PATH and distance >= max_distance:
		var camera := get_viewport().get_camera_3d()
		if not camera:
			queue_free()
			return
		var view := get_viewport().get_visible_rect()
		var bounds := screen_bounds(camera, global_position, radius, depth)
		var past_left := direction == Direction.LEFT and bounds.end.x < view.position.x
		var past_right := direction == Direction.RIGHT and bounds.position.x > view.end.x
		if past_left or past_right:
			queue_free()


## Project the whole cylinder's enclosing box, including the knot on the front cap.
static func screen_bounds(camera: Camera3D, center: Vector3, r: float, length: float) -> Rect2:
	var extent := Vector3(r, r, length * 0.5 + 0.01)
	var box := AABB(center - extent, extent * 2.0)
	var rect := Rect2(camera.unproject_position(center), Vector2.ZERO)
	for i in 8:
		rect = rect.expand(camera.unproject_position(box.get_endpoint(i)))
	return rect
