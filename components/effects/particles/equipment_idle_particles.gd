class_name EquipmentIdleParticles extends Node2D

# --- Constants ---

const SPARK_COUNT: int = 4
const PERIOD: float = 1.9

# --- State ---

var _sparks: Array[Sprite2D] = []
var _spread: Rect2
var _texture_extent: float = 1.0
var _elapsed: float = 0.0

# --- Lifecycle ---

func _ready() -> void:
	for index: int in SPARK_COUNT:
		var spark: Sprite2D = Sprite2D.new()
		add_child(spark)
		_sparks.append(spark)


func _process(delta: float) -> void:
	_elapsed = fposmod(_elapsed + delta, PERIOD)
	_draw_sparks()

# --- Public ---

func configure(texture: Texture2D, spread: Rect2) -> void:
	var size: Vector2 = texture.get_size()
	_spread = spread
	_texture_extent = maxf(size.x, size.y)
	for spark: Sprite2D in _sparks:
		spark.texture = texture
	_draw_sparks()


func set_active(active: bool) -> void:
	visible = active
	set_process(active)

# --- Private ---

func _draw_sparks() -> void:
	for index: int in _sparks.size():
		var spark: Sprite2D = _sparks[index]
		var phase: float = fposmod(_elapsed / PERIOD + float(index) / SPARK_COUNT, 1.0)
		var shimmer: float = sqrt(sin(PI * phase))
		var sway: float = 0.5 + 0.5 * sin(TAU * phase + index * 1.9)
		spark.position = _spread.position + Vector2(sway, 1.0 - phase) * _spread.size
		spark.rotation = 0.28 * sin(TAU * phase + index)
		spark.modulate.a = shimmer
		spark.scale = Vector2.ONE * lerpf(9.0, 20.0 - index * 2.0, shimmer) / _texture_extent
