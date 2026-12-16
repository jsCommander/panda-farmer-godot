class_name ChargePips extends Control

# --- Constants ---

const SPARK: Texture2D = preload("res://assets/battle/effects/particles/library_spark.png")
const STEP: float = 49.0
const FLARE_TIME: float = 0.62
const IGNITION_INTERVAL: float = 0.12

# --- State ---

var _charges: int = 0
var _time: float = 0.0
var _ignited: PackedFloat32Array = PackedFloat32Array([-9, -9, -9, -9, -9])

# --- Lifecycle ---

func _process(delta: float) -> void:
	_time += delta
	if _charges > 0 and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	for index: int in ForestTrial.MAX_CHARGES:
		var point: Vector2 = Vector2(size.x * 0.5, 25.0 + STEP * index)
		draw_circle(point + Vector2(0, 3), 20.0, Color("#241423"), true, -1.0, true)
		draw_circle(point, 19.0, Color("#886044"), true, -1.0, true)
		draw_circle(point, 16.0, Color("#2d2634"), true, -1.0, true)
		draw_circle(point, 12.0, Color("#1b1925"), true, -1.0, true)
		if index < _charges and _time >= _ignited[index]:
			_draw_ember(point, index)


# --- Public ---

func display(charges: int) -> void:
	if charges == _charges:
		return
	for index: int in range(_charges, charges):
		_ignited[index] = _time + IGNITION_INTERVAL * (index - _charges)
	_charges = charges
	accessibility_name = "Заряды навыков: %d из %d" % [charges, ForestTrial.MAX_CHARGES]
	queue_redraw()


# --- Private ---

func _draw_ember(point: Vector2, index: int) -> void:
	var age: float = maxf(0.0, _time - _ignited[index])
	var flare: float = 1.0 - smoothstep(0.0, FLARE_TIME, age)
	var flicker: float = 0.5 + 0.5 * sin(_time * 7.0 + index * 1.9)
	var strength: float = 0.8 + flicker * 0.2
	for ring: int in range(5, 0, -1):
		draw_circle(point, 17.0 + ring * (2.1 + flare * 2.0), Color(1.0, 0.37, 0.12, (0.15 + flare * 0.12) * strength / ring), true, -1.0, true)
	draw_circle(point, 16.0 + flare * 2.0, Color("#ffb452"), true, -1.0, true)
	draw_circle(point, 13.0, Color("#ed622b"), true, -1.0, true)
	draw_circle(point + Vector2(0, -1), 9.0, Color("#ffad3f"), true, -1.0, true)
	draw_circle(point + Vector2(-4, -5), 4.0, Color("#fff1ac"), true, -1.0, true)
	for particle: int in range(3):
		var phase: float = fposmod(_time * 1.6 + index * 0.33 + particle / 3.0, 1.0)
		var drift: Vector2 = Vector2(sin(phase * PI + particle * 2.4) * 13.0, -6.0 - phase * 25.0)
		var extent: float = 5.0 + flare * 6.0
		var bounds: Rect2 = Rect2(point + drift - Vector2.ONE * extent * 0.5, Vector2.ONE * extent)
		draw_texture_rect(SPARK, bounds, false, Color(1.0, 0.79, 0.32, (1.0 - phase) * strength))
