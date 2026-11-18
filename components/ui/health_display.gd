@tool
class_name HealthDisplay extends Backplate

# --- Exports ---

@export var show_value: bool = true

# --- @onready ---

@onready var bar: ProgressBar = %HealthBar
@onready var value_label: Label = %HealthValue

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	value_label.visible = show_value
	# Bars without a number row shrink their white backing to the bar's height.
	reset_size()

# --- Public ---

func display(current: int, maximum: int) -> void:
	bar.max_value = maximum
	bar.value = current
	value_label.text = "%d / %d HP" % [current, maximum]
	tooltip_text = value_label.text if show_value else ""
