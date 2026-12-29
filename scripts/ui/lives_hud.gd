extends CanvasLayer

const CoinManagerScript = preload("res://scripts/collectibles/coin_manager.gd")
const LivesComponent = preload("res://scripts/components/lives_component.gd")
const AVAILABLE := Color("#ff4055")
const LOST := Color("#858891")
const OUTLINE := Color("#291d29")

@export var lives_component: LivesComponent
var heart := PackedVector2Array([
	Vector2(14, 5), Vector2(18, 1), Vector2(24, 1), Vector2(28, 5),
	Vector2(28, 12), Vector2(14, 26), Vector2(0, 12), Vector2(0, 5),
	Vector2(4, 1), Vector2(10, 1),
])
var outline := heart + PackedVector2Array([heart[0]])
@onready var hearts: Control = $Hearts


func _ready() -> void:
	var scores := get_node("/root/ScoreManager")
	scores.score_changed.connect(_update_score)
	scores.elapsed_changed.connect(_update_time)
	_update_score(scores.current_score)
	_update_time(int(scores.elapsed_time))
	var manager := get_node_or_null("/root/CoinManager") as CoinManagerScript
	$Wallet.visible = manager != null
	if manager:
		manager.balance_changed.connect(_update_balance)
		_update_balance(manager.wallet_balance)
	if not lives_component:
		return
	hearts.draw.connect(_draw_hearts)
	lives_component.lives_changed.connect(_refresh)
	_refresh(lives_component.current_lives)


func _update_score(points: int) -> void:
	$Stats/Score.text = "Score %d" % points


func _update_time(seconds: int) -> void:
	$Stats/Time.text = "Time %02d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _refresh(count: int) -> void:
	hearts.size.x = 36.0 * maxi(count, lives_component.starting_lives)
	$Wallet.position = hearts.position + Vector2(hearts.size.x + 38, -2)
	hearts.queue_redraw()


func _update_balance(balance: int) -> void:
	$Wallet.text = str(balance)


func _draw_hearts() -> void:
	if $Wallet.visible:
		_draw_coin()
	var count := lives_component.current_lives
	_draw_lives(count)


func _draw_coin() -> void:
	var center := Vector2(hearts.size.x + 18, 13)
	hearts.draw_circle(center, 13, OUTLINE)
	hearts.draw_circle(center, 11, Color("#ffb51c"))
	hearts.draw_arc(center, 8, 0, TAU, 24, Color("#fff09a"), 2, true)


func _draw_lives(count: int) -> void:
	for index in maxi(count, lives_component.starting_lives):
		hearts.draw_set_transform(Vector2(index * 36, 0))
		hearts.draw_colored_polygon(heart, AVAILABLE if index < count else LOST)
		hearts.draw_polyline(outline, OUTLINE, 2.5, true)
		hearts.draw_rect(Rect2(5, 5, 5, 3), Color(1, 1, 1, 0.6))
