class_name CoinFlight extends Node2D

# --- Constants ---

const COIN: Texture2D = preload("res://assets/battle/icons/rough/coin.png")
const AMOUNT_FONT: Font = preload("res://resources/fonts/inter_semibold.tres")
# --- Signals ---

signal arrived

# --- State ---
var _flights: Array[Dictionary] = []


# --- Lifecycle ---

func _process(delta: float) -> void:
	for flight: Dictionary in _flights:
		flight.time += delta
		if flight.time >= 0.6:
			arrived.emit()
	_flights = _flights.filter(func(flight: Dictionary) -> bool: return flight.time < 0.6)
	queue_redraw()


func _draw() -> void:
	for flight: Dictionary in _flights:
		var t: float = clampf(flight.time / 0.6, 0, 1)
		var point: Vector2 = flight.start.lerp(flight.end, t * t)
		point.y -= sin(t * PI) * 140
		var scale_x: float = 0.45 + absf(cos(t * TAU * 2)) * 0.55
		draw_texture_rect(COIN, Rect2(point - Vector2(26 * scale_x, 26), Vector2(52 * scale_x, 52)), false)
		if t < 0.65:
			draw_string(AMOUNT_FONT, point + Vector2(28, -12), "+%d" % flight.amount,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("9b691b"))


# --- Public ---

func launch(origin: Vector2, target: Vector2, amount: int) -> void:
	_flights.append({"start": origin, "end": target, "amount": amount, "time": 0.0})


func cancel() -> void:
	_flights.clear()
	queue_redraw()
