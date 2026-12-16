class_name DestinationMarker extends Node2D

# --- Constants ---

const DURATION: float = 0.82
const RING_DELAY: float = 0.15
const RING_TIME: float = 0.55

# --- @onready ---

@onready var arrow: Node2D = %Arrow

# --- State ---

var _elapsed: float = 0.0

# --- Lifecycle ---

func _ready() -> void:
	set_process(false)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= DURATION:
		clear()
		return
	var fade: float = 1.0 - smoothstep(0.42, DURATION, _elapsed)
	arrow.modulate.a = fade
	arrow.position.y = -7.0 - 20.0 * exp(-6.0 * _elapsed) * absf(cos(12.0 * _elapsed))
	queue_redraw()


func _draw() -> void:
	var opacity: float = 1.0 - smoothstep(0.42, DURATION, _elapsed)
	draw_circle(Vector2.ZERO, 4.5, Color(0.82, 1.0, 0.65, opacity), true, -1.0, true)
	for ring: int in range(2):
		var progress: float = (_elapsed - ring * RING_DELAY) / RING_TIME
		if progress >= 0.0 and progress < 1.0:
			var radius: float = lerpf(6.0, 33.0, progress)
			var alpha: float = (1.0 - progress) * 0.95
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(0.13, 0.33, 0.10, alpha), 5.0, true)
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(0.64, 1.0, 0.39, alpha), 2.5, true)


# --- Public ---

func ping(point: Vector2) -> void:
	global_position = point
	_elapsed = 0.0
	arrow.modulate.a = 1.0
	arrow.position.y = -27.0
	show()
	queue_redraw()
	set_process(true)


func clear() -> void:
	hide()
	set_process(false)
