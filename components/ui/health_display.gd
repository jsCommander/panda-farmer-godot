class_name HealthDisplay extends VBoxContainer

# --- @onready ---

@onready var bar: ProgressBar = %HealthBar
@onready var value_label: Label = %HealthValue

# --- Public ---

func display(current: int, maximum: int) -> void:
	bar.max_value = maximum
	bar.value = current
	value_label.text = "%d / %d HP" % [current, maximum]
