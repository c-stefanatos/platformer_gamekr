extends Node

signal knockback_requested(impulse: Vector2, lock_duration: float)

const LivesComponent = preload("res://scripts/components/lives_component.gd")
const BLINK_INTERVAL := 0.1

@export var lives_component: LivesComponent
@export var player_mesh: GeometryInstance3D
@export_range(0.0, 10.0, 0.05, "or_greater", "suffix:s") var invulnerability_duration := 1.0
@export_group("Knockback")
@export var knockback_enabled := true
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var horizontal_knockback := 5.0
@export_range(0.0, 15.0, 0.1, "suffix:m/s") var vertical_knockback := 4.0
@export_range(0.0, 1.0, 0.01, "suffix:s") var control_lock_duration := 0.15

var remaining := 0.0
var blink_elapsed := 0.0


func _ready() -> void:
	set_physics_process(false)


## Pass a negative direction for left, positive for right, or zero for upward only.
func take_damage(amount: int = 1, push_direction: float = 0.0, horizontal_override: float = -1.0) -> bool:
	if amount <= 0 or remaining > 0.0 or lives_component.current_lives <= 0:
		return false
	# Block further hits before emitting any life-change signals.
	activate_invulnerability()
	if knockback_enabled:
		var strength := horizontal_knockback if horizontal_override < 0.0 else horizontal_override
		var impulse := Vector2(signf(push_direction) * strength, vertical_knockback)
		knockback_requested.emit(impulse, control_lock_duration)
	lives_component.lose_life(amount)
	return true


func activate_invulnerability(duration: float = invulnerability_duration) -> void:
	remaining = maxf(remaining, duration)
	if remaining <= 0.0:
		return
	blink_elapsed = 0.0
	player_mesh.hide()
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	remaining = maxf(0.0, remaining - delta)
	blink_elapsed += delta
	if remaining <= 0.0:
		player_mesh.show()
		set_physics_process(false)
	elif blink_elapsed >= BLINK_INTERVAL:
		blink_elapsed = fmod(blink_elapsed, BLINK_INTERVAL)
		player_mesh.visible = not player_mesh.visible
