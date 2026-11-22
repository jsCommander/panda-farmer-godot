@tool
class_name SkillParameter extends HBoxContainer

# --- Exports ---

@export_range(16, 128) var icon_size: int = 32:
	set(value):
		icon_size = value
		_update_presentation()
@export_range(16, 72) var value_font_size: int = 28:
	set(value):
		value_font_size = value
		_update_presentation()

# --- @onready ---

@onready var icon: TextureRect = %Icon
@onready var parameter_value: Label = %ParameterValue

# --- Lifecycle ---

func _ready() -> void:
	_update_presentation()

# --- Public ---

func configure(parameter: Dictionary) -> void:
	icon.texture = parameter.icon
	icon.visible = icon.texture != null
	parameter_value.text = parameter.value
	parameter_value.accessibility_name = parameter.meaning
	tooltip_text = parameter.meaning
	set_meta("effect_id", parameter.effect_id)
	set_meta("metric", parameter.metric)

# --- Private ---

func _update_presentation() -> void:
	if not is_instance_valid(icon) or not is_instance_valid(parameter_value):
		return
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
	parameter_value.add_theme_font_size_override("font_size", value_font_size)
