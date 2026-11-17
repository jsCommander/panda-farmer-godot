class_name SkillSlotButton extends Button


func configure(skill: SkillData, rule: SkillSlotData) -> void:
	%SkillImage.texture = skill.icon_texture
	%SkillName.text = skill.display_name
	%SlotName.text = rule.display_name
	match rule.kind:
		Constants.SkillKind.ATTACK:
			%TriggerLabel.text = "Каждые %d верных ответа" % rule.threshold
		Constants.SkillKind.SUPPORT:
			%TriggerLabel.text = "Каждые %d ошибки" % rule.threshold
		Constants.SkillKind.ULTIMATE:
			%TriggerLabel.text = "%d верных ответов подряд" % rule.threshold
	tooltip_text = skill.description
