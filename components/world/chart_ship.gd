class_name ChartShip extends Node2D

# --- @onready ---

@onready var deck: Node2D = %Deck
@onready var panda: MapPanda = %PandaAnchor

# --- State ---

var _clock: float = 0.0
var _moving: bool = false
var _wake: PackedVector2Array = PackedVector2Array()

# --- Lifecycle ---

func _ready() -> void:
	var shade: Sprite2D = GroundedSprite.flat_shadow(168)
	shade.position.y = 64
	add_child(shade)
	move_child(shade, 0)


func _process(delta: float) -> void:
	_clock += delta
	deck.position.y = sin(_clock * 2.8) * 3.5
	deck.rotation = cos(_clock * 2.8) * 0.035
	if _moving or not _wake.is_empty():
		if _moving and (_wake.is_empty() or position.distance_to(_wake[-1]) >= 12.0):
			_wake.append(position)
		if not _moving or _wake.size() > 19:
			_wake.remove_at(0)
		queue_redraw()


func _draw() -> void:
	for i: int in _wake.size():
		var point: Vector2 = _wake[i] - position + Vector2(0, 51)
		draw_circle(point, 3.0 + i * 0.23, Color(1, 1, 0.9, 0.12 + i * 0.04), true, -1, true)

# --- Public ---

func sail(path: PackedVector2Array) -> void:
	_moving = true
	var course: Curve2D = Curve2D.new()
	for i: int in path.size():
		var handle: Vector2 = Vector2.ZERO
		if i > 0 and i < path.size() - 1:
			handle = path[i - 1].direction_to(path[i + 1]) * minf(26.0,
				minf(path[i].distance_to(path[i - 1]), path[i].distance_to(path[i + 1])) * 0.4)
		course.add_point(path[i], -handle, handle)
	var length: float = course.get_baked_length()
	var voyage: Tween = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	voyage.tween_method(_follow.bind(course), 0.0, length, clampf(length / 390.0, 1.15, 4.5))
	await voyage.finished
	position = path[-1]
	_moving = false

# --- Private ---

func _follow(distance: float, course: Curve2D) -> void:
	var next: Vector2 = course.sample_baked(distance)
	if absf(next.x - position.x) > 0.1:
		deck.scale.x = 1.0 if next.x > position.x else -1.0
	position = next
