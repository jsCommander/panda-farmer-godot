@tool
class_name StatusBadge extends Backplate

# --- @onready ---

@onready var icon: TextureRect = %Icon
@onready var amount: Label = %Amount

# --- Public ---

func configure(texture: Texture2D) -> void:
	icon.texture = texture


func display(value: int) -> void:
	visible = value > 0
	amount.text = str(value)
