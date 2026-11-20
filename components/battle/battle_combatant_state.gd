class_name BattleCombatantState extends RefCounted

# --- State ---

var data: CharacterData
var base_strength: int = 1
var statuses: Dictionary[int, BattleStatusEffect] = {}
var pet: BattleCombatantState
var summon_data: PetData
var form: int = 0
var _health: Array[int] = [0]
var _slot: int = 0
var _next_status_id: int = 0

var health: int:
	get:
		return _health[_slot]
	set(value):
		_health[_slot] = maxi(0, value)


# --- Public ---

func configure(stats: CharacterData, health_pool: Array[int], slot: int) -> void:
	data = stats
	base_strength = data.strength if data != null else 0
	_health = health_pool
	_slot = slot
	statuses.clear()
	pet = null
	summon_data = null
	form = 0


func summon(content: PetData, owner_summoning: int) -> void:
	if summon_data == null:
		configure(content.forms[0], [content.forms[0].max_health], 0)
		summon_data = content
	elif form < summon_data.forms.size() - 1:
		form += 1
		data = summon_data.forms[form]
	else:
		health = data.max_health
		return
	health = data.max_health
	refresh_summoning(owner_summoning)


func refresh_summoning(owner_summoning: int) -> void:
	if summon_data != null:
		base_strength = data.strength + floori(owner_summoning * summon_data.summoning_scaling)


func attack_power() -> int:
	return maxi(1, stat_value(Constants.CombatStat.STRENGTH) - status_power(SkillEffectData.Kind.WEAKEN))


func stat_value(stat: Constants.CombatStat) -> int:
	var base: int = base_strength if stat == Constants.CombatStat.STRENGTH else BattleBalance.stat_value(data, stat)
	return maxi(0, base + stat_modifier(stat))


func shield_amount() -> int:
	return status_power(SkillEffectData.Kind.SHIELD)


func gain_shield(effect: SkillEffectData, power: int, turn: int) -> int:
	var gained: int = clampi(power, 0, Constants.MAX_SHIELD - shield_amount())
	if gained == 0:
		return 0
	var status: BattleStatusEffect = first_status(SkillEffectData.Kind.SHIELD)
	if status == null:
		apply_status(effect, turn, 0)
		status = first_status(SkillEffectData.Kind.SHIELD)
	status.power += gained
	return gained


func absorb_damage(amount: int) -> int:
	var absorbed: int = 0
	for status: BattleStatusEffect in statuses.values():
		if status.data.kind != SkillEffectData.Kind.SHIELD:
			continue
		var used: int = mini(status.power, amount - absorbed)
		status.power -= used
		absorbed += used
		if status.power == 0:
			statuses.erase(status.instance_id)
		if absorbed == amount:
			break
	return absorbed


func stat_modifier(stat: Constants.CombatStat) -> int:
	var total: int = 0
	for status: BattleStatusEffect in statuses.values():
		if status.remaining > 0 and status.data.kind == SkillEffectData.Kind.MODIFY_STAT and status.data.modified_stat == stat:
			total += status.power * status.data.modifier_sign
	return total


func debuff_count() -> int:
	# Keep the existing bonus per debuff family, not per independent poison copy.
	var kinds: Dictionary[int, bool] = {}
	for status: BattleStatusEffect in statuses.values():
		if status.remaining > 0 and status.data.is_debuff():
			kinds[status.data.status_key()] = true
	return kinds.size()


func status_power(kind: SkillEffectData.Kind) -> int:
	var total: int = 0
	for status: BattleStatusEffect in statuses.values():
		if status.remaining > 0 and status.data.kind == kind:
			total += status.power
	return total


func status_turns(kind: SkillEffectData.Kind) -> int:
	var remaining: int = 0
	for status: BattleStatusEffect in statuses.values():
		if status.data.kind == kind:
			remaining = maxi(remaining, status.remaining)
	return remaining


func first_status(kind: SkillEffectData.Kind) -> BattleStatusEffect:
	for status: BattleStatusEffect in statuses.values():
		if status.remaining > 0 and status.data.kind == kind:
			return status
	return null


func timed_statuses() -> Array[BattleStatusEffect]:
	var result: Array[BattleStatusEffect] = []
	if health <= 0:
		return result
	for status: BattleStatusEffect in statuses.values():
		if status.remaining > 0 and status.data.kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN,
				SkillEffectData.Kind.WEAKEN, SkillEffectData.Kind.MODIFY_STAT]:
			result.append(status.snapshot())
	return result


func apply_status(effect: SkillEffectData, turn: int, resolved_power: int = -1) -> void:
	var status: BattleStatusEffect
	# Harmful applications never refresh another instance. Helpful charge effects
	# and pet buffs retain their original strongest/refresh behavior.
	if not effect.is_debuff():
		for existing: BattleStatusEffect in statuses.values():
			if existing.remaining > 0 and existing.data.status_key() == effect.status_key():
				status = existing
				break
	if status == null:
		status = BattleStatusEffect.new()
		_next_status_id += 1
		status.instance_id = _next_status_id
		statuses[status.instance_id] = status
	status.data = effect
	status.power = maxi(status.power, resolved_power if resolved_power >= 0 else effect.power)
	status.remaining = maxi(status.remaining, effect.duration)
	if effect.kind == SkillEffectData.Kind.SHIELD:
		status.remaining = 1
	status.total_duration = maxi(status.total_duration, status.remaining)
	status.refreshed_turn = turn
	status.application_revision += 1


func consume_status(kind: int) -> void:
	for status: BattleStatusEffect in statuses.values():
		if status.remaining > 0 and status.data.kind == kind:
			consume_status_instance(status.instance_id)
			return


func consume_status_instance(instance_id: int) -> void:
	if not statuses.has(instance_id):
		return
	statuses[instance_id].remaining -= 1
	if statuses[instance_id].remaining <= 0:
		statuses.erase(instance_id)


func snapshot_statuses() -> Dictionary[int, BattleStatusEffect]:
	var result: Dictionary[int, BattleStatusEffect] = {}
	for kind: int in statuses:
		result[kind] = statuses[kind].snapshot()
	return result


func snapshot() -> BattleCombatantState:
	var result: BattleCombatantState = BattleCombatantState.new()
	result.configure(data, [health], 0)
	result.apply_snapshot(self)
	return result


func apply_snapshot(source: BattleCombatantState) -> void:
	data = source.data
	base_strength = source.base_strength
	health = source.health
	statuses = source.snapshot_statuses()
	_next_status_id = source._next_status_id
	summon_data = source.summon_data
	form = source.form
	if source.pet == null:
		pet = null
	elif pet == null:
		pet = source.pet.snapshot()
	else:
		pet.apply_snapshot(source.pet)
