@tool
extends "res://scripts/hazards/spikes.gd"

enum ActivationMode { PERIODIC, PROXIMITY }
enum State { HIDDEN, WARNING, EXTENDING, ACTIVE, RETRACTING }

const HazardKnockback = preload("res://scripts/hazards/hazard_knockback.gd")
const DEPTH := 3.8
const TIP_FRACTION := 0.16

@export var activation_mode: ActivationMode = ActivationMode.PERIODIC
@export_range(0, 60, 0.05, "or_greater", "suffix:s") var initial_delay := 1.0
@export_range(0, 60, 0.05, "or_greater", "suffix:s") var hidden_duration := 2.5
@export_range(0.01, 10, 0.01, "or_greater", "suffix:s") var warning_duration := 0.6
@export_range(0.01, 10, 0.01, "or_greater", "suffix:s") var extend_duration := 0.15
@export_range(0.01, 60, 0.01, "or_greater", "suffix:s") var active_duration := 1.5
@export_range(0.01, 10, 0.01, "or_greater", "suffix:s") var retract_duration := 0.4
## Horizontal distance on each side of the trap center.
@export_range(0.1, 30, 0.1, "or_greater", "suffix:m") var activation_distance := 3.0:
	set(value):
		activation_distance = value
		_refresh()
@export_range(0.1, 5, 0.05, "or_greater", "suffix:m") var spike_height := 0.65:
	set(value):
		spike_height = value
		_refresh()
@export_range(0.1, 30, 0.1, "or_greater", "suffix:m") var trap_width := 1.8:
	set(value):
		trap_width = value
		_refresh()
@export_range(1, 10, 1, "or_greater") var damage := 1
@export_range(0, 20, 0.1, "suffix:m/s") var knockback_strength := 5.0
## Horizontal clearance beyond the trap edge and the player's capsule.
@export_range(0, 5, 0.05, "or_greater", "suffix:m") var safety_margin := 0.5
@export var enabled := true:
	set(value):
		enabled = value
		if is_node_ready():
			_reset_cycle()

@onready var knockback := HazardKnockback.new(self)
var state := State.HIDDEN
var remaining := 0.0
var exposure := 0.0
var query := PhysicsShapeQueryParameters3D.new()
var hull := ConvexPolygonShape3D.new()


func _validate_property(property: Dictionary) -> void:
	# Strip width and exposed height replace the static trap's tooth dimensions.
	if property.name in [&"spike_size", &"damage_amount"]:
		property.usage = PROPERTY_USAGE_NONE


func _ready() -> void:
	super()
	if not Engine.is_editor_hint():
		$Proximity.body_entered.connect(_on_entry)
	_reset_cycle()


func _reset_cycle() -> void:
	knockback.entry_sides.clear()
	state = State.HIDDEN
	remaining = initial_delay
	_set_exposure(0.0)
	set_physics_process(enabled and not Engine.is_editor_hint())


func _build() -> void:
	# The inherited area tracks approach sides and excludes the full footprint
	# from safe spawns, including when no teeth are exposed.
	var size := Vector3(trap_width, spike_height, DEPTH)
	local_bounds = AABB(Vector3(-trap_width * 0.5, 0, -DEPTH * 0.5), size)
	$Footprint.shape.size = size
	$Footprint.position.y = spike_height * 0.5
	$Base.mesh.size = Vector3(trap_width, 0.025, DEPTH)
	$Proximity/Zone.shape.size = Vector3(activation_distance * 2.0, 4.0, DEPTH)

	var teeth := MultiMesh.new()
	teeth.transform_format = MultiMesh.TRANSFORM_3D
	var prism := PrismMesh.new()
	prism.size = Vector3(trap_width / spike_count, spike_height, DEPTH)
	teeth.mesh = prism
	teeth.instance_count = spike_count
	$Teeth.multimesh = teeth
	query.shape = hull
	query.collision_mask = collision_mask
	_set_exposure(exposure, true)


func _on_entry(body: Node3D) -> void:
	if enabled and activation_mode == ActivationMode.PROXIMITY and state == State.HIDDEN:
		if body.is_in_group("players"):
			_begin_warning()


func _begin_warning() -> void:
	state = State.WARNING
	remaining = warning_duration


func _physics_process(delta: float) -> void:
	# The activation zone is wider than the actual spike footprint.
	knockback.track(trap_width * 0.5)
	if state == State.HIDDEN and activation_mode == ActivationMode.PROXIMITY:
		return
	remaining -= delta
	if remaining <= 0.000001:
		match state:
			State.HIDDEN:
				_begin_warning()
			State.WARNING:
				state = State.EXTENDING
				remaining = extend_duration
			State.EXTENDING:
				state = State.ACTIVE
				remaining = active_duration
			State.ACTIVE:
				state = State.RETRACTING
				remaining = retract_duration
			State.RETRACTING:
				state = State.HIDDEN
				remaining = hidden_duration

	match state:
		State.HIDDEN:
			_set_exposure(0.0)
		State.WARNING:
			var elapsed := warning_duration - remaining
			var shake := sin(elapsed * 56.0) * 0.025 * remaining / warning_duration
			_set_exposure((TIP_FRACTION + shake) * smoothstep(0.0, 0.1, elapsed))
		State.EXTENDING:
			_set_exposure(lerpf(TIP_FRACTION, 1.0, 1.0 - remaining / extend_duration))
		State.ACTIVE:
			_set_exposure(1.0)
		State.RETRACTING:
			_set_exposure(smoothstep(0.0, retract_duration, remaining))
	if state == State.EXTENDING or state == State.ACTIVE:
		_damage_contacts()


func _set_exposure(fraction: float, force := false) -> void:
	if not force and exposure == fraction:
		return
	exposure = fraction
	var teeth: MultiMesh = $Teeth.multimesh
	# Only draw the triangular portion above the surface. Its width shrinks
	# with height, keeping the slope constant without clipping through floors.
	teeth.visible_instance_count = spike_count if fraction > 0 else 0
	if fraction <= 0:
		return
	var pitch := trap_width / spike_count
	var height := spike_height * fraction
	var tooth_basis := Basis.from_scale(Vector3(fraction, fraction, 1.0))
	for i in spike_count:
		var x := (i + 0.5) * pitch - trap_width * 0.5
		teeth.set_instance_transform(i, Transform3D(tooth_basis, Vector3(x, height * 0.5, 0)))
	if state == State.EXTENDING or state == State.ACTIVE:
		var half := pitch * fraction * 0.5
		var z := DEPTH * 0.5
		hull.points = PackedVector3Array([
			Vector3(-half, 0, z), Vector3(half, 0, z), Vector3(0, height, z),
			Vector3(-half, 0, -z), Vector3(half, 0, -z), Vector3(0, height, -z),
		])


func _damage_contacts() -> void:
	var space := get_world_3d().direct_space_state
	var pitch := trap_width / spike_count
	for i in spike_count:
		var x := (i + 0.5) * pitch - trap_width * 0.5
		query.transform = global_transform.translated_local(Vector3.RIGHT * x)
		for hit in space.intersect_shape(query):
			var body := hit.collider as CharacterBody3D
			if not body or not body.is_in_group("players"):
				continue
			knockback.hit_player(body, damage, knockback_strength, safety_margin)
