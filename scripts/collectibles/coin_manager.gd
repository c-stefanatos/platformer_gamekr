extends Node

signal balance_changed(balance: int)
signal coin_collected(value: int, world_id: String, collectible_id: String, is_special: bool, first_discovery: bool)

# Session data contains only numbers and stable identifiers, never scene nodes.
var wallet_balance := 0
var lifetime_gold_coins := 0
var lifetime_special_coins := 0
var special_coins_by_world: Dictionary[String, int] = {}
# Collectible IDs are global. Store the world of the first discovery for each.
var discovered_specials: Dictionary[String, String] = {}
var unique_specials_by_world: Dictionary[String, int] = {}
var unique_special_count: int:
	get:
		return discovered_specials.size()


func collect_gold(value: int) -> void:
	lifetime_gold_coins += 1
	_credit(value, "", "", false, false)


func collect_special(value: int, world_id: String, collectible_id: String) -> void:
	lifetime_special_coins += 1
	special_coins_by_world[world_id] = special_coins_by_world.get(world_id, 0) + 1
	var first := not discovered_specials.has(collectible_id)
	if first:
		discovered_specials[collectible_id] = world_id
		unique_specials_by_world[world_id] = unique_specials_by_world.get(world_id, 0) + 1
	_credit(value, world_id, collectible_id, true, first)


func _credit(value: int, world_id: String, collectible_id: String, special: bool, first: bool) -> void:
	wallet_balance += value
	balance_changed.emit(wallet_balance)
	coin_collected.emit(value, world_id, collectible_id, special, first)
