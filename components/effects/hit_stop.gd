class_name HitStop extends Node

# --- Exports ---

@export_range(0.0, 0.12) var duration: float = 0.06
@export_range(0.01, 1.0) var slowdown: float = 0.05

# --- @onready ---

@onready var recovery: Timer = %Recovery

# --- State ---

var active: bool = false
var _previous_scale: float = 1.0

# --- Lifecycle ---

func _ready() -> void:
	recovery.timeout.connect(_on_recovered)


func _exit_tree() -> void:
	cancel()

# --- Handlers ---

func _on_recovered() -> void:
	cancel()

# --- Public ---

func play() -> void:
	if duration <= 0.0:
		return
	if not active:
		_previous_scale = Engine.time_scale
		Engine.time_scale = _previous_scale * slowdown
		active = true
	# Repeated impacts restart one real-time window, never multiply the slowdown.
	recovery.start(duration)


func cancel() -> void:
	if is_instance_valid(recovery):
		recovery.stop()
	if active:
		Engine.time_scale = _previous_scale
		active = false
