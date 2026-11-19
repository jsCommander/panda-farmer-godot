class_name SkillText extends RefCounted

# --- Constants ---

const EFFECT_ICONS: Dictionary[int, Texture2D] = {
	SkillEffectData.Kind.DAMAGE: preload("res://assets/battle/icons/rough/attack.png"),
	SkillEffectData.Kind.HEAL: preload("res://assets/battle/icons/rough/heart.png"),
	SkillEffectData.Kind.SHIELD: preload("res://assets/battle/icons/rough/defense.png"),
	SkillEffectData.Kind.POISON: preload("res://assets/battle/icons/skills/poison.png"),
	SkillEffectData.Kind.BURN: preload("res://assets/battle/icons/skills/fireball.png"),
	SkillEffectData.Kind.WEAKEN: preload("res://assets/battle/icons/rough/attack.png"),
	SkillEffectData.Kind.FREEZE: preload("res://assets/battle/icons/skills/ice.png"),
	SkillEffectData.Kind.REFLECT: preload("res://assets/battle/icons/skills/thorns.png"),
	SkillEffectData.Kind.HINT: preload("res://assets/battle/icons/skills/renewal.png"),
	SkillEffectData.Kind.MODIFY_STAT: preload("res://assets/battle/icons/rough/defense.png"),
	SkillEffectData.Kind.SUMMON: preload("res://assets/battle/icons/skills/renewal.png"),
}
const TICKS: Texture2D = preload("res://assets/battle/icons/rough/effect_ticks.png")
const CHARGES: Texture2D = preload("res://assets/battle/icons/rough/effect_charges.png")
const PIERCING: Texture2D = preload("res://assets/battle/icons/rough/armor_piercing.png")


# --- Public ---

static func facts(skill: SkillData, caster_attack: int = -1) -> String:
	var lines: PackedStringArray = []
	for effect: SkillEffectData in skill.effects:
		var amount: String = _power(effect, caster_attack)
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
			SkillEffectData.Kind.MODIFY_STAT:
				text = "%s: %s%s · %d ответа" % [stat_name(effect.modified_stat), "+" if effect.modifier_sign > 0 else "−", amount, effect.duration]
			SkillEffectData.Kind.SUMMON:
				text = "Один питомец · 3 формы · затем полное лечение"
		var rules: PackedStringArray = _rules(effect)
		if not rules.is_empty():
			text += " · " + " · ".join(rules)
		lines.append(text)
	return "\n".join(lines)


static func parameters(skill: SkillData, caster_attack: int = -1, stats: Dictionary[int, int] = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for effect: SkillEffectData in skill.effects:
		var amount: String = _power(effect, caster_attack, stats)
		var value: String = amount
		var meaning: String
		var metric: String = "power"
		match effect.kind:
			SkillEffectData.Kind.DAMAGE:
				meaning = "Урон: " + amount
			SkillEffectData.Kind.HEAL:
				value = "+" + amount
				meaning = "Лечение: " + value + " HP"
			SkillEffectData.Kind.SHIELD:
				meaning = "Расходуемый щит: " + amount + " урона"
			SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN:
				meaning = "%s · урон за ответ: %s" % [effect.display_name, amount]
			SkillEffectData.Kind.WEAKEN:
				value = "−" + amount
				meaning = "Снижение атаки: " + amount
			SkillEffectData.Kind.FREEZE:
				value = str(effect.duration)
				metric = "blocked_attacks"
				meaning = "Заморозка · пропуск атак: " + value
			SkillEffectData.Kind.REFLECT:
				meaning = "Отражение · ответный урон: " + amount
			SkillEffectData.Kind.HINT:
				value = str(effect.duration)
				metric = "hint_answers"
				meaning = "Ответов с подсказкой: " + value
			SkillEffectData.Kind.MODIFY_STAT:
				value = ("+" if effect.modifier_sign > 0 else "−") + amount
				meaning = stat_name(effect.modified_stat) + ": " + value
			SkillEffectData.Kind.SUMMON:
				value = "3"
				metric = "pet_forms"
				meaning = "Один питомец · три формы с восстановлением здоровья, затем полное лечение"
		if effect.scaling > 0.0:
			meaning += " · формула: " + _power(effect, -1)
		result.append({"icon": effect.icon_texture if effect.icon_texture != null else EFFECT_ICONS[effect.kind],
			"value": value, "meaning": meaning, "effect_id": effect.id, "metric": metric})
		if effect.kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN, SkillEffectData.Kind.WEAKEN, SkillEffectData.Kind.MODIFY_STAT]:
			result.append({"icon": TICKS, "value": str(effect.duration),
				"meaning": "%s · длительность в ответах: %d" % [effect.display_name, effect.duration],
				"effect_id": effect.id, "metric": "ticks"})
		elif effect.kind == SkillEffectData.Kind.REFLECT:
			result.append({"icon": CHARGES, "value": str(effect.duration),
				"meaning": "Отражение · срабатывания: %d" % effect.duration,
				"effect_id": effect.id, "metric": "charges"})
		if not effect.bypass_armor and effect.armor_piercing > 0:
			result.append({"icon": PIERCING, "value": str(effect.armor_piercing),
				"meaning": "Пробитие защиты экипировки: %d" % effect.armor_piercing,
				"effect_id": effect.id, "metric": "piercing"})
	return result


static func behavior(skill: SkillData) -> String:
	# Describe actions in plain sentences; power, duration and charges belong to parameters().
	var sentences: PackedStringArray = []
	var index: int = 0
	while index < skill.effects.size():
		var effect: SkillEffectData = skill.effects[index]
		var action: String = _action(effect)
		if effect.target == SkillEffectData.Target.OPPONENT:
			if skill.target_rule == Constants.TargetRule.HIGHEST_HEALTH:
				action = action.replace("одному противнику", "врагу с наибольшим здоровьем").replace("одного противника", "врага с наибольшим здоровьем")
			elif skill.target_rule == Constants.TargetRule.LOWEST_HEALTH:
				action = action.replace("одному противнику", "врагу с наименьшим здоровьем").replace("одного противника", "врага с наименьшим здоровьем")
		var details: PackedStringArray = _details(effect)
		if index + 1 < skill.effects.size():
			var next: SkillEffectData = skill.effects[index + 1]
			var follows_hit: bool = effect.kind == SkillEffectData.Kind.DAMAGE and next.kind in [
				SkillEffectData.Kind.HEAL, SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN, SkillEffectData.Kind.WEAKEN]
			var follows_heal: bool = effect.kind == SkillEffectData.Kind.HEAL and next.kind == SkillEffectData.Kind.HINT
			if follows_hit or follows_heal:
				var continuation: String = _action(next, next.target == effect.target)
				action += " и " + continuation.left(1).to_lower() + continuation.substr(1)
				details.append_array(_details(next))
				index += 1
		sentences.append(action + ".")
		sentences.append_array(details)
		index += 1
	return " ".join(sentences)


static func stat_name(stat: Constants.CombatStat) -> String:
	match stat:
		Constants.CombatStat.STRENGTH:
			return "Сила"
		Constants.CombatStat.MAGIC:
			return "Магия"
		Constants.CombatStat.SUMMONING:
			return "Призыв"
		Constants.CombatStat.DEFENSE:
			return "Защита"
		Constants.CombatStat.OUTGOING_DAMAGE:
			return "Наносимый урон"
		Constants.CombatStat.DOT_VULNERABILITY:
			return "Уязвимость к яду и ожогу"
	return "Стат"


static func stat_icon(stat: Constants.CombatStat) -> Texture2D:
	match stat:
		Constants.CombatStat.MAGIC:
			return preload("res://assets/battle/icons/skills/common/magic.png")
		Constants.CombatStat.SUMMONING:
			return preload("res://assets/battle/icons/skills/common/summoning.png")
		Constants.CombatStat.DEFENSE:
			return preload("res://assets/battle/icons/skills/common/defense_down.png")
		Constants.CombatStat.DOT_VULNERABILITY:
			return preload("res://assets/battle/icons/skills/common/dot_vulnerability.png")
	return EFFECT_ICONS[SkillEffectData.Kind.DAMAGE]


static func trigger(rule: SkillSlotData) -> String:
	match rule.kind:
		Constants.SkillKind.ATTACK:
			return "Заряд: %d верных ответа" % rule.threshold
		Constants.SkillKind.SUPPORT:
			return "Заряд: %d ошибки" % rule.threshold
	return "Заряд: %d верных ответов подряд" % rule.threshold


# --- Private ---

static func _action(effect: SkillEffectData, same_target: bool = false) -> String:
	var recipient: String = "одного противника"
	var to_recipient: String = "одному противнику"
	if effect.target == SkillEffectData.Target.ALL_OPPONENTS:
		recipient = "всех противников"
		to_recipient = "всем противникам"
	elif effect.target == SkillEffectData.Target.SELF:
		recipient = "себя"
		to_recipient = "себе"
	elif effect.target == SkillEffectData.Target.PET:
		recipient = "питомца"
		to_recipient = "питомцу"
	match effect.kind:
		SkillEffectData.Kind.DAMAGE:
			if effect.target == SkillEffectData.Target.ALL_OPPONENTS:
				return "Бьёт всех врагов"
			if effect.target == SkillEffectData.Target.DISTRIBUTED_OPPONENTS:
				return "Бьёт живых противников по очереди, распределяя между ними урон"
			if effect.target == SkillEffectData.Target.WEAKEST_OPPONENTS:
				return "Бьёт врага с наименьшим здоровьем"
			return "Наносит урон " + to_recipient
		SkillEffectData.Kind.HEAL:
			return "Восстанавливает %s здоровье" % to_recipient
		SkillEffectData.Kind.SHIELD:
			return "Даёт %s щит, который поглощает урон и ломается" % to_recipient
		SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN, SkillEffectData.Kind.WEAKEN:
			var verb: String = "Отравляет"
			if effect.kind == SkillEffectData.Kind.BURN:
				verb = "Поджигает"
			elif effect.kind == SkillEffectData.Kind.WEAKEN:
				verb = "Ослабляет"
			if effect.requires_wound:
				if effect.target == SkillEffectData.Target.ALL_OPPONENTS:
					return verb + " тех, кого ранит"
				return verb + (" его" if same_target else " противника") + ", если удар отнял здоровье"
			return verb + " " + recipient
		SkillEffectData.Kind.FREEZE:
			return "Замораживает нападающих и отменяет их удары"
		SkillEffectData.Kind.REFLECT:
			return "Бьёт в ответ, когда враг атакует"
		SkillEffectData.Kind.HINT:
			return "Показывает правильный ответ на вопрос"
		SkillEffectData.Kind.MODIFY_STAT:
			if effect.modified_stat == Constants.CombatStat.OUTGOING_DAMAGE:
				return "%s урон %s" % ["Повышает" if effect.modifier_sign > 0 else "Снижает", recipient]
			if effect.modified_stat == Constants.CombatStat.DOT_VULNERABILITY:
				return "%s %s к яду и ожогу" % ["Делает уязвимее" if effect.modifier_sign > 0 else "Защищает", recipient]
			return "%s %s у %s" % ["Повышает" if effect.modifier_sign > 0 else "Снижает",
				stat_name(effect.modified_stat).to_lower(), recipient.trim_prefix("всех ").replace("одного ", "").replace("себя", "себя самого")]
		SkillEffectData.Kind.SUMMON:
			return "Призывает одного питомца, который принимает атаки врагов; повторные применения меняют форму и полностью восстанавливают здоровье, а на третьей форме только лечат"
	return ""


static func _details(effect: SkillEffectData) -> PackedStringArray:
	var sentences: PackedStringArray = []
	var damage_subject: String = "Этот урон"
	match effect.kind:
		SkillEffectData.Kind.DAMAGE:
			if effect.damage_per_debuff > 0:
				sentences.append("Каждое ослабление цели усиливает удар.")
			if effect.target == SkillEffectData.Target.WEAKEST_OPPONENTS:
				sentences.append("После победы над врагом оставшийся урон переходит к следующему.")
		SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN:
			var status: String = "Яд" if effect.kind == SkillEffectData.Kind.POISON else "Ожог"
			var sentence: String = status + " отнимает здоровье после каждого ответа"
			if effect.bypass_defense and effect.bypass_armor:
				return [sentence + ", несмотря на защиту."]
			sentences.append(sentence + ".")
			damage_subject = "Урон от яда" if effect.kind == SkillEffectData.Kind.POISON else "Урон от ожога"
		SkillEffectData.Kind.WEAKEN:
			sentences.append("Ослабленный противник временно бьёт слабее.")
		SkillEffectData.Kind.REFLECT:
			damage_subject = "Ответный урон"
	if effect.deals_damage():
		if effect.bypass_defense and effect.bypass_armor:
			sentences.append(damage_subject + " не уменьшается защитой.")
		elif effect.bypass_defense:
			sentences.append(damage_subject + " не уменьшается врождённой защитой.")
		elif effect.bypass_armor:
			sentences.append(damage_subject + " не уменьшается защитой экипировки.")
		if not effect.bypass_armor and effect.armor_piercing > 0:
			sentences.append("Частично пробивает защиту экипировки.")
	return sentences


static func _power(effect: SkillEffectData, caster_attack: int, stats: Dictionary[int, int] = {}) -> String:
	if effect.use_attack:
		return str(caster_attack) if caster_attack >= 0 else "сила атаки"
	if effect.scaling > 0.0:
		if stats.has(effect.scaling_stat):
			return str(effect.power + floori(stats[effect.scaling_stat] * effect.scaling))
		return "%d + %s × %s" % [effect.power, str(effect.scaling).pad_decimals(2), stat_name(effect.scaling_stat).to_lower()]
	return str(effect.power)


static func _rules(effect: SkillEffectData, include_numbers: bool = true) -> PackedStringArray:
	var rules: PackedStringArray = []
	match effect.target:
		SkillEffectData.Target.ALL_OPPONENTS:
			rules.append("всем противникам")
		SkillEffectData.Target.DISTRIBUTED_OPPONENTS:
			rules.append("распределяется между противниками")
		SkillEffectData.Target.WEAKEST_OPPONENTS:
			rules.append("добивает слабых по очереди")
		SkillEffectData.Target.OPPONENT:
			rules.append("одной цели")
	if effect.bypass_defense and effect.bypass_armor:
		rules.append("игнорирует защиту")
	elif effect.bypass_defense:
		rules.append("без врождённой защиты")
	elif effect.bypass_armor:
		rules.append("без защиты экипировки")
	if not effect.bypass_armor and effect.armor_piercing > 0:
		rules.append("пробитие %d защиты" % effect.armor_piercing if include_numbers else "частично пробивает защиту экипировки")
	if effect.requires_wound:
		rules.append("только после ранения")
	if effect.damage_per_debuff > 0:
		rules.append("+%d урона за каждый дебаф цели" % effect.damage_per_debuff)
	return rules
