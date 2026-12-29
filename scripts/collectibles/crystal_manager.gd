extends Node

signal crystal_collected(world_id: String)
signal crystal_confirmed(world_id: String)

var _pending: Dictionary[String, bool] = {}
# Only confirmed world IDs belong in a future save file.
var _confirmed: Dictionary[String, bool] = {}


func collect_crystal(world_id: String) -> bool:
	if world_id.strip_edges().is_empty() or has_pending_crystal(world_id) or has_confirmed_crystal(world_id):
		return false
	var level := get_tree().current_scene
	if level and not level.tree_exiting.is_connected(clear_pending_crystals):
		level.tree_exiting.connect(clear_pending_crystals, CONNECT_ONE_SHOT)
	_pending[world_id] = true
	if OS.is_debug_build():
		print("Crystal collected (%s). Pending level completion." % world_id)
	crystal_collected.emit(world_id)
	return true


func has_pending_crystal(world_id: String) -> bool:
	return _pending.has(world_id)


func has_confirmed_crystal(world_id: String) -> bool:
	return _confirmed.has(world_id)


func confirm_level_completion(world_id: String) -> bool:
	if not _pending.erase(world_id):
		return false
	_confirmed[world_id] = true
	if OS.is_debug_build():
		print("Level completed. Crystal confirmed (%s)." % world_id)
	crystal_confirmed.emit(world_id)
	return true


func clear_pending_crystals() -> void:
	if OS.is_debug_build():
		for world_id in _pending:
			print("Attempt ended. Pending crystal lost (%s)." % world_id)
	_pending.clear()
