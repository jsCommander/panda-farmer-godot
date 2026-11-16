class_name SkillSlotButton extends Button


func configure(skill: SkillData, rule: SkillSlotData) -> void:
	%SkillImage.texture = skill.icon_texture
	%SkillName.text = skill.display_name
	%SlotName.text = rule.display_name
	match rule.kind:
		Constants.SkillKind.ATTACK:
			%TriggerLabel.text = "После %d верных ответов.\nНе обязательно подряд." % rule.threshold
		Constants.SkillKind.SUPPORT:
			%TriggerLabel.text = "После %d ошибок.\nНе обязательно подряд." % rule.threshold
		Constants.SkillKind.ULTIMATE:
			%TriggerLabel.text = "После %d верных ответов подряд.\nОшибка сбрасывает серию." % rule.threshold
	tooltip_text = "%s\n%s\n\n%s" % [skill.display_name, %TriggerLabel.text, skill.description]
