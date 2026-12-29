@tool
extends "res://scripts/collectibles/floating_pickup.gd"

const CoinManagerScript = preload("res://scripts/collectibles/coin_manager.gd")
enum CoinType { GOLD, SPECIAL }

@export var coin_type: CoinType = CoinType.GOLD:
	set(kind):
		if kind != coin_type:
			coin_type = kind
			value = 10 if kind == CoinType.SPECIAL else 1
			_refresh()
			update_configuration_warnings()
@export_range(1, 1000, 1, "or_greater") var value := 1
@export var world_id := "":
	set(id):
		world_id = id.strip_edges()
		update_configuration_warnings()
## Permanent, globally unique ID for a Special Coin. Reuse it across retries.
@export var collectible_id := "":
	set(id):
		collectible_id = id.strip_edges()
		update_configuration_warnings()
@export_color_no_alpha var custom_color := Color("#13cf82"):
	set(tint):
		custom_color = tint
		_refresh()
## Base diameter. Special Coins are 50% larger.
@export_range(0.1, 3, 0.05, "or_greater", "suffix:m") var coin_size := 0.55:
	set(size):
		coin_size = size
		_refresh()

func _get_configuration_warnings() -> PackedStringArray:
	if coin_type == CoinType.SPECIAL and (world_id.is_empty() or collectible_id.is_empty()):
		return ["Special Coins need a world ID and a unique collectible ID."]
	return []


func _refresh() -> void:
	if not is_node_ready():
		return
	var special := coin_type == CoinType.SPECIAL
	var diameter := coin_size * (1.5 if special else 1.0)
	visual.scale = Vector3.ONE * diameter
	$Pickup.shape.radius = diameter * 0.5
	var metal: StandardMaterial3D = $Visual/Disc.material_override
	metal.albedo_color = custom_color if special else Color("#ffb51c")


func _grant(_body: Node3D) -> bool:
	if coin_type == CoinType.SPECIAL and (world_id.is_empty() or collectible_id.is_empty()):
		push_error("Missing Special Coin identifiers at %s" % get_path())
		return false
	var manager := get_node_or_null("/root/CoinManager") as CoinManagerScript
	if not manager:
		push_error("CoinManager Autoload is missing. Reopen the project to load project.godot.")
		return false
	if coin_type == CoinType.SPECIAL:
		manager.collect_special(value, world_id, collectible_id)
	else:
		manager.collect_gold(value)
	return true
