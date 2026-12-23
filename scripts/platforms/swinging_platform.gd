@tool
extends Node3D

@export_range(0, 90, 0.5, "degrees") var swing_angle_degrees := 35.0:
	set(value):
		swing_angle_degrees = value
		_refresh()
## Distance from the support to the deck's upper surface.
@export_range(0.1, 20, 0.1, "or_greater", "suffix:m") var rope_length := 4.0:
	set(value):
		rope_length = value
		_refresh()
@export_range(0.1, 30, 0.1, "or_greater", "suffix:s") var swing_period := 4.0:
	set(value):
		swing_period = value
		_refresh()
## Seconds into the swing at startup.
@export_range(0, 30, 0.05, "or_greater", "suffix:s") var phase_offset := 0.0:
	set(value):
		phase_offset = value
		_refresh()
@export var platform_size := Vector3(4, 0.5, 4):
	set(value):
		platform_size = value.max(Vector3.ONE * 0.01)
		_refresh()

var elapsed := 0.0
@onready var deck: AnimatableBody3D = $Deck
@onready var left_rope: MeshInstance3D = $LeftRope
@onready var right_rope: MeshInstance3D = $RightRope


func _ready() -> void:
	set_physics_process(not Engine.is_editor_hint())
	_update_geometry()


func _refresh() -> void:
	if is_node_ready():
		_update_geometry()


func _update_geometry() -> void:
	($Deck/MeshInstance3D.mesh as BoxMesh).size = platform_size
	($Deck/CollisionShape3D.shape as BoxShape3D).size = platform_size
	$Support.scale.x = platform_size.x
	left_rope.scale.y = rope_length
	right_rope.scale.y = rope_length
	_update_pose()


func _physics_process(delta: float) -> void:
	elapsed = fmod(elapsed + delta, swing_period)
	_update_pose()


func _update_pose() -> void:
	var phase := TAU * (elapsed + phase_offset) / swing_period
	var angle := deg_to_rad(swing_angle_degrees) * sin(phase)
	var drop := Vector3(sin(angle), -cos(angle), 0.0) * rope_length
	# Only the ropes rotate. The deck translates along the same circular arc.
	deck.position = drop + Vector3.DOWN * platform_size.y * 0.5
	var anchor := Vector3.RIGHT * platform_size.x * 0.42
	left_rope.position = drop * 0.5 - anchor
	right_rope.position = drop * 0.5 + anchor
	left_rope.rotation.z = angle
	right_rope.rotation.z = angle
