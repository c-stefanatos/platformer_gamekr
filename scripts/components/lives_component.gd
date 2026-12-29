extends Node

signal lives_changed(current_lives: int)
signal lives_depleted
signal life_lost

@export_range(0, 99, 1, "or_greater") var starting_lives := 3
@export_range(1, 99, 1, "or_greater") var max_lives := 5
var current_lives: int = 0


var _purchased := 0
var eligible_hearts: int:
	get:
		return current_lives - _purchased


func _ready() -> void:
	reset_lives()


func lose_life(amount: int = 1) -> void:
	if amount > 0 and current_lives > 0:
		# Spend purchased hearts first. They never add completion points.
		_purchased = maxi(0, _purchased - amount)
		life_lost.emit()
		_set_lives(current_lives - amount)


func add_life(amount: int = 1, purchased := false) -> bool:
	if amount <= 0 or current_lives >= max_lives:
		return false
	if purchased:
		_purchased += mini(amount, max_lives - current_lives)
	_set_lives(current_lives + amount)
	return true


func reset_lives() -> void:
	_purchased = 0
	_set_lives(starting_lives)


func _set_lives(amount: int) -> void:
	var next := clampi(amount, 0, max_lives)
	if next == current_lives:
		return
	current_lives = next
	lives_changed.emit(current_lives)
	if next == 0:
		lives_depleted.emit()
