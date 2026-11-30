class_name SkillSlotButton extends Button

# --- @onready ---

@onready var skill_image: TextureRect = %SkillImage
@onready var skill_name: Label = %SkillName
@onready var slot_name: Label = %SlotName
@onready var trigger_label: Label = %TriggerLabel

# --- Public ---

func configure(skill: SkillData, rule: SkillSlotData) -> void:
	skill_image.texture = skill.icon_texture if skill != null else null
	skill_name.text = skill.display_name if skill != null else "Не назначен"
	slot_name.text = rule.display_name if rule != null else "Обычная атака"
	trigger_label.text = SkillText.trigger(rule) if rule != null else "Каждый верный ответ"
	accessibility_description = SkillText.behavior(skill) if skill != null else "Выбери навык для этого слота"
