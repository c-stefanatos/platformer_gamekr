extends CanvasLayer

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
	if not lives_component:
		return
	hearts.draw.connect(_draw_hearts)
	lives_component.lives_changed.connect(_refresh)
	_refresh(lives_component.current_lives)


func _refresh(count: int) -> void:
	hearts.size.x = 36.0 * maxi(count, lives_component.starting_lives)
	hearts.queue_redraw()


func _draw_hearts() -> void:
	var count := lives_component.current_lives
	for index in maxi(count, lives_component.starting_lives):
		hearts.draw_set_transform(Vector2(index * 36, 0))
		hearts.draw_colored_polygon(heart, AVAILABLE if index < count else LOST)
		hearts.draw_polyline(outline, OUTLINE, 2.5, true)
		hearts.draw_rect(Rect2(5, 5, 5, 3), Color(1, 1, 1, 0.6))
