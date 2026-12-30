class_name BattleBalance extends RefCounted

# --- Constants ---

const GOLD_ACCURACY: float = 0.85

# --- Public ---


static func reward(outcome: Constants.BattleOutcome, answers: int, correct_answers: int) -> BattleReward:
	var result: BattleReward = BattleReward.new()
	if outcome == Constants.BattleOutcome.ACTIVE:
		return result
	var accuracy: float = float(correct_answers) / maxi(1, answers)
	if outcome == Constants.BattleOutcome.VICTORY:
		result.rating = Constants.LevelState.COMPLETED
		if answers > 0 and accuracy >= GOLD_ACCURACY:
			result.rating = Constants.LevelState.GOLD
	return result


static func stat_value(stats: CharacterData, stat: Constants.CombatStat) -> int:
	if stats == null:
		return 0
	match stat:
		Constants.CombatStat.STRENGTH:
			return stats.strength
		Constants.CombatStat.PHYSICAL_DEFENSE:
			return stats.physical_defense
		Constants.CombatStat.MAGIC_DEFENSE:
			return stats.magic_defense
		Constants.CombatStat.MAGIC:
			return stats.magic
	return 0


static func action(skills: Array[SkillData], caster: BattleCombatantState,
		opponents: Array[BattleCombatantState], target: int, turn: int) -> SkillEffectResult:
	var working: BattleCombatantState = caster.snapshot()
	var targets: Array[BattleCombatantState] = _copy_actors(opponents)
	var result: SkillEffectResult = SkillEffectResult.new(targets.size())
	if working.health > 0 and target >= 0 and target < targets.size():
		if working.status_turns(SkillEffectData.Kind.FREEZE) > 0:
			working.consume_status(SkillEffectData.Kind.FREEZE)
			result.frozen = true
		else:
			for skill: SkillData in skills:
				result.merge(_resolve_skill(skill, working, targets, target, turn))
	result.caster = working
	result.opponents = targets
	return result


static func apply(skill: SkillData, caster: BattleCombatantState,
		opponents: Array[BattleCombatantState], target: int, turn: int,
		allies: Array[BattleCombatantState] = []) -> SkillEffectResult:
	var team: Array[BattleCombatantState] = _copy_actors(allies)
	var own_index: int = allies.find(caster)
	var working: BattleCombatantState = team[own_index] if own_index >= 0 else caster.snapshot()
	var targets: Array[BattleCombatantState] = _copy_actors(opponents)
	var result: SkillEffectResult = _resolve_skill(skill, working, targets, target, turn, team)
	result.allies = team
	result.caster = working
	result.opponents = targets
	return result


static func select_target(skill: SkillData, opponents: Array[BattleCombatantState], fallback: int = -1) -> int:
	var chosen: int = -1
	for index: int in opponents.size():
		if opponents[index].health <= 0:
			continue
		if chosen < 0:
			chosen = index
			continue
		match skill.target_rule:
			Constants.TargetRule.HIGHEST_HEALTH:
				if opponents[index].health > opponents[chosen].health:
					chosen = index
			Constants.TargetRule.LOWEST_HEALTH:
				if opponents[index].health < opponents[chosen].health:
					chosen = index
			Constants.TargetRule.UNAFFLICTED:
				var clean: bool = opponents[index].status_turns(skill.preferred_unafflicted) == 0
				var chosen_clean: bool = opponents[chosen].status_turns(skill.preferred_unafflicted) == 0
				if (clean and not chosen_clean) or (clean == chosen_clean and opponents[index].health > opponents[chosen].health):
					chosen = index
	if skill.target_rule == Constants.TargetRule.FIRST_ALIVE \
			and fallback >= 0 and fallback < opponents.size() and opponents[fallback].health > 0:
		return fallback
	return chosen


static func damage(effect: SkillEffectData, caster: BattleCombatantState) -> float:
	var magical: bool = effect.damage_type == SkillEffectData.DamageType.MAGICAL
	var stat: Constants.CombatStat = Constants.CombatStat.MAGIC if magical else Constants.CombatStat.STRENGTH
	return caster.stat_value(stat) * effect.damage_multiplier


static func select_ally(caster: BattleCombatantState, allies: Array[BattleCombatantState]) -> BattleCombatantState:
	var chosen: BattleCombatantState = caster
	for ally: BattleCombatantState in allies:
		if ally.health <= 0:
			continue
		var ratio: float = float(ally.health) / ally.data.max_health
		var chosen_ratio: float = float(chosen.health) / chosen.data.max_health
		if ratio < chosen_ratio or (is_equal_approx(ratio, chosen_ratio) and ally.has_debuff() and not chosen.has_debuff()):
			chosen = ally
	return chosen


static func tick(actor: BattleCombatantState, kind: SkillEffectData.Kind,
		previous: Dictionary[int, BattleStatusEffect], turn: int) -> SkillEffectResult:
	var result: SkillEffectResult = SkillEffectResult.new(1)
	var working: BattleCombatantState = actor.snapshot()
	for status: BattleStatusEffect in previous.values():
		if status.data.kind != kind or status.remaining <= 0 or status.refreshed_turn == turn \
				or not working.statuses.has(status.instance_id):
			continue
		if working.health > 0 and kind in [SkillEffectData.Kind.BURN, SkillEffectData.Kind.POISON]:
			result.damage[0] += _take_damage(working, status.damage, status.data).x
		working.consume_status_instance(status.instance_id)
	result.caster = working
	return result


# --- Private ---

static func _copy_actors(actors: Array[BattleCombatantState]) -> Array[BattleCombatantState]:
	var result: Array[BattleCombatantState] = []
	for actor: BattleCombatantState in actors:
		result.append(actor.snapshot())
	for index: int in actors.size():
		var pet_index: int = actors.find(actors[index].pet)
		if pet_index >= 0:
			result[index].pet = result[pet_index]
	return result


static func _resolve_skill(skill: SkillData, caster: BattleCombatantState,
		opponents: Array[BattleCombatantState], target: int, turn: int,
		allies: Array[BattleCombatantState] = []) -> SkillEffectResult:
	var result: SkillEffectResult = SkillEffectResult.new(opponents.size())
	if skill == null or caster.health <= 0:
		return result
	target = select_target(skill, opponents, target)
	var incoming: Array[int] = []
	var caster_statuses: Dictionary[int, BattleStatusEffect] = caster.snapshot_statuses()
	var target_statuses: Array[Dictionary] = []
	for opponent: BattleCombatantState in opponents:
		target_statuses.append(opponent.snapshot_statuses())
	var ally_target: BattleCombatantState = select_ally(caster, allies)
	# Заряды отражения и защиты расходуются на атаку, а не на каждую запись урона.
	for index: int in opponents.size():
		for effect: SkillEffectData in skill.effects:
			if effect.kind == SkillEffectData.Kind.DAMAGE and opponents[index].health > 0 and (effect.target == SkillEffectData.Target.ALL_OPPONENTS or
					(effect.target == SkillEffectData.Target.OPPONENT and index == target)):
				incoming.append(index)
				break
	var primary: Array[int] = incoming.duplicate()
	var discharged: bool = false
	if skill.elemental_hit and skill.element == Constants.Element.LIGHTNING:
		for index: int in primary:
			if opponents[index].status_turns(SkillEffectData.Kind.CHARGE) > 0:
				discharged = true
				break
	for effect: SkillEffectData in skill.effects:
		if caster.health <= 0:
			break
		if effect.target == SkillEffectData.Target.SELF:
			_apply_to(effect, skill, caster, caster, -1, turn, result)
		elif effect.target == SkillEffectData.Target.PET:
			if caster.pet != null and caster.pet.health > 0:
				_apply_to(effect, skill, caster, caster.pet, -1, turn, result)
		elif effect.target == SkillEffectData.Target.ALL_ALLIES:
			if allies.is_empty():
				_apply_to(effect, skill, caster, caster, -1, turn, result)
				if caster.pet != null:
					_apply_to(effect, skill, caster, caster.pet, -1, turn, result)
			else:
				for index: int in allies.size():
					if allies[index].health > 0:
						_apply_to(effect, skill, caster, allies[index], -1, turn, result)
						if not result.ally_targets.has(index):
							result.ally_targets.append(index)
		elif effect.target == SkillEffectData.Target.ALLY:
			_apply_to(effect, skill, caster, ally_target, -1, turn, result)
			var index: int = allies.find(ally_target)
			if index >= 0 and not result.ally_targets.has(index):
				result.ally_targets.append(index)
		else:
			for index: int in opponents.size():
				if caster.health <= 0:
					break
				if effect.target == SkillEffectData.Target.ALL_OPPONENTS or index == target:
					_apply_to(effect, skill, caster, opponents[index], index, turn, result)
	if skill.element == Constants.Element.WATER:
		var owner: BattleCombatantState = allies[0] if not allies.is_empty() and allies[0].pet == caster else caster
		if owner.health > 0:
			result.shielding += ElementalRules.apply_water(owner, turn)
			if skill.resonance:
				result.shielding += ElementalRules.apply_water(owner, turn)
	elif skill.elemental_hit and not primary.is_empty():
		_apply_element(skill, caster, opponents, primary, incoming, discharged, turn, result)
	# Один ответ на входящую атаку, независимо от числа записей урона.
	# Щит поглощает урон, не отменяя атаку и оплаченный ответ на неё.
	var companion_attack: bool = not allies.is_empty() and allies[0].pet == caster
	for index: int in incoming:
		var recipient: BattleCombatantState = opponents[index]
		if not companion_attack and recipient.status_turns(SkillEffectData.Kind.REFLECT) > 0:
			var reflection: BattleStatusEffect = recipient.first_status(SkillEffectData.Kind.REFLECT)
			var response: Vector2i = _take_damage(caster, reflection.damage, reflection.data)
			result.reflected += response.x
			result.absorbed += response.y
			recipient.consume_status(SkillEffectData.Kind.REFLECT)
	var attack_stats: Array[Constants.CombatStat] = []
	for effect: SkillEffectData in skill.effects:
		if effect.kind not in [SkillEffectData.Kind.DAMAGE, SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN]:
			continue
		var magical: bool = effect.damage_type == SkillEffectData.DamageType.MAGICAL
		var attack_stat: Constants.CombatStat = Constants.CombatStat.MAGIC if magical else Constants.CombatStat.STRENGTH
		if not attack_stats.has(attack_stat):
			attack_stats.append(attack_stat)
	caster.consume_modifier_charges(attack_stats, caster_statuses)
	for index: int in incoming:
		var defense_stats: Array[Constants.CombatStat] = []
		for effect: SkillEffectData in skill.effects:
			if effect.kind != SkillEffectData.Kind.DAMAGE or (effect.target != SkillEffectData.Target.ALL_OPPONENTS and index != target):
				continue
			var stat: Constants.CombatStat = Constants.CombatStat.MAGIC_DEFENSE if effect.damage_type == SkillEffectData.DamageType.MAGICAL else Constants.CombatStat.PHYSICAL_DEFENSE
			if not defense_stats.has(stat):
				defense_stats.append(stat)
		var previous: Dictionary[int, BattleStatusEffect] = {}
		previous.assign(target_statuses[index])
		opponents[index].consume_modifier_charges(defense_stats, previous)
	return result


static func _apply_element(skill: SkillData, caster: BattleCombatantState, targets: Array[BattleCombatantState],
		primary: Array[int], incoming: Array[int], discharged: bool, turn: int, result: SkillEffectResult) -> void:
	var strike: SkillEffectData
	for entry: SkillEffectData in skill.effects:
		if entry.kind == SkillEffectData.Kind.DAMAGE:
			strike = entry
			break
	for index: int in primary:
		var actor: BattleCombatantState = targets[index]
		if actor.health <= 0:
			continue
		match skill.element:
			Constants.Element.FIRE:
				if not skill.has_effect(SkillEffectData.Kind.BURN):
					actor.apply_status(ElementalRules.burn, turn, damage(strike, caster) * (0.5 if skill.resonance else 0.25))
			Constants.Element.ICE:
				if not skill.has_effect(SkillEffectData.Kind.FROST):
					ElementalRules.chill(actor, turn)
				if skill.resonance:
					ElementalRules.chill(actor, turn)
			Constants.Element.POISON:
				if not skill.has_effect(SkillEffectData.Kind.VULNERABILITY):
					ElementalRules.poison(actor, turn)
				if skill.resonance:
					ElementalRules.poison(actor, turn)
			Constants.Element.LIGHTNING:
				if not discharged:
					actor.apply_status(ElementalRules.charge, turn)
	if not discharged:
		return
	result.discharge = true
	# Снимаем заряд один раз. Вторичные разряды не запускают новую цепочку.
	var jumps: Array[int] = []
	for index: int in targets.size():
		if targets[index].health <= 0:
			continue
		targets[index].clear_mark(SkillEffectData.Kind.CHARGE)
		if not incoming.has(index):
			jumps.append(index)
	if jumps.is_empty():
		jumps = primary
	for index: int in jumps:
		if targets[index].health <= 0:
			continue
		if not incoming.has(index):
			incoming.append(index)
		_hit(strike, targets[index], index, damage(strike, caster) * (1.0 if skill.resonance else 0.5), result)
		result.applied[index][SkillEffectData.Kind.CHARGE] = true


static func _apply_to(effect: SkillEffectData, skill: SkillData, caster: BattleCombatantState,
		target: BattleCombatantState, index: int, turn: int, result: SkillEffectResult) -> void:
	if target.health <= 0:
		return
	if index >= 0:
		result.applied[index][effect.kind] = true
	match effect.kind:
		SkillEffectData.Kind.DAMAGE:
			_hit(effect, target, index, damage(effect, caster), result)
		SkillEffectData.Kind.FROST:
			ElementalRules.chill(target, turn)
		SkillEffectData.Kind.VULNERABILITY:
			ElementalRules.poison(target, turn)
		SkillEffectData.Kind.HEAL:
			var amount: int = roundi(target.data.max_health * effect.heal_fraction)
			var healed: int = mini(amount, maxi(0, target.data.max_health - target.health))
			target.health += healed
			result.healing += healed
		SkillEffectData.Kind.SHIELD:
			result.shielding += target.gain_shield(effect, turn)
		SkillEffectData.Kind.CLEANSE:
			target.cleanse()
		SkillEffectData.Kind.SUMMON:
			if skill.enemy_summon != null:
				result.enemy_summons.append(skill.enemy_summon)
		SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN, SkillEffectData.Kind.REFLECT:
			target.apply_status(effect, turn, damage(effect, caster))
		SkillEffectData.Kind.MODIFY_STAT, SkillEffectData.Kind.WEAKEN, SkillEffectData.Kind.ADD_STAT, SkillEffectData.Kind.FREEZE:
			target.apply_status(effect, turn)


static func _hit(effect: SkillEffectData, target: BattleCombatantState,
		index: int, raw: float, result: SkillEffectResult) -> void:
	var dealt: Vector2i = _take_damage(target, raw, effect)
	if index >= 0:
		result.damage[index] += dealt.x
	result.absorbed += dealt.y


static func _take_damage(target: BattleCombatantState, raw: float, effect: SkillEffectData) -> Vector2i:
	if raw <= 0 or target.health <= 0:
		return Vector2i.ZERO
	var magical: bool = effect.damage_type == SkillEffectData.DamageType.MAGICAL
	var defense: float = target.stat_value(Constants.CombatStat.MAGIC_DEFENSE if magical else Constants.CombatStat.PHYSICAL_DEFENSE)
	var after_defense: int = maxi(1, roundi(raw - defense))
	if effect.kind == SkillEffectData.Kind.DAMAGE:
		var layers: int = target.status_turns(SkillEffectData.Kind.VULNERABILITY)
		after_defense += layers * Constants.VENOM_DAMAGE
		if layers > 0 and not target.data is EnemyData:
			target.consume_status(SkillEffectData.Kind.VULNERABILITY)
	var absorbed: int = target.absorb_damage(after_defense)
	var lost: int = mini(target.health, after_defense - absorbed)
	target.health -= lost
	return Vector2i(lost, absorbed)
