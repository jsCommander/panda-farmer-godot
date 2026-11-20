class_name BattleBalance extends RefCounted

# --- Constants ---

const COMBO_BONUS: float = 0.15
const MISTAKE_PENALTY: float = 0.2
const DEFEAT_FACTOR: float = 0.2
const TWO_STAR_ACCURACY: float = 0.7
const THREE_STAR_ACCURACY: float = 0.9
const MAX_SKILL_MULTIPLIER: float = 1.6

# --- Public ---


static func reward(outcome: Constants.BattleOutcome, answers: int, correct_answers: int,
		base_money: int, enemy_money: int, offensive_skills: int, damage_dealt: int,
		enemy_health: int) -> BattleReward:
	var result: BattleReward = BattleReward.new()
	if outcome == Constants.BattleOutcome.ACTIVE:
		return result
	var mistakes: int = answers - correct_answers
	var accuracy: float = float(correct_answers) / maxi(1, answers)
	result.base_money = base_money
	result.enemy_money = enemy_money
	# Mistakes must not be a way to farm money through support activations.
	result.combo_multiplier = minf(MAX_SKILL_MULTIPLIER,
		1.0 + offensive_skills * COMBO_BONUS)
	result.accuracy_multiplier = 1.0 / (1.0 + mistakes * MISTAKE_PENALTY)
	if outcome == Constants.BattleOutcome.VICTORY:
		result.stars = 1
		if answers > 0 and accuracy >= TWO_STAR_ACCURACY:
			result.stars = 2
			if accuracy >= THREE_STAR_ACCURACY:
				result.stars = 3
		result.money = roundi(result.base_money * result.combo_multiplier * result.accuracy_multiplier)
	else:
		var fraction: float = minf(1.0, float(damage_dealt) / maxi(1, enemy_health))
		result.money = roundi(result.base_money * DEFEAT_FACTOR * fraction)
	return result


static func stars_text(stars: int) -> String:
	return "★".repeat(clampi(stars, 0, 3)) + "☆".repeat(3 - clampi(stars, 0, 3))


static func stat_value(stats: CharacterData, stat: Constants.CombatStat) -> int:
	if stats == null:
		return 0
	match stat:
		Constants.CombatStat.STRENGTH:
			return stats.strength
		Constants.CombatStat.DEFENSE:
			return stats.defense
		Constants.CombatStat.MAGIC:
			return stats.magic
		Constants.CombatStat.SUMMONING:
			return stats.summoning
	return 0


static func enemy_total_health(enemy: EnemyData) -> int:
	var total: int = enemy.max_health
	for helper: EnemyData in enemy.summons:
		total += enemy_total_health(helper)
	for phase: EnemyData in enemy.phases:
		total += phase.max_health
		for helper: EnemyData in phase.summons:
			total += enemy_total_health(helper)
	return total


static func action(skills: Array[SkillData], caster: BattleCombatantState,
		opponents: Array[BattleCombatantState], target: int, turn: int) -> SkillEffectResult:
	var working: BattleCombatantState = caster.snapshot()
	var targets: Array[BattleCombatantState] = _copy_actors(opponents)
	var result: SkillEffectResult = SkillEffectResult.new(targets.size())
	if working.health > 0 and target >= 0 and target < targets.size():
		if targets[target].status_turns(SkillEffectData.Kind.FREEZE) > 0:
			targets[target].consume_status(SkillEffectData.Kind.FREEZE)
			result.frozen = true
		else:
			for skill: SkillData in skills:
				result.merge(_resolve_skill(skill, working, targets, target, turn))
	result.caster = working
	result.opponents = targets
	return result


static func apply(skill: SkillData, caster: BattleCombatantState,
		opponents: Array[BattleCombatantState], target: int, turn: int) -> SkillEffectResult:
	var working: BattleCombatantState = caster.snapshot()
	var targets: Array[BattleCombatantState] = _copy_actors(opponents)
	var result: SkillEffectResult = _resolve_skill(skill, working, targets, target, turn)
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
	if skill.target_rule == Constants.TargetRule.FIRST_ALIVE and not skill.ordinary_attack \
			and fallback >= 0 and fallback < opponents.size() and opponents[fallback].health > 0:
		return fallback
	return chosen


static func power(effect: SkillEffectData, caster: BattleCombatantState) -> int:
	if effect.use_attack:
		return caster.attack_power()
	return effect.power + floori(caster.stat_value(effect.scaling_stat) * effect.scaling)


static func tick(actor: BattleCombatantState, kind: SkillEffectData.Kind,
		previous: Dictionary[int, BattleStatusEffect], turn: int) -> SkillEffectResult:
	var result: SkillEffectResult = SkillEffectResult.new(1)
	var working: BattleCombatantState = actor.snapshot()
	for status: BattleStatusEffect in previous.values():
		if status.data.kind != kind or status.remaining <= 0 or status.refreshed_turn == turn \
				or not working.statuses.has(status.instance_id):
			continue
		if working.health > 0 and kind in [SkillEffectData.Kind.BURN, SkillEffectData.Kind.POISON]:
			result.damage[0] += _take_damage(working, status.power, status.data).x
		working.consume_status_instance(status.instance_id)
	result.caster = working
	return result


static func tick_modifiers(actor: BattleCombatantState, previous: Dictionary[int, BattleStatusEffect], turn: int) -> BattleCombatantState:
	var working: BattleCombatantState = actor.snapshot()
	for key: int in previous:
		if previous[key].data.kind == SkillEffectData.Kind.MODIFY_STAT and previous[key].refreshed_turn != turn \
				and working.statuses.has(key) and working.statuses[key].refreshed_turn != turn:
			working.consume_status_instance(key)
	return working

# --- Private ---

static func _copy_actors(actors: Array[BattleCombatantState]) -> Array[BattleCombatantState]:
	var result: Array[BattleCombatantState] = []
	for actor: BattleCombatantState in actors:
		result.append(actor.snapshot())
	return result


static func _resolve_skill(skill: SkillData, caster: BattleCombatantState,
		opponents: Array[BattleCombatantState], target: int, turn: int) -> SkillEffectResult:
	var result: SkillEffectResult = SkillEffectResult.new(opponents.size())
	if skill == null or caster.health <= 0:
		return result
	target = select_target(skill, opponents, target)
	for effect: SkillEffectData in skill.effects:
		if caster.health <= 0:
			break
		if effect.target == SkillEffectData.Target.SELF:
			_apply_to(effect, skill, caster, caster, -1, turn, result)
		elif effect.target == SkillEffectData.Target.PET:
			if caster.pet != null:
				_apply_to(effect, skill, caster, caster.pet, -1, turn, result)
		elif effect.target in [SkillEffectData.Target.DISTRIBUTED_OPPONENTS, SkillEffectData.Target.WEAKEST_OPPONENTS]:
			var budget: int = maxi(1, power(effect, caster) + caster.stat_modifier(Constants.CombatStat.OUTGOING_DAMAGE))
			for point: int in budget:
				var alive: Array[int] = []
				for index: int in opponents.size():
					if opponents[index].health > 0:
						alive.append(index)
				if alive.is_empty() or caster.health <= 0:
					break
				var index: int = alive[point % alive.size()]
				if effect.target == SkillEffectData.Target.WEAKEST_OPPONENTS:
					index = alive[0]
					for candidate: int in alive:
						if opponents[candidate].health < opponents[index].health:
							index = candidate
				_hit(effect, caster, opponents[index], index, 1, result)
		else:
			for index: int in opponents.size():
				if caster.health <= 0:
					break
				if effect.target == SkillEffectData.Target.ALL_OPPONENTS or index == target:
					_apply_to(effect, skill, caster, opponents[index], index, turn, result)
	return result


static func _apply_to(effect: SkillEffectData, skill: SkillData, caster: BattleCombatantState,
		target: BattleCombatantState, index: int, turn: int, result: SkillEffectResult) -> void:
	if target.health <= 0 or (effect.requires_wound and (index < 0 or result.damage[index] <= 0)):
		return
	match effect.kind:
		SkillEffectData.Kind.DAMAGE:
			var raw: int = power(effect, caster) + caster.stat_modifier(Constants.CombatStat.OUTGOING_DAMAGE)
			raw += effect.damage_per_debuff * target.debuff_count()
			_hit(effect, caster, target, index, maxi(1, raw), result)
		SkillEffectData.Kind.HEAL:
			var healed: int = mini(power(effect, caster), target.data.max_health - target.health)
			target.health += healed
			result.healing += healed
		SkillEffectData.Kind.SHIELD:
			result.shielding += target.gain_shield(effect, power(effect, caster), turn)
		SkillEffectData.Kind.SUMMON:
			if caster.pet == null or caster.pet.health <= 0:
				caster.pet = BattleCombatantState.new()
			caster.pet.summon(skill.pet, caster.stat_value(Constants.CombatStat.SUMMONING))
		_:
			target.apply_status(effect, turn, power(effect, caster))
			if index >= 0:
				result.applied[index][effect.kind] = true


static func _hit(effect: SkillEffectData, caster: BattleCombatantState,
		target: BattleCombatantState, index: int, raw: int, result: SkillEffectResult) -> void:
	var dealt: Vector2i = _take_damage(target, raw, effect)
	if index >= 0:
		result.damage[index] += dealt.x
	result.absorbed += dealt.y
	if target.status_turns(SkillEffectData.Kind.REFLECT) > 0:
		var reflection: BattleStatusEffect = target.first_status(SkillEffectData.Kind.REFLECT)
		result.reflected += _take_damage(caster, reflection.power, reflection.data).x
		target.consume_status(SkillEffectData.Kind.REFLECT)


static func _take_damage(target: BattleCombatantState, raw: int, effect: SkillEffectData) -> Vector2i:
	if raw <= 0 or target.health <= 0:
		return Vector2i.ZERO
	var defense: int = 0 if effect.bypass_defense else maxi(0, target.stat_value(Constants.CombatStat.DEFENSE) - effect.defense_piercing)
	if effect.kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN]:
		raw += target.stat_value(Constants.CombatStat.DOT_VULNERABILITY)
	var damage: int = maxi(1, raw - defense)
	var shielded: int = target.absorb_damage(damage)
	var lost: int = mini(target.health, damage - shielded)
	target.health -= lost
	return Vector2i(lost, shielded)
