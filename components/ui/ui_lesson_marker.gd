extends Node2D

# --- @onready ---

@onready var arrow: Sprite2D = %Arrow
@onready var ring: Sprite2D = %Ring

# --- State ---

var target: WalkArea.Place = WalkArea.Place.NONE
var _room: WalkArea

# --- Lifecycle ---

func _ready() -> void:
	set_process(false)
	hide()
	var blink: Tween = create_tween().set_ignore_time_scale(true).set_loops()
	blink.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	blink.tween_property(arrow, "position:y", -18.0, 0.46)
	blink.parallel().tween_property(arrow, "modulate:a", 0.52, 0.46)
	blink.tween_property(arrow, "position:y", 0.0, 0.46)
	blink.parallel().tween_property(arrow, "modulate:a", 1.0, 0.46)


func _process(_delta: float) -> void:
	_track()

# --- Public ---

func point_at(room: WalkArea, place: WalkArea.Place) -> void:
	_room = room
	target = place
	visible = target != WalkArea.Place.NONE
	set_process(visible)
	if visible:
		ring.visible = target == WalkArea.Place.MAGIC
		_track()

# --- Private ---

func _track() -> void:
	var center: Vector2 = _room.screen_point(target)
	var radius: float = center.y - _room.screen_point(target, 1.0).y
	position = Vector2(center.x, center.y - radius - 18.0)
	ring.position = center - position
	ring.scale = Vector2.ONE * (radius * 2.85 / ring.texture.get_width())
