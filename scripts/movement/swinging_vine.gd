@tool
extends Node3D

@export_range(0.1, 20, 0.1, "or_greater", "suffix:m") var vine_length := 4.0
@export_range(0, 90, 1, "degrees") var swing_angle_degrees := 40.0
@export_range(0.1, 30, 0.1, "or_greater", "suffix:s") var swing_period := 4.0
## Seconds into the swing at startup.
@export_range(0, 30, 0.05, "or_greater", "suffix:s") var phase_offset := 0.0
@export_range(0, 20, 0.1, "or_greater", "suffix:m/s") var release_jump_strength := 5.5
@export_range(0, 5, 0.05, "or_greater") var momentum_multiplier := 1.25
@export_range(0, 5, 0.05, "or_greater", "suffix:s") var regrab_cooldown := 0.35
## Time to settle onto the moving grip after entering the grab area.
@export_range(0.01, 1.0, 0.01, "suffix:s") var grab_transition_duration := 0.15

var elapsed := 0.0
var tip_velocity := Vector3.ZERO
@onready var grab_area: Area3D = $GrabArea


func _ready() -> void:
	_update_pose()
	if not Engine.is_editor_hint():
		grab_area.body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if not Engine.is_editor_hint():
		elapsed = fmod(elapsed + delta, swing_period)
	_update_pose()


func _update_pose() -> void:
	var frequency := TAU / swing_period
	var phase := frequency * (elapsed + phase_offset)
	var amplitude := deg_to_rad(swing_angle_degrees)
	var angle := amplitude * sin(phase)
	var tip := Vector3(sin(angle), -cos(angle), 0.0) * vine_length
	$Vine.scale.y = vine_length
	$Vine.position = tip * 0.5
	$Vine.rotation.z = angle
	grab_area.position = tip
	# Differentiate the circular path so the release speed follows the tangent.
	tip_velocity = Vector3(-tip.y, tip.x, 0.0) * amplitude * frequency * cos(phase)


## Project onto the portion of the stem inside the grab sphere.
func grip_fraction(world_point: Vector3) -> float:
	var stem := grab_area.global_position - global_position
	var reach := (grab_area.get_node("CollisionShape3D").shape as SphereShape3D).radius
	var lower_limit := maxf(0.0, 1.0 - reach / vine_length)
	return clampf((world_point - global_position).dot(stem) / stem.length_squared(), lower_limit, 1.0)


func grip_position(fraction: float) -> Vector3:
	return global_position.lerp(grab_area.global_position, fraction)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("players") and body.has_method("try_grab_vine"):
		body.try_grab_vine(self)
