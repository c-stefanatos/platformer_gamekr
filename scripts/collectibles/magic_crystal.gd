@tool
extends "res://scripts/collectibles/floating_pickup.gd"

const Manager = preload("res://scripts/collectibles/crystal_manager.gd")

@export var world_id := "":
	set(id):
		world_id = id.strip_edges()
		update_configuration_warnings()
@export_color_no_alpha var crystal_color := Color("#11e596"):
	set(tint):
		crystal_color = tint
		_refresh()
@export_range(0.1, 4, 0.05, "or_greater", "suffix:m") var crystal_size := 1.45:
	set(size):
		crystal_size = size
		_refresh()
@export_range(0.05, 0.95, 0.05) var collected_opacity := 0.32:
	set(opacity):
		collected_opacity = opacity
		_refresh()

var manager: Manager
var confirmed := false


func _get_configuration_warnings() -> PackedStringArray:
	return ["Set a stable world ID for this crystal."] if world_id.is_empty() else []


func _ready() -> void:
	if not Engine.is_editor_hint():
		manager = get_node("/root/CrystalManager") as Manager
		if manager.has_pending_crystal(world_id):
			hide()
			queue_free()
			return
		confirmed = manager.has_confirmed_crystal(world_id)
		if confirmed:
			monitoring = false
			$Pickup.disabled = true
	$Visual/Gem.mesh = _build_gem()
	super()


func _grant(_body: Node3D) -> bool:
	return not confirmed and manager.collect_crystal(world_id)


func _refresh() -> void:
	if not is_node_ready():
		return
	visual.scale = Vector3.ONE * crystal_size
	$Pickup.shape.radius = crystal_size * 0.34
	$Pickup.shape.height = crystal_size
	var material: StandardMaterial3D = $Visual/Gem.material_override
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if confirmed else BaseMaterial3D.TRANSPARENCY_DISABLED
	material.albedo_color = Color(crystal_color, collected_opacity if confirmed else 1.0)
	material.emission = crystal_color


# Six kite-shaped facets split into triangles with crisp edges.
func _build_gem() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in 6:
		var a := Vector3(0.34, 0.1, 0).rotated(Vector3.UP, i * TAU / 6)
		var b := a.rotated(Vector3.UP, TAU / 6)
		for point in [Vector3.UP * 0.5, b, a, Vector3.DOWN * 0.5, a, b]:
			surface.add_vertex(point)
	surface.generate_normals()
	return surface.commit()
