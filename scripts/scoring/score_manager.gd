extends Node

signal score_changed(points: int)
signal elapsed_changed(seconds: int)
signal points_awarded(category: String, points: int)
signal attempt_completed(level_id: String, score: int, stars: int, seconds: float)

const Rules = preload("res://scripts/scoring/score_rules.gd")

var best_scores: Dictionary[String, int] = {}
var best_stars: Dictionary[String, int] = {}
var lifetime_score := 0

var level_id := ""
var current_score := 0
var elapsed_time := 0.0
var stars := 0
var took_damage := false
var breakdown: Dictionary[String, int] = {}
var active := false
var _rules: Rules
var _coop := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_process(false)
	get_node("/root/CoinManager").coin_collected.connect(_on_coin_collected)


func start_attempt(id: String, rules: Rules, coop := false) -> void:
	level_id = id
	_rules = rules
	_coop = coop
	took_damage = false
	stars = 0
	current_score = 0
	elapsed_time = 0.0
	breakdown = {"gold": 0, "special": 0, "basic": 0, "advanced": 0,
		"completion": 0, "hearts": 0, "no_damage": 0, "time": 0}
	active = true
	set_process(true)
	score_changed.emit(0)
	elapsed_changed.emit(0)


func _process(delta: float) -> void:
	var previous := int(elapsed_time)
	elapsed_time += delta
	if int(elapsed_time) != previous:
		elapsed_changed.emit(int(elapsed_time))


func record_damage() -> void:
	if active:
		took_damage = true


func _on_coin_collected(_value: int, _world: String, _id: String, special: bool, _first: bool) -> void:
	if active:
		_award("special" if special else "gold", _rules.special_coin if special else _rules.gold_coin)


## Call once on defeat, independently of any coin drops.
func enemy_defeated(advanced := false) -> void:
	if active:
		_award("advanced" if advanced else "basic", _rules.advanced_enemy if advanced else _rules.basic_enemy)


func _award(category: String, points: int) -> void:
	breakdown[category] += points
	current_score += points
	points_awarded.emit(category, points)
	score_changed.emit(current_score)


func discard_attempt() -> void:
	if not active:
		return
	active = false
	set_process(false)
	current_score = 0
	breakdown.clear()
	score_changed.emit(0)


func complete_attempt(eligible_hearts: int) -> bool:
	if not active:
		return false
	# Close the attempt before emitting any reward signals.
	active = false
	set_process(false)
	_award("completion", _rules.completion)
	_award("hearts", maxi(eligible_hearts, 0) * _rules.remaining_heart)
	if not took_damage:
		_award("no_damage", _rules.no_damage)
	_award("time", _rules.time_bonus(elapsed_time))
	stars = _rules.stars_for(current_score, _coop)
	best_scores[level_id] = maxi(best_scores.get(level_id, 0), current_score)
	best_stars[level_id] = maxi(best_stars.get(level_id, 0), stars)
	lifetime_score += current_score
	attempt_completed.emit(level_id, current_score, stars, elapsed_time)
	return true
