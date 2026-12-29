@tool
class_name HealthDisplay extends Backplate

# --- @onready ---

@onready var value_label: Label = %HealthValue
@onready var preview: Label = %Preview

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

func show_preview(change: int, show_zero: bool) -> void:
	preview.visible = change != 0 or show_zero
	preview.text = ("+" if change > 0 else "−") + str(absi(change)) if change != 0 else "0"
	preview.add_theme_color_override("font_color", Color("157438") if change > 0 else Color("bd3027"))
	reset_size()


func display(current: int, maximum: int) -> void:
	value_label.text = str(current)
	accessibility_name = "Здоровье: %d из %d" % [current, maximum]
	reset_size()
