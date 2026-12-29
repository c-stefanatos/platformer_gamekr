@tool
extends Area3D

@export_range(0, 720, 1, "or_greater", "suffix:°/s") var rotation_speed := 125.0
@export_range(0, 10, 0.1, "or_greater", "suffix:rad/s") var floating_speed := 2.8
@export_range(0, 0.5, 0.01, "or_greater", "suffix:m") var floating_height := 0.08

var collected := false
var phase := 0.0
@onready var visual: Node3D = $Visual


func _ready() -> void:
	_refresh()
	set_process(not Engine.is_editor_hint() and (rotation_speed > 0 or floating_speed * floating_height > 0))
	if not Engine.is_editor_hint():
		body_entered.connect(_collect)


func _refresh() -> void:
	pass


func _process(delta: float) -> void:
	phase = fmod(phase + floating_speed * delta, TAU)
	visual.position.y = sin(phase) * floating_height
	visual.rotate_y(deg_to_rad(rotation_speed) * delta)


func _collect(body: Node3D) -> void:
	if collected or not body.is_in_group("players"):
		return
	# Claim before signals can re-enter this callback for another player.
	collected = true
	if not _grant(body):
		collected = false
		return
	hide()
	queue_free()


func _grant(_body: Node3D) -> bool:
	return false
