@tool
extends Node3D

const HazardKnockback = preload("res://scripts/hazards/hazard_knockback.gd")
const TEETH := 12
const CORE_FRACTION := 0.76

@export_range(0.1, 20, 0.1, "or_greater", "suffix:m") var rope_length := 4.0:
	set(value):
		rope_length = value
		_refresh()
@export_range(0, 90, 0.5, "degrees") var swing_angle := 45.0:
	set(value):
		swing_angle = value
		_refresh()
@export_range(0.1, 30, 0.1, "or_greater", "suffix:s") var swing_period := 3.0:
	set(value):
		swing_period = value
		_refresh()
## Seconds into the cycle at startup, as on swinging platforms and vines.
@export_range(0, 30, 0.05, "or_greater", "suffix:s") var phase_offset := 0.0:
	set(value):
		phase_offset = value
		_refresh()
## Distance from the center to the spike tips.
@export_range(0.1, 4, 0.05, "or_greater", "suffix:m") var hazard_radius := 0.55:
	set(value):
		hazard_radius = value
		_refresh()
@export_range(1, 10, 1, "or_greater") var damage := 1
@export_range(0, 20, 0.1, "suffix:m/s") var knockback_strength := 5.0
## Extra horizontal clearance beyond the spike tips and player's capsule.
@export_range(0, 5, 0.05, "or_greater", "suffix:m") var safety_margin := 0.5
@export var enabled := true:
	set(value):
		enabled = value
		if is_node_ready():
			_update_enabled()

@onready var ball: Area3D = $Ball
@onready var arc: Area3D = $Sweep
var elapsed := 0.0
@onready var knockback := HazardKnockback.new(arc)


func _ready() -> void:
	_build()
	_update_enabled()


func _refresh() -> void:
	if is_node_ready():
		_build()


func _update_enabled() -> void:
	knockback.entry_sides.clear()
	visible = enabled
	set_physics_process(enabled and not Engine.is_editor_hint())
	arc.collision_layer = 2 if enabled else 0
	ball.set_deferred("monitoring", enabled)


func _build() -> void:
	$Rope.scale.y = rope_length
	$Ball/Core.scale = Vector3.ONE * hazard_radius * CORE_FRACTION
	var core := SphereShape3D.new()
	core.radius = hazard_radius * CORE_FRACTION
	for area in [ball, arc]:
		for id in area.get_shape_owners():
			area.remove_shape_owner(id)
	_add_shape(ball, core, Transform3D.IDENTITY)

	# Use the same cone and transforms for the visible spikes and contact hulls.
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = hazard_radius * 0.19
	cone.height = hazard_radius * 0.32
	cone.radial_segments = 8
	var hull := cone.create_convex_shape()
	var spikes := MultiMesh.new()
	spikes.transform_format = MultiMesh.TRANSFORM_3D
	spikes.mesh = cone
	spikes.instance_count = TEETH + 2
	for i in spikes.instance_count:
		var orientation := Basis(Vector3.BACK, TAU * i / TEETH)
		if i >= TEETH:
			orientation = Basis(Vector3.RIGHT, PI * 0.5 if i == TEETH else -PI * 0.5)
		var pose := Transform3D(orientation, orientation.y * (hazard_radius - cone.height * 0.5))
		spikes.set_instance_transform(i, pose)
		_add_shape(ball, hull, pose)
	$Ball/Spikes.multimesh = spikes
	_build_sweep()
	_update_pose()


func _add_shape(area: Area3D, shape: Shape3D, pose: Transform3D) -> void:
	var id := area.create_shape_owner(area)
	area.shape_owner_add_shape(id, shape)
	area.shape_owner_set_transform(id, pose)


func _build_sweep() -> void:
	# Enclose short chords of the arc, padding only by the curve-to-chord gap.
	var amplitude := deg_to_rad(swing_angle)
	if is_zero_approx(amplitude):
		var sphere := SphereShape3D.new()
		sphere.radius = hazard_radius
		_add_shape(arc, sphere, Transform3D(Basis.IDENTITY, Vector3.DOWN * rope_length))
		return
	var count := ceili(swing_angle / 5.0)
	var half_step := amplitude / count
	var offset := rope_length * cos(half_step)
	var section := CapsuleShape3D.new()
	section.radius = hazard_radius + rope_length - offset
	section.height = 2.0 * (section.radius + rope_length * sin(half_step))
	for i in count:
		var angle := -amplitude + (2 * i + 1) * half_step
		var center := Vector3(sin(angle), -cos(angle), 0) * offset
		_add_shape(arc, section, Transform3D(Basis(Vector3.BACK, angle - PI * 0.5), center))


func _update_pose() -> void:
	var phase := TAU * (elapsed + phase_offset) / swing_period
	var angle := deg_to_rad(swing_angle) * sin(phase)
	ball.position = Vector3(sin(angle), -cos(angle), 0) * rope_length
	$Rope.position = ball.position * 0.5
	$Rope.rotation.z = angle


func _physics_process(delta: float) -> void:
	var reach := rope_length * sin(deg_to_rad(swing_angle)) + hazard_radius
	var center_side := 1.0 if cos(TAU * (elapsed + phase_offset) / swing_period) >= 0.0 else -1.0
	knockback.track(reach, center_side)
	for player in knockback.entry_sides:
		if ball.overlaps_body(player):
			knockback.hit_player(player, damage, knockback_strength, safety_margin)
	elapsed = fmod(elapsed + delta, swing_period)
	_update_pose()
