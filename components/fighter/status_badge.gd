class_name StatusBadge extends Control

# --- Constants ---

const DURATION_MATERIAL: ShaderMaterial = preload("res://resources/status_duration.tres")
const TICK_DURATION: float = 0.18

# --- Signals ---

signal expired

# --- @onready ---

@onready var icon: TextureRect = %Icon
@onready var background: ColorRect = %Background

# --- State ---

var duration_material: ShaderMaterial
var _duration_motion: Tween
var _progress: float = 1.0
var _expiring: bool = false
var _configured: bool = false

# --- Lifecycle ---

func _ready() -> void:
	duration_material = DURATION_MATERIAL.duplicate()
	background.material = duration_material

# --- Public ---

func configure(texture: Texture2D) -> void:
	icon.texture = texture


func display(value: int, total: int) -> void:
	if value <= 0:
		reset()
		return
	display_duration(value, total)


func display_duration(remaining: int, total: int) -> void:
	var progress: float = clampf(float(remaining) / maxi(1, total), 0.0, 1.0)
	tooltip_text = ""
	show()
	if not _configured:
		duration_material.set_shader_parameter("progress", progress)
		_configured = true
	elif not is_equal_approx(progress, _progress):
		_animate_duration(progress)
	_progress = progress


func reset() -> void:
	if _duration_motion != null:
		_duration_motion.kill()
	_configured = false
	_expiring = false
	_progress = 1.0
	hide()


func expire() -> void:
	if _expiring:
		return
	_expiring = true
	_progress = 0.0
	_animate_duration(0.0)
	_duration_motion.tween_callback(expired.emit)


# --- Private ---

func _animate_duration(progress: float) -> void:
	if _duration_motion != null:
		_duration_motion.kill()
	_duration_motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_duration_motion.tween_property(duration_material, "shader_parameter/progress", progress, TICK_DURATION)
