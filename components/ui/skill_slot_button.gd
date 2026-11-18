class_name SkillSlotButton extends Button


func configure(skill: SkillData, rule: SkillSlotData) -> void:
	%SkillImage.texture = skill.icon_texture
	%SkillName.text = skill.display_name
	%SlotName.text = rule.display_name
	%TriggerLabel.text = SkillText.trigger(rule)
	tooltip_text = SkillText.behavior(skill)
