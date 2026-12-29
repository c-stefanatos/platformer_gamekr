extends CanvasLayer

const LivesComponent = preload("res://scripts/components/lives_component.gd")

## Leave unset when a shared game rule calls show_game_over() instead.
@export var lives_component: LivesComponent
@onready var retry: Button = $Overlay/Center/Actions/Retry


func _ready() -> void:
	set_process(false)
	retry.pressed.connect(_retry)
	if lives_component:
		lives_component.lives_depleted.connect(show_game_over)
		if not lives_component.is_node_ready():
			await lives_component.ready
		if lives_component.current_lives == 0:
			show_game_over()


func show_game_over() -> void:
	if visible:
		return
	get_node("/root/ScoreManager").discard_attempt()
	get_node("/root/CrystalManager").clear_pending_crystals()
	show()
	get_tree().paused = true
	set_process(true)
	_arm_retry()


func _process(_delta: float) -> void:
	_arm_retry()


func _arm_retry() -> void:
	if Input.is_action_pressed("ui_accept") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	set_process(false)
	retry.disabled = false
	retry.grab_focus()


func _retry() -> void:
	if retry.disabled:
		return
	retry.disabled = true
	var tree := get_tree()
	var error := tree.reload_current_scene()
	if error == OK:
		tree.paused = false
	else:
		push_error("Unable to reload level: " + error_string(error))
		set_process(true)
