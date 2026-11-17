class_name SkillText extends RefCounted


static func facts(skill: SkillData, caster_attack: int = -1) -> String:
	var lines: PackedStringArray = []
	for effect: SkillEffectData in skill.effects:
		var amount: String = str(effect.power)
		if effect.use_attack:
			amount = str(caster_attack) if caster_attack >= 0 else "сила атаки"
		var text: String
		match effect.kind:
			SkillEffectData.Kind.DAMAGE:
				text = "Урон: " + amount
			SkillEffectData.Kind.HEAL:
				text = "Лечение: +%s HP" % amount
			SkillEffectData.Kind.SHIELD:
				text = "Щит: %s урона" % amount
			SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN:
				text = "%s: %s урона · %d ответа" % [effect.display_name, amount, effect.duration]
			SkillEffectData.Kind.WEAKEN:
				text = "Ослабление: −%s к атаке · %d ответа" % [amount, effect.duration]
			SkillEffectData.Kind.FREEZE:
				text = "Заморозка · пропуск атак: %d" % effect.duration
			SkillEffectData.Kind.REFLECT:
				text = "Отражение: %s урона · срабатываний: %d" % [amount, effect.duration]
			SkillEffectData.Kind.HINT:
				text = "Ответов с подсказкой: %d" % effect.duration
		match effect.target:
			SkillEffectData.Target.ALL_OPPONENTS:
				text += " · всем противникам"
			SkillEffectData.Target.DISTRIBUTED_OPPONENTS:
				text += " · распределяется между противниками"
			SkillEffectData.Target.WEAKEST_OPPONENTS:
				text += " · добивает слабых по очереди"
			SkillEffectData.Target.OPPONENT:
				text += " · одной цели"
		if effect.bypass_defense and effect.bypass_armor:
			text += " · игнорирует защиту"
		elif effect.bypass_defense:
			text += " · без врождённой защиты"
		elif effect.bypass_armor:
			text += " · без защиты экипировки"
		if not effect.bypass_armor and effect.armor_piercing > 0:
			text += " · пробитие %d защиты" % effect.armor_piercing
		if effect.requires_wound:
			text += " · только после ранения"
		lines.append(text)
	return "\n".join(lines)


static func trigger(rule: SkillSlotData) -> String:
	match rule.kind:
		Constants.SkillKind.ATTACK:
			return "Каждые %d верных ответа" % rule.threshold
		Constants.SkillKind.SUPPORT:
			return "Каждые %d ошибки" % rule.threshold
	return "%d верных ответов подряд" % rule.threshold
