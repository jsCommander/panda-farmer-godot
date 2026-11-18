class_name SkillSlotButton extends Button

# --- @onready ---

@onready var skill_image: TextureRect = %SkillImage
@onready var skill_name: Label = %SkillName
@onready var slot_name: Label = %SlotName
@onready var trigger_label: Label = %TriggerLabel

# --- Public ---

func configure(skill: SkillData, rule: SkillSlotData) -> void:
	skill_image.texture = skill.icon_texture
	skill_name.text = skill.display_name
	slot_name.text = rule.display_name
	trigger_label.text = SkillText.trigger(rule)
	tooltip_text = SkillText.behavior(skill)
