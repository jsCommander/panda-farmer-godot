class_name SkillEffectRow extends PanelContainer

# --- @onready ---

@onready var effect_icon: TextureRect = %EffectIcon
@onready var formula: SkillParameter = %Formula
@onready var description: Label = %Description

# --- Public ---

func configure(parameter: Dictionary) -> void:
	effect_icon.texture = parameter.effect_icon
	effect_icon.visible = effect_icon.texture != null
	formula.configure({"icon": parameter.icon, "value": parameter.formula,
		"meaning": parameter.meaning, "effect_id": parameter.effect_id, "metric": parameter.metric})
	description.text = parameter.details
	accessibility_name = parameter.meaning
	set_meta("effect_id", parameter.effect_id)
