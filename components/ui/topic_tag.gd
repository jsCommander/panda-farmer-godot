@tool
class_name TopicTag extends Backplate

# --- @onready ---

@onready var text_label: Label = %Text

# --- Public ---

func configure(text: String) -> void:
	text_label.text = text
