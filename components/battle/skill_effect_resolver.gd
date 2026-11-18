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
	if target < 0 or target >= opponents.size() or opponents[target].health <= 0:
		target = _first_alive(opponents)
	for effect: SkillEffectData in skill.effects:
		if caster.health <= 0:
			break # A reflected lethal hit cannot be followed by healing/resurrection.
		if effect.target == SkillEffectData.Target.SELF:
			_apply_to(effect, caster, caster, -1, turn, result)
		elif effect.target in [SkillEffectData.Target.DISTRIBUTED_OPPONENTS, SkillEffectData.Target.WEAKEST_OPPONENTS]:
			for point: int in effect.power:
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


# --- Private ---

static func _apply_to(effect: SkillEffectData, caster: BattleCombatantState,
		target: BattleCombatantState, index: int, turn: int, result: SkillEffectResult) -> void:
	if target.health <= 0:
		return
	if effect.requires_wound and (index < 0 or result.damage[index] <= 0):
		return
	match effect.kind:
		SkillEffectData.Kind.DAMAGE:
			_hit(effect, caster, target, index, caster.attack_power() if effect.use_attack else effect.power, result)
		SkillEffectData.Kind.HEAL:
			var healed: int = mini(effect.power, target.data.max_health - target.health)
			target.health += healed
			result.healing += healed
		SkillEffectData.Kind.SHIELD:
			var gained: int = mini(effect.power, target.max_shield - target.shield)
			target.shield += gained
			result.shielding += gained
		_:
			target.apply_status(effect, turn)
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
