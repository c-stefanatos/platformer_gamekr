extends Node3D

const DamageComponent = preload("res://scripts/components/damage_component.gd")
const SEGMENTS := 9
enum State { IDLE, WARNING, LUNGING, BITING, RETRACTING, COOLDOWN }

@export_range(0.1, 30, 0.1, "or_greater", "suffix:m") var detection_range := 4.0
## Maximum displacement of the head center from its resting position.
@export_range(0.1, 20, 0.1, "or_greater", "suffix:m") var attack_reach := 3.0
@export_range(0, 10, 0.05, "suffix:s") var warning_duration := 0.6
@export_range(0.05, 5, 0.05, "suffix:s") var lunge_duration := 0.25
@export_range(0.01, 5, 0.01, "suffix:s") var bite_duration := 0.2
@export_range(0.05, 5, 0.05, "suffix:s") var retract_duration := 0.5
@export_range(0, 60, 0.1, "or_greater", "suffix:s") var cooldown_duration := 2.0
@export_range(0.3, 10, 0.05, "suffix:m") var idle_height := 1.25
@export_range(0.1, 3, 0.05, "suffix:m") var head_radius := 0.55
@export_range(1, 10, 1, "or_greater") var damage := 1
@export_range(0, 20, 0.1, "suffix:m/s") var knockback_strength := 5.0
@export var enabled := true:
	set(value):
		enabled = value
		if is_node_ready():
			_reset()

@onready var rest := Vector3.UP * maxf(idle_height, head_radius + 0.05)
@onready var head: Node3D = $Visuals/Head
@onready var stem: MultiMesh = $Visuals/Stem.multimesh
var state := State.IDLE
var elapsed := 0.0
var facing := -1.0
var target: CharacterBody3D
var tip: Vector3
var start: Vector3
var destination: Vector3
var bitten := {}
var mouth := 0.0
var sweep := CapsuleShape3D.new()
var wall_query := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = head_radius
	wall_query.shape = sphere
	head.scale = Vector3.ONE * head_radius
	stem.instance_count = SEGMENTS
	var extent := attack_reach + head_radius
	var bottom := maxf(0.0, rest.y - extent)
	var top := rest.y + extent
	$Danger/Shape.shape.size = Vector3(extent * 2, top - bottom, head_radius * 2)
	$Danger/Shape.position = Vector3.UP * (top + bottom) * 0.5
	_reset()


func _reset() -> void:
	$Danger.collision_layer = 2 if enabled else 0
	$Visuals.visible = enabled
	set_physics_process(enabled)
	target = null
	tip = rest
	mouth = 0.0
	_enter(State.IDLE)
	_pose()


func _enter(next: State) -> void:
	state = next
	start = tip
	elapsed = 0.0


func _player_rids(players: Array[Node]) -> Array[RID]:
	var excluded: Array[RID] = []
	for body in players:
		if body is CharacterBody3D:
			excluded.append(body.get_rid())
	return excluded


func _nearest_player() -> CharacterBody3D:
	var nearest: CharacterBody3D
	var best := detection_range
	var players := get_tree().get_nodes_in_group("players")
	var excluded := _player_rids(players)
	for body in players:
		var candidate := body as CharacterBody3D
		if not candidate:
			continue
		var distance := to_global(rest).distance_to(candidate.global_position)
		if distance > best:
			continue
		var ray := PhysicsRayQueryParameters3D.create(to_global(rest), candidate.global_position, 1, excluded)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			nearest = candidate
			best = distance
	return nearest


func _begin_lunge() -> void:
	if not is_instance_valid(target):
		_enter(State.RETRACTING)
		return
	# Take a single snapshot. Neither the target nor another player can steer the bite.
	var aim := to_local(target.global_position)
	aim.z = 0.0
	aim.y = maxf(aim.y, head_radius + 0.03)
	destination = rest + (aim - rest).limit_length(attack_reach)
	target = null
	bitten.clear()
	_enter(State.LUNGING)


func _physics_process(delta: float) -> void:
	elapsed += delta
	match state:
		State.IDLE:
			tip = rest + Vector3(0.06 * sin(elapsed * 2.2), 0.035 * sin(elapsed * 3.1), 0)
			target = _nearest_player()
			if target:
				facing = -1.0 if to_local(target.global_position).x < 0 else 1.0
				_enter(State.WARNING)
		State.WARNING:
			var progress := smoothstep(0.0, maxf(warning_duration, 0.001), elapsed)
			mouth = progress
			var pull := Vector3(-facing, 0.35, 0) * minf(0.35, attack_reach * 0.2)
			_move_head(start.lerp(rest + pull, progress))
			if elapsed >= warning_duration:
				_begin_lunge()
		State.LUNGING:
			var previous := tip
			var blocked := _move_head(start.lerp(destination, smoothstep(0.0, lunge_duration, elapsed)))
			_damage_between(previous, tip)
			if blocked or elapsed >= lunge_duration:
				_enter(State.BITING)
		State.BITING:
			mouth = 1.0 - smoothstep(0.0, bite_duration * 0.45, elapsed)
			_damage_between(tip, tip)
			if elapsed >= bite_duration:
				_enter(State.RETRACTING)
		State.RETRACTING:
			var progress := smoothstep(0.0, retract_duration, elapsed)
			tip = start.lerp(rest, progress)
			mouth = move_toward(mouth, 0.0, delta / retract_duration)
			if elapsed >= retract_duration:
				_enter(State.COOLDOWN)
		State.COOLDOWN:
			if elapsed >= cooldown_duration:
				_enter(State.IDLE)
	_pose()


# Sweep the head against solids, excluding players so contact never blocks the attack.
func _move_head(goal: Vector3) -> bool:
	wall_query.exclude = _player_rids(get_tree().get_nodes_in_group("players"))
	wall_query.transform = Transform3D(Basis.IDENTITY, to_global(tip))
	wall_query.motion = to_global(goal) - to_global(tip)
	var fraction := get_world_3d().direct_space_state.cast_motion(wall_query)[0]
	tip = tip.lerp(goal, fraction)
	return fraction < 1.0


func _damage_between(previous: Vector3, current: Vector3) -> void:
	# A capsule covers the head's travel between ticks, including very fast lunges.
	var motion := current - previous
	sweep.radius = head_radius
	sweep.height = head_radius * 2.0 + motion.length()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sweep
	var rotation_z := atan2(-motion.x, motion.y) if not motion.is_zero_approx() else 0.0
	query.transform = global_transform * Transform3D(Basis(Vector3.BACK, rotation_z), (previous + current) * 0.5)
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		var player := hit.collider as CharacterBody3D
		if not player or not player.is_in_group("players") or bitten.has(player.get_instance_id()):
			continue
		var receiver := player.get_node_or_null("DamageComponent") as DamageComponent
		var side := signf(player.global_position.x - global_position.x)
		if receiver and receiver.take_damage(damage, facing if is_zero_approx(side) else side, knockback_strength):
			bitten[player.get_instance_id()] = true


# All placeholder animation is driven by the head center and jaw opening.
func _pose() -> void:
	head.position = tip
	head.rotation.y = PI if facing < 0 else 0.0
	$Visuals/Head/Upper.rotation.z = 0.06 + mouth * 0.72
	$Visuals/Head/Lower.rotation.z = -0.06 - mouth * 0.72
	var control := Vector3.UP * maxf(rest.y, tip.y) * 0.72
	var last := Vector3.ZERO
	for i in SEGMENTS:
		var t := float(i + 1) / SEGMENTS
		var point := control * (2.0 * t * (1.0 - t)) + tip * t * t
		var segment := point - last
		var basis_z := Basis(Vector3.BACK, atan2(-segment.x, segment.y))
		basis_z = basis_z.scaled_local(Vector3(1, segment.length() + 0.035, 1))
		stem.set_instance_transform(i, Transform3D(basis_z, (last + point) * 0.5))
		last = point
