@tool
class_name HealthDisplay extends Backplate

# --- @onready ---

@onready var value_label: Label = %HealthValue

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	resized.connect(_on_resized)
	reset_size()
	_on_resized()

# --- Handlers ---

func _on_resized() -> void:
	position.x = -size.x * 0.5

# --- Public ---

func display(current: int, maximum: int) -> void:
	value_label.text = str(current)
	tooltip_text = "Здоровье: %d из %d" % [current, maximum]
	accessibility_name = tooltip_text
	reset_size()
