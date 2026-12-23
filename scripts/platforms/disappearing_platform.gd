@tool
extends StaticBody3D

## Includes the warning at the end of each solid phase.
@export_range(0.05, 30, 0.05, "or_greater", "suffix:s") var visible_duration := 3.0
@export_range(0.05, 30, 0.05, "or_greater", "suffix:s") var invisible_duration := 2.0
@export_range(0, 30, 0.05, "or_greater", "suffix:s") var warning_duration := 0.5
## Delay the cycle by this many seconds, wrapping around the full period.
@export_range(0, 30, 0.05, "or_greater", "suffix:s") var cycle_offset := 0.0
@export var platform_size := Vector3(3, 0.5, 4):
	set(value):
		platform_size = value.max(Vector3.ONE * 0.01)
		if is_node_ready():
			_update_size()

var elapsed := 0.0

@onready var visual: MeshInstance3D = $MeshInstance3D
@onready var collider: CollisionShape3D = $CollisionShape3D
@onready var material := visual.get_active_material(0) as StandardMaterial3D
@onready var base_color := material.albedo_color


func _ready() -> void:
	_update_size()
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	# Start clear until the first physics tick can check for occupants.
	hide()
	collider.disabled = true


func _update_size() -> void:
	(visual.mesh as BoxMesh).size = platform_size
	(collider.shape as BoxShape3D).size = platform_size


func _physics_process(delta: float) -> void:
	var phase := fposmod(elapsed - cycle_offset, visible_duration + invisible_duration)
	elapsed += delta
	if phase >= visible_duration:
		if not collider.disabled:
			hide()
			collider.disabled = true
		return

	if collider.disabled:
		# Keep the original rhythm even if a player delays reappearance.
		if _occupied():
			return
		collider.disabled = false
		show()

	# Flash the material so the solid surface stays visible in the Compatibility renderer.
	var remaining := visible_duration - phase
	var blink := remaining <= warning_duration and fmod(remaining, 0.2) < 0.1
	material.albedo_color = Color.WHITE if blink else base_color


func _occupied() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collider.shape
	query.transform = collider.global_transform
	query.exclude = [get_rid()]
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		if hit.collider is CharacterBody3D:
			return true
	return false
