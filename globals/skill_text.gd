class_name SkillText extends RefCounted

# --- Constants ---

const ELEMENT_NAMES: Array[String] = ["Огонь", "Лёд", "Молния", "Яд", "Вода"]
const EFFECT_ICONS: Dictionary[int, Texture2D] = {
	SkillEffectData.Kind.FROST: preload("res://assets/images/effects/particles/snowflake.png"),
	SkillEffectData.Kind.VULNERABILITY: preload("res://assets/images/icons/skills/poison.png"),
	SkillEffectData.Kind.WATER_GUARD: preload("res://assets/images/icons/damage/water.png"),
	SkillEffectData.Kind.CHARGE: preload("res://assets/images/icons/skills/lightning.png"),
	SkillEffectData.Kind.DAMAGE: preload("res://assets/images/icons/rough/attack.png"),
	SkillEffectData.Kind.HEAL: preload("res://assets/images/icons/rough/heart.png"),
	SkillEffectData.Kind.SHIELD: preload("res://assets/images/icons/skills/shield.png"),
	SkillEffectData.Kind.POISON: preload("res://assets/images/icons/skills/poison.png"),
	SkillEffectData.Kind.BURN: preload("res://assets/images/icons/skills/fireball.png"),
	SkillEffectData.Kind.WEAKEN: preload("res://assets/images/icons/rough/attack.png"),
	SkillEffectData.Kind.FREEZE: preload("res://assets/images/icons/skills/ice.png"),
	SkillEffectData.Kind.REFLECT: preload("res://assets/images/icons/skills/thorns.png"),
	SkillEffectData.Kind.MODIFY_STAT: preload("res://assets/images/icons/rough/defense.png"),
	SkillEffectData.Kind.ADD_STAT: preload("res://assets/images/icons/rough/defense.png"),
	SkillEffectData.Kind.SUMMON: preload("res://assets/images/icons/skills/common/summoning.png"),
	SkillEffectData.Kind.CLEANSE: preload("res://assets/images/icons/skills/renewal.png"),
}
const BUFF: Texture2D = preload("res://assets/images/icons/effects/buff.png")
const DEBUFF: Texture2D = preload("res://assets/images/icons/effects/debuff.png")
const STAT_ICONS: Dictionary[int, Texture2D] = {
	Constants.CombatStat.STRENGTH: preload("res://assets/images/icons/stats/strength.png"),
	Constants.CombatStat.MAGIC: preload("res://assets/images/icons/stats/intelligence.png"),
	Constants.CombatStat.PHYSICAL_DEFENSE: preload("res://assets/images/icons/rough/defense.png"),
	Constants.CombatStat.MAGIC_DEFENSE: preload("res://assets/images/icons/stats/magic_defense.png"),
}
const DAMAGE_ICONS: Dictionary[int, Texture2D] = {
	Constants.DamageSymbol.PHYSICAL: preload("res://assets/images/icons/rough/attack.png"),
	Constants.DamageSymbol.MAGICAL: preload("res://assets/images/icons/stats/magical_damage.png"),
	Constants.DamageSymbol.POISON: preload("res://assets/images/icons/skills/poison.png"),
	Constants.DamageSymbol.FIRE: preload("res://assets/images/icons/skills/fireball.png"),
	Constants.DamageSymbol.BLEEDING: preload("res://assets/images/icons/damage/bleeding.png"),
	Constants.DamageSymbol.WATER: preload("res://assets/images/icons/damage/water.png"),
	Constants.DamageSymbol.LIGHTNING: preload("res://assets/images/icons/skills/lightning.png"),
	Constants.DamageSymbol.WIND: preload("res://assets/images/icons/damage/wind.png"),
	Constants.DamageSymbol.ICE: preload("res://assets/images/icons/skills/ice.png"),
}
const DAMAGE_TERMS: Dictionary[int, String] = {
	Constants.DamageSymbol.PHYSICAL: "физический урон",
	Constants.DamageSymbol.MAGICAL: "магический урон",
	Constants.DamageSymbol.POISON: "урон ядом",
	Constants.DamageSymbol.FIRE: "огненный урон",
	Constants.DamageSymbol.BLEEDING: "урон кровотечением",
	Constants.DamageSymbol.WATER: "урон водой",
	Constants.DamageSymbol.ICE: "урон льдом",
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
		var value: String = ""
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
				value = "×" + ("%.1f" % effect.damage_multiplier).trim_suffix(".0")
				formula = value
				if base >= 0:
					formula += " = " + str(maxi(1, roundi(base * effect.damage_multiplier)) if base > 0 else 0)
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
						attacks = _counted(effect.duration, "атаку панды", "атаки панды", "атак панды")
					details = "Наносит %s в ответ на %s." % [damage_term,
						attacks]
					meaning = "Отражение · " + meaning
				else:
					details = "Наносит %s %s." % [damage_term, _recipient(effect, enemy_skill)]
			SkillEffectData.Kind.HEAL:
				title = "Лечение"
				value = "%d%%" % roundi(effect.heal_fraction * 100.0)
				details = "Восстанавливает %s долю максимального здоровья. Не больше недостающего здоровья." % _recipient(effect, enemy_skill)
				meaning = "Лечение: " + value
			SkillEffectData.Kind.SHIELD:
				title = "Щит"
				value = "%d HP" % effect.shield_hp
				details = "Даёт %s запас щита. Урон сначала расходует щит, остаток снимает здоровье." % _recipient(effect, enemy_skill)
				meaning = "Щит: " + value
			SkillEffectData.Kind.CLEANSE:
				title = "Очищение"
				value = "Все"
				details = "Снимает яд, ожог и ослабления %s. Полезные эффекты сохраняются." % _recipient(effect, enemy_skill)
				meaning = "Снятие негативных эффектов"
			SkillEffectData.Kind.MODIFY_STAT, SkillEffectData.Kind.WEAKEN:
				title = ("Ослабление: " if effect.is_debuff() else "Усиление: ") + stat_name(effect.modified_stat).to_lower()
				value = "%s%d%%" % ["+" if effect.modifier_sign > 0 else "−", roundi(effect.stat_change_fraction * 100.0)]
				meaning = stat_name(effect.modified_stat) + ": " + value
				details = _modifier_description(effect, enemy_skill)
			SkillEffectData.Kind.ADD_STAT:
				title = ("Ослабление: " if effect.is_debuff() else "Усиление: ") + stat_name(effect.modified_stat).to_lower()
				value = "%s%d" % ["+" if effect.modifier_sign > 0 else "−", effect.stat_change_points]
				meaning = stat_name(effect.modified_stat) + ": " + value
				details = _modifier_description(effect, enemy_skill)
			SkillEffectData.Kind.VULNERABILITY:
				title = "Уязвимость"
				value = "+%d" % Constants.VENOM_DAMAGE
				details = "Каждый слой добавляет %d урона к следующим ударам. До %d слоёв." % [Constants.VENOM_DAMAGE, Constants.VENOM_LIMIT]
				meaning = title
			SkillEffectData.Kind.FROST:
				title = "Иней"
				value = "1/%d" % Constants.FROST_LIMIT
				details = "При накоплении %d меток цель пропускает действие." % Constants.FROST_LIMIT
				meaning = title
			SkillEffectData.Kind.FREEZE:
				var mass: bool = effect.is_mass()
				title = "Массовая заморозка" if mass else "Заморозка"
				value = str(effect.duration)
				var skips: String = "Каждый враг пропускает" if mass else "Один враг пропускает"
				if enemy_skill:
					skips = "Панда пропускает"
				var actions: String = "следующее действие" if effect.duration == 1 else \
					_counted(effect.duration, "действие", "действия", "действий")
				details = "%s %s." % [skips, actions]
				metric = "blocked_attacks"
				meaning = title + ": " + value
			SkillEffectData.Kind.SUMMON:
				if skill.enemy_summon != null:
					title = "Призыв союзников"
					value = str(skill.enemy_summon.count)
					var names: PackedStringArray = []
					for variant: EnemyData in skill.enemy_summon.variants:
						names.append(variant.display_name)
					details = "Призывает до %s на свободные места" % _counted(skill.enemy_summon.count, "союзника", "союзников", "союзников")
					details += ": %s. Живых бойцов не заменяет." % ", ".join(names)
					metric = "allies"
					meaning = "Призыв союзников: " + value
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


static func element_name(skill: SkillData) -> String:
	return ELEMENT_NAMES[skill.element]


static func element_hint(skill: SkillData) -> String:
	if skill.element == Constants.Element.WATER:
		return "Каждые %d применения дают щит на %d HP." % [Constants.WATER_LIMIT, Constants.BUBBLE_HP]
	if not skill.elemental_hit:
		return ""
	match skill.element:
		Constants.Element.LIGHTNING:
			return "Повторный разряд по заряженной цели запускает цепную молнию."
		Constants.Element.ICE:
			if skill.has_effect(SkillEffectData.Kind.FROST):
				return ""
			return "После %d попаданий цель пропускает действие." % Constants.FROST_LIMIT
		Constants.Element.POISON:
			if skill.has_effect(SkillEffectData.Kind.VULNERABILITY):
				return ""
			return "Каждый слой добавляет %d урона к ударам, до %d слоёв." % [Constants.VENOM_DAMAGE, Constants.VENOM_LIMIT]
		Constants.Element.FIRE:
			return "Поджигает цель."
	return ""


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
		Constants.SkillTrigger.PASSIVE:
			return "Всегда рядом"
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
			return "панде" if enemy_skill else "всем врагам"
		SkillEffectData.Target.SELF:
			return "себе"
		SkillEffectData.Target.PET:
			return "питомцу"
		SkillEffectData.Target.ALL_ALLIES:
			return "себе и союзникам"
		SkillEffectData.Target.ALLY:
			return "раненому союзнику"
	return "панде" if enemy_skill else "одному врагу"


static func _modifier_description(effect: SkillEffectData, enemy_skill: bool) -> String:
	var attributes: Dictionary[int, String] = {
		Constants.CombatStat.STRENGTH: "силу", Constants.CombatStat.MAGIC: "интеллект",
		Constants.CombatStat.PHYSICAL_DEFENSE: "физическую защиту",
		Constants.CombatStat.MAGIC_DEFENSE: "магическую защиту",
	}
	var owner: String = "у панды" if enemy_skill else "у одного врага"
	match effect.target:
		SkillEffectData.Target.ALL_OPPONENTS:
			owner = "у панды" if enemy_skill else "у всех врагов"
		SkillEffectData.Target.SELF:
			owner = "у себя"
		SkillEffectData.Target.PET:
			owner = "у питомца"
		SkillEffectData.Target.ALL_ALLIES:
			owner = "у себя и союзников"
		SkillEffectData.Target.ALLY:
			owner = "у выбранного союзника"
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
