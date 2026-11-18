class_name AilmentEffect extends Node2D

# --- State ---

# Persistent body visuals only. Turns/damage are owned by BattleSession, not a timer.
var _burning: bool = false
var _poisoned: bool = false
var _frozen: bool = false
var _time: float = 0.0


# --- Lifecycle ---

func _ready() -> void:
	clear()




func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if _frozen:
		var ice: PackedVector2Array = PackedVector2Array([
			Vector2(-75, -70), Vector2(0, -105), Vector2(75, -70),
			Vector2(88, 55), Vector2(0, 93), Vector2(-88, 55)])
		draw_colored_polygon(ice, Color(0.5, 0.8, 0.95, 0.25))
		ice.append(ice[0])
		draw_polyline(ice, Color(0.76, 0.94, 1, 0.85), 4, true)
		draw_polyline(PackedVector2Array([Vector2(-48, -63), Vector2(-12, -20), Vector2(-30, 20), Vector2(5, 65)]),
			Color(0.9, 0.98, 1, 0.8), 3, true)
		draw_polyline(PackedVector2Array([Vector2(55, -42), Vector2(10, -5), Vector2(37, 30)]),
			Color(0.9, 0.98, 1, 0.7), 3, true)
	if _poisoned:
		draw_circle(Vector2.ZERO, 77, Color(0.4, 0.73, 0.2, 0.1))
		for index: int in 7:
			var phase: float = fmod(_time * 0.65 + index / 7.0, 1.0)
			var point: Vector2 = Vector2(sin(index * 4.2 + _time) * 67, 75 - phase * 155)
			var color: Color = Color(0.48, 0.82, 0.25, sin(phase * PI) * 0.7)
			draw_circle(point, 6 + sin(index + _time * 2) * 2, color)
			draw_arc(point, 9, 0, TAU, 16, Color(color, color.a * 0.5), 2, true)
	if _burning:
		draw_circle(Vector2(0, 20), 80, Color(1, 0.4, 0.1, 0.08))
		for index: int in 5:
			var base: Vector2 = Vector2((index - 2) * 33 + sin(_time * 7 + index) * 5, 72)
			var height: float = 48 + sin(_time * 9 + index * 2) * 18
			var flame: PackedVector2Array = PackedVector2Array([
				base + Vector2(-13, 0), base + Vector2(-16, -24), base + Vector2(-4, -height),
				base + Vector2(7, -32), base + Vector2(15, -12), base + Vector2(10, 0)])
			draw_colored_polygon(flame, Color(1, 0.39, 0.08, 0.8))
			draw_colored_polygon(PackedVector2Array([base + Vector2(-7, 0), base + Vector2(0, -height * 0.55), base + Vector2(7, 0)]),
				Color(1, 0.83, 0.28, 0.9))

# --- Public ---

func display(burn_turns: int, poison_turns: int, freeze_charges: int) -> void:
	_burning = burn_turns > 0
	_poisoned = poison_turns > 0
	_frozen = freeze_charges > 0
	visible = _burning or _poisoned or _frozen
	set_process(visible)
	queue_redraw()


func clear() -> void:
	_time = 0.0
	display(0, 0, 0)
