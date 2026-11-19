class_name CheckBadge extends PanelContainer

# --- @onready ---

@onready var marker: Label = %Marker

# --- Public ---

func configure(meaning: String) -> void:
	accessibility_name = meaning
	marker.accessibility_name = meaning
