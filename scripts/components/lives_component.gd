extends Node

signal lives_changed(current_lives: int)
signal lives_depleted

@export_range(0, 99, 1, "or_greater") var starting_lives := 3
var current_lives: int = 0


func _ready() -> void:
	reset_lives()


func lose_life(amount: int = 1) -> void:
	if amount > 0:
		_set_lives(current_lives - amount)


func add_life() -> void:
	_set_lives(current_lives + 1)


func reset_lives() -> void:
	_set_lives(starting_lives)


func _set_lives(amount: int) -> void:
	var next := maxi(0, amount)
	if next == current_lives:
		return
	current_lives = next
	lives_changed.emit(current_lives)
	if next == 0:
		lives_depleted.emit()
