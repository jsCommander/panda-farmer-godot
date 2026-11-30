class_name SkillText extends RefCounted

# --- Constants ---

const EFFECT_ICONS: Dictionary[int, Texture2D] = {
	SkillEffectData.Kind.DAMAGE: preload("res://assets/battle/icons/rough/attack.png"),
	SkillEffectData.Kind.HEAL: preload("res://assets/battle/icons/rough/heart.png"),
	SkillEffectData.Kind.SHIELD: preload("res://assets/battle/icons/effects/block.png"),
	SkillEffectData.Kind.POISON: preload("res://assets/battle/icons/skills/poison.png"),
	SkillEffectData.Kind.BURN: preload("res://assets/battle/icons/skills/fireball.png"),
	SkillEffectData.Kind.WEAKEN: preload("res://assets/battle/icons/rough/attack.png"),
	SkillEffectData.Kind.FREEZE: preload("res://assets/battle/icons/skills/ice.png"),
	SkillEffectData.Kind.REFLECT: preload("res://assets/battle/icons/skills/thorns.png"),
	SkillEffectData.Kind.HINT: preload("res://assets/battle/icons/skills/renewal.png"),
	SkillEffectData.Kind.MODIFY_STAT: preload("res://assets/battle/icons/rough/defense.png"),
	SkillEffectData.Kind.ADD_STAT: preload("res://assets/battle/icons/rough/defense.png"),
	SkillEffectData.Kind.SUMMON: preload("res://assets/battle/icons/skills/common/summoning.png"),
	SkillEffectData.Kind.CLEANSE: preload("res://assets/battle/icons/skills/renewal.png"),
}
const BUFF: Texture2D = preload("res://assets/battle/icons/effects/buff.png")
const DEBUFF: Texture2D = preload("res://assets/battle/icons/effects/debuff.png")
const STAT_ICONS: Dictionary[int, Texture2D] = {
	Constants.CombatStat.STRENGTH: preload("res://assets/battle/icons/stats/strength.png"),
	Constants.CombatStat.MAGIC: preload("res://assets/battle/icons/stats/intelligence.png"),
	Constants.CombatStat.PHYSICAL_DEFENSE: preload("res://assets/battle/icons/rough/defense.png"),
	Constants.CombatStat.MAGIC_DEFENSE: preload("res://assets/battle/icons/stats/magic_defense.png"),
}
const DAMAGE_ICONS: Dictionary[int, Texture2D] = {
	Constants.DamageSymbol.PHYSICAL: preload("res://assets/battle/icons/rough/attack.png"),
	Constants.DamageSymbol.MAGICAL: preload("res://assets/battle/icons/stats/magical_damage.png"),
	Constants.DamageSymbol.POISON: preload("res://assets/battle/icons/skills/poison.png"),
	Constants.DamageSymbol.FIRE: preload("res://assets/battle/icons/skills/fireball.png"),
	Constants.DamageSymbol.BLEEDING: preload("res://assets/battle/icons/damage/bleeding.png"),
	Constants.DamageSymbol.WATER: preload("res://assets/battle/icons/damage/water.png"),
	Constants.DamageSymbol.LIGHTNING: preload("res://assets/battle/icons/skills/lightning.png"),
	Constants.DamageSymbol.WIND: preload("res://assets/battle/icons/damage/wind.png"),
}
const DAMAGE_TERMS: Dictionary[int, String] = {
	Constants.DamageSymbol.PHYSICAL: "физический урон",
	Constants.DamageSymbol.MAGICAL: "магический урон",
	Constants.DamageSymbol.POISON: "урон ядом",
	Constants.DamageSymbol.FIRE: "огненный урон",
	Constants.DamageSymbol.BLEEDING: "урон кровотечением",
	Constants.DamageSymbol.WATER: "урон водой",
	Constants.DamageSymbol.LIGHTNING: "урон молнией",
	Constants.DamageSymbol.WIND: "урон ветром",
}

# --- Public ---

static func facts(skill: SkillData, caster_attack: int = -1) -> String:
	var lines: PackedStringArray = []
	for entry: Dictionary in parameters(skill, caster_attack):
		lines.append(entry.meaning)
	return "\n".join(lines)


static func parameters(skill: SkillData, caster_attack: int = -1, stats: Dictionary[int, int] = {},
		enemy_skill: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for effect: SkillEffectData in skill.effects:
		if effect.hidden:
			continue
		var value: String = ("%.1f" % effect.magnitude).trim_suffix(".0")
		var meaning: String = ""
		var title: String = effect.display_name
		var formula: String = ""
		var details: String = ""
		var metric: String = "power"
		match effect.kind:
			SkillEffectData.Kind.DAMAGE, SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN, SkillEffectData.Kind.REFLECT:
				var damage_term: String = DAMAGE_TERMS[effect.resolved_damage_symbol()]
				var stat: Constants.CombatStat = Constants.CombatStat.MAGIC if effect.damage_type == SkillEffectData.DamageType.MAGICAL else Constants.CombatStat.STRENGTH
				var base: int = stats.get(stat, caster_attack if stat == Constants.CombatStat.STRENGTH else -1)
				value = "×" + value
				formula = value
				if base >= 0:
					formula += " = " + str(maxi(1, roundi(base * effect.magnitude)) if base > 0 else 0)
				title = damage_term.left(1).to_upper() + damage_term.substr(1)
				meaning = "%s %s" % [stat_name(stat), formula]
				if effect.is_periodic():
					title = effect.display_name
					details = "Наносит %s %s каждый ход. Действует %s." % [damage_term,
						_recipient(effect, enemy_skill), _counted(effect.duration, "ход", "хода", "ходов")]
					meaning = effect.display_name + " · " + meaning + " за ход"
				elif effect.kind == SkillEffectData.Kind.REFLECT:
					title = "Ответный удар"
					var attacks: String = _counted(effect.duration, "атаку врага", "атаки врага", "атак врага")
					if enemy_skill:
						attacks = _counted(effect.duration, "атаку панды или питомца", "атаки панды или питомца", "атак панды или питомца")
					details = "Наносит %s в ответ на %s." % [damage_term,
						attacks]
					meaning = "Отражение · " + meaning
				else:
					details = "Наносит %s %s." % [damage_term, _recipient(effect, enemy_skill)]
			SkillEffectData.Kind.HEAL:
				title = "Лечение"
				value = "%d%%" % roundi(effect.magnitude * 100.0)
				details = "Восстанавливает %s %s." % [_recipient(effect, enemy_skill),
					"всё здоровье" if is_equal_approx(effect.magnitude, 1.0) else "часть максимального здоровья"]
				meaning = "Лечение: " + value
			SkillEffectData.Kind.SHIELD:
				title = "Блок атаки"
				value = str(roundi(effect.magnitude))
				details = "Блокирует следующую атаку." if roundi(effect.magnitude) == 1 else "Блокирует следующие атаки."
				meaning = "Щит · полностью блокирует атак: " + value
			SkillEffectData.Kind.CLEANSE:
				title = "Очищение"
				value = "Все"
				details = "Снимает яд, ожог и ослабления %s. Полезные эффекты сохраняются." % _recipient(effect, enemy_skill)
				meaning = "Снятие негативных эффектов"
			SkillEffectData.Kind.MODIFY_STAT, SkillEffectData.Kind.WEAKEN:
				title = ("Ослабление: " if effect.is_debuff() else "Усиление: ") + stat_name(effect.modified_stat).to_lower()
				value = "%s%d%%" % ["+" if effect.modifier_sign > 0 else "−", roundi(effect.magnitude * 100.0)]
				meaning = stat_name(effect.modified_stat) + ": " + value
				details = _modifier_description(effect, enemy_skill)
			SkillEffectData.Kind.ADD_STAT:
				title = ("Ослабление: " if effect.is_debuff() else "Усиление: ") + stat_name(effect.modified_stat).to_lower()
				value = "%s%d" % ["+" if effect.modifier_sign > 0 else "−", roundi(effect.magnitude)]
				meaning = stat_name(effect.modified_stat) + ": " + value
				details = _modifier_description(effect, enemy_skill)
			SkillEffectData.Kind.FREEZE:
				title = "Отмена атак"
				value = str(effect.duration)
				details = "Отменяет следующую атаку врага." if effect.duration == 1 else "Отменяет следующие атаки врагов."
				if enemy_skill:
					details = "Отменяет следующую атаку панды или питомца." if effect.duration == 1 else "Отменяет следующие атаки панды или питомца."
				metric = "blocked_attacks"
				meaning = "Отмена атак: " + value
			SkillEffectData.Kind.HINT:
				title = "Вопросы с подсказкой"
				value = str(effect.duration)
				details = "Показывает правильный ответ на следующий вопрос." if effect.duration == 1 else "Показывает правильные ответы на следующие вопросы."
				metric = "hint_answers"
				meaning = "Вопросов с подсказкой: " + value
			SkillEffectData.Kind.SUMMON:
				title = "Призыв питомца"
				value = "1"
				details = summon_description(skill.pet)
				metric = "pets"
				meaning = "Один питомец"
		var icon: Texture2D = effect_icon(effect)
		if effect.deals_damage():
			icon = stat_icon(Constants.CombatStat.MAGIC if effect.damage_type == SkillEffectData.DamageType.MAGICAL else Constants.CombatStat.STRENGTH)
		elif not effect.changes_stat() and effect.kind != SkillEffectData.Kind.HEAL:
			icon = null
		var action_icon: Texture2D = modifier_icon(effect) if effect.changes_stat() else effect_icon(effect)
		var parameter: Dictionary = {"icon": icon, "effect_icon": action_icon,
			"title": title, "details": details,
			"formula": formula if effect.deals_damage() else value,
			"value": value, "meaning": meaning + ". " + details, "effect_id": effect.id, "metric": metric}
		if effect.is_periodic() or effect.changes_stat() or effect.kind in [SkillEffectData.Kind.WEAKEN, SkillEffectData.Kind.REFLECT]:
			var charges: bool = effect.kind == SkillEffectData.Kind.REFLECT or effect.changes_stat()
			parameter.duration_value = "∞" if effect.duration == -1 else str(effect.duration)
			parameter.duration_metric = "charges" if charges else "ticks"
		result.append(parameter)
	return result


static func summon_description(pet: PetData) -> String:
	var bonuses: PackedStringArray = []
	for bonus: SkillEffectData in pet.final_form_effects:
		if bonus.kind == SkillEffectData.Kind.SHIELD:
			bonuses.append("щит на %s" % _counted(roundi(bonus.magnitude), "атаку", "атаки", "атак"))
		else:
			bonuses.append("%s +%d%% на %s" % [stat_name(bonus.modified_stat).to_lower(),
				roundi(bonus.magnitude * 100.0), _counted(bonus.duration, "атаку", "атаки", "атак")])
	return "%s действует после верного ответа и принимает одиночные удары вместо панды.\nПовторный призыв: развитие до 3-й формы, затем %s." % [pet.display_name, ", ".join(bonuses)]


static func behavior(skill: SkillData) -> String:
	var lines: PackedStringArray = []
	for parameter: Dictionary in parameters(skill):
		lines.append("%s — %s" % [parameter.value, parameter.details])
	return "\n".join(lines)


static func stat_name(stat: Constants.CombatStat) -> String:
	var names: Dictionary[int, String] = {
		Constants.CombatStat.STRENGTH: "Сила", Constants.CombatStat.MAGIC: "Интеллект",
		Constants.CombatStat.PHYSICAL_DEFENSE: "Физическая защита", Constants.CombatStat.MAGIC_DEFENSE: "Магическая защита",
	}
	return names.get(stat, "Характеристика")


static func stat_number(value: float) -> String:
	return str(roundi(value))


static func stat_icon(stat: Constants.CombatStat) -> Texture2D:
	return STAT_ICONS.get(stat, EFFECT_ICONS[SkillEffectData.Kind.DAMAGE])


static func effect_icon(effect: SkillEffectData) -> Texture2D:
	if effect.changes_stat() or effect.kind == SkillEffectData.Kind.WEAKEN:
		return stat_icon(effect.modified_stat)
	if effect.deals_damage():
		return DAMAGE_ICONS[effect.resolved_damage_symbol()]
	return effect.icon_texture if effect.icon_texture != null else EFFECT_ICONS[effect.kind]


static func modifier_icon(effect: SkillEffectData) -> Texture2D:
	if effect.changes_stat() or effect.kind == SkillEffectData.Kind.WEAKEN:
		return DEBUFF if effect.is_debuff() else BUFF
	return null


static func trigger(rule: SkillSlotData) -> String:
	match rule.trigger:
		Constants.SkillTrigger.CORRECT_ANSWER:
			return "Каждый верный ответ"
		Constants.SkillTrigger.CORRECT_CHARGE:
			return "Заряд: %d верных ответа" % rule.threshold
		Constants.SkillTrigger.MISTAKE_CHARGE:
			return "Заряд: %d ошибки" % rule.threshold
	return "Заряд: %d верных подряд" % rule.threshold

# --- Private ---

static func _recipient(effect: SkillEffectData, enemy_skill: bool) -> String:
	match effect.target:
		SkillEffectData.Target.ALL_OPPONENTS:
			return "панде и её питомцу" if enemy_skill else "всем врагам"
		SkillEffectData.Target.SELF:
			return "себе"
		SkillEffectData.Target.PET:
			return "питомцу"
		SkillEffectData.Target.ALL_ALLIES:
			return "себе и союзникам"
		SkillEffectData.Target.ALLY:
			return "раненому союзнику"
	return "панде или её питомцу" if enemy_skill else "одному врагу"


static func _modifier_description(effect: SkillEffectData, enemy_skill: bool) -> String:
	var attributes: Dictionary[int, String] = {
		Constants.CombatStat.STRENGTH: "силу", Constants.CombatStat.MAGIC: "интеллект",
		Constants.CombatStat.PHYSICAL_DEFENSE: "физическую защиту",
		Constants.CombatStat.MAGIC_DEFENSE: "магическую защиту",
	}
	var owner: String = "у панды или её питомца" if enemy_skill else "у одного врага"
	match effect.target:
		SkillEffectData.Target.ALL_OPPONENTS:
			owner = "у панды и её питомца" if enemy_skill else "у всех врагов"
		SkillEffectData.Target.SELF:
			owner = "у себя"
		SkillEffectData.Target.PET:
			owner = "у питомца"
		SkillEffectData.Target.ALL_ALLIES:
			owner = "у себя и союзников"
		SkillEffectData.Target.ALLY:
			owner = "у раненого союзника"
	var attacks: bool = effect.modified_stat in [Constants.CombatStat.STRENGTH, Constants.CombatStat.MAGIC]
	var count: String = _counted(effect.duration, "атаку", "атаки", "атак") if attacks else _counted(effect.duration, "входящее попадание", "входящих попадания", "входящих попаданий")
	var duration: String = "до конца боя" if effect.duration == -1 else "на " + count
	return "%s %s %s %s." % ["Повышает" if effect.modifier_sign > 0 else "Снижает",
		attributes[effect.modified_stat], owner, duration]


static func _counted(count: int, one: String, few: String, many: String) -> String:
	var word: String = many
	if count % 100 < 11 or count % 100 > 14:
		if count % 10 == 1:
			word = one
		elif count % 10 in [2, 3, 4]:
			word = few
	return "%d %s" % [count, word]
