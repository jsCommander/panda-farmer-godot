class_name SkillParameter extends HBoxContainer

# --- @onready ---

@onready var icon: TextureRect = %Icon
@onready var parameter_value: Label = %ParameterValue

# --- Public ---

func configure(parameter: Dictionary) -> void:
	icon.texture = parameter.icon
	icon.visible = icon.texture != null
	parameter_value.text = parameter.value
	parameter_value.accessibility_name = parameter.meaning
	tooltip_text = parameter.meaning
	set_meta("effect_id", parameter.effect_id)
	set_meta("metric", parameter.metric)
