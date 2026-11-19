class_name SkillEffectResolver extends RefCounted

# --- Public ---

# Neither caster nor target has a player/enemy flag. Both sides execute the same
# SkillData and SkillEffectData; BattleSession supplies only turn/trigger context.
static func action(skills: Array[SkillData], caster: BattleCombatantState,
		opponents: Array[BattleCombatantState], target: int, turn: int) -> SkillEffectResult:
	var result: SkillEffectResult = SkillEffectResult.new(opponents.size())
	if caster.health <= 0 or target < 0 or target >= opponents.size():
		return result
	var victim: BattleCombatantState = opponents[target]
	if victim.status_turns(SkillEffectData.Kind.FREEZE) > 0:
		victim.consume_status(SkillEffectData.Kind.FREEZE)
		result.frozen = true
		return result
	for skill: SkillData in skills:
		result.merge(apply(skill, caster, opponents, target, turn))
	return result


static func apply(skill: SkillData, caster: BattleCombatantState,
		opponents: Array[BattleCombatantState], target: int, turn: int) -> SkillEffectResult:
	var result: SkillEffectResult = SkillEffectResult.new(opponents.size())
	if skill == null or caster.health <= 0:
		return result
	# Retarget once at cast time, not between a hit and its attached status.
	target = select_target(skill, opponents, target)
	for effect: SkillEffectData in skill.effects:
		if caster.health <= 0:
			break # A reflected lethal hit cannot be followed by healing/resurrection.
		if effect.target == SkillEffectData.Target.SELF:
			_apply_to(effect, caster, caster, -1, turn, result)
		elif effect.target == SkillEffectData.Target.PET:
			if caster.pet != null:
				_apply_to(effect, caster, caster.pet.actor, -1, turn, result)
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
					_apply_to(effect, caster, opponents[index], index, turn, result)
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
	# Legacy callers can explicitly select a slot; data-driven rules override it.
	if skill.target_rule == Constants.TargetRule.FIRST_ALIVE and not skill.ordinary_attack \
			and fallback >= 0 and fallback < opponents.size() and opponents[fallback].health > 0:
		return fallback
	return chosen


static func power(effect: SkillEffectData, caster: BattleCombatantState) -> int:
	if effect.use_attack:
		return caster.attack_power()
	return effect.power + floori(caster.stat_value(effect.scaling_stat) * effect.scaling)


static func tick(actor: BattleCombatantState, kind: SkillEffectData.Kind,
		previous: Dictionary[int, BattleStatusEffect], turn: int) -> int:
	if not previous.has(kind) or previous[kind].remaining <= 0:
		return 0
	var status: BattleStatusEffect = previous[kind]
	var damage: int = 0
	if actor.health > 0 and kind in [SkillEffectData.Kind.BURN, SkillEffectData.Kind.POISON]:
		damage = _take_damage(actor, status.power, status.data).x
	# New applications wait until the next answer. A refresh keeps its new
	# duration, but the previous application still ticks with its previous power.
	if actor.statuses.has(kind) and actor.statuses[kind].refreshed_turn != turn:
		actor.consume_status(kind)
	return damage


static func tick_modifiers(actor: BattleCombatantState, previous: Dictionary[int, BattleStatusEffect], turn: int) -> void:
	for key: int in previous:
		if previous[key].data.kind == SkillEffectData.Kind.MODIFY_STAT and actor.statuses.has(key) \
				and actor.statuses[key].refreshed_turn != turn:
			actor.consume_status(key)


# --- Private ---

static func _apply_to(effect: SkillEffectData, caster: BattleCombatantState,
		target: BattleCombatantState, index: int, turn: int, result: SkillEffectResult) -> void:
	if target.health <= 0:
		return
	if effect.requires_wound and (index < 0 or result.damage[index] <= 0):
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
			var gained: int = mini(power(effect, caster), target.max_shield - target.shield)
			target.shield += gained
			result.shielding += gained
		SkillEffectData.Kind.SUMMON:
			if caster.pet == null or caster.pet.actor.health <= 0:
				caster.pet = BattlePetState.new()
			caster.pet.summon(effect.pet, caster.stat_value(Constants.CombatStat.SUMMONING))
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
		var reflection: BattleStatusEffect = target.statuses[SkillEffectData.Kind.REFLECT]
		result.reflected += _take_damage(caster, reflection.power, reflection.data).x
		target.consume_status(SkillEffectData.Kind.REFLECT)


static func _take_damage(target: BattleCombatantState, raw: int, effect: SkillEffectData) -> Vector2i:
	if raw <= 0 or target.health <= 0:
		return Vector2i.ZERO
	var defense: int = 0 if effect.bypass_defense else target.data.defense
	var armor: int = 0 if effect.bypass_armor else maxi(0, target.armor - effect.armor_piercing)
	if not effect.bypass_defense or not effect.bypass_armor:
		defense = maxi(0, defense + armor + target.stat_modifier(Constants.CombatStat.DEFENSE))
		armor = 0
	if effect.kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN]:
		raw += target.stat_value(Constants.CombatStat.DOT_VULNERABILITY)
	# Permanent defense reduces each hit, but cannot make the actor invulnerable.
	# Only a skill shield is a consumable pool and can fully block the remainder.
	var damage: int = maxi(1, raw - defense - armor)
	var shielded: int = mini(target.shield, damage)
	target.shield -= shielded
	var lost: int = mini(target.health, damage - shielded)
	target.health -= lost
	return Vector2i(lost, shielded)


static func _first_alive(opponents: Array[BattleCombatantState]) -> int:
	for index: int in opponents.size():
		if opponents[index].health > 0:
			return index
	return -1
