class_name BattleCombatantState extends RefCounted

# --- State ---

var data: CharacterData
# Снаружи — только чтение; эффекты меняются через методы этого объекта.
var statuses: Dictionary[int, BattleStatusEffect] = {}
var pet: BattleCombatantState
var ready_turn: Dictionary[SkillData, int] = {}
var _health: Array[int] = [0]
var _slot: int = 0
var _next_status_id: int = 0
var _effective_stats: Dictionary[int, float] = {}

var health: int:
	get:
		return _health[_slot]
	set(value):
		_health[_slot] = maxi(0, value)


# --- Public ---

func configure(stats: CharacterData, health_pool: Array[int], slot: int) -> void:
	data = stats
	_health = health_pool
	_slot = slot
	ready_turn.clear()
	statuses.clear()
	pet = null
	_recalculate_effective_stats()



func attack_power() -> int:
	return roundi(stat_value(Constants.CombatStat.STRENGTH))


func stat_value(stat: Constants.CombatStat) -> float:
	return _effective_stats.get(stat, 0.0)


func shield_amount(include_hidden: bool = true) -> int:
	var status: BattleStatusEffect = first_status(SkillEffectData.Kind.SHIELD)
	return status.shield_hp if status != null and (include_hidden or not status.data.hidden) else 0


func shield_capacity(include_hidden: bool = true) -> int:
	var status: BattleStatusEffect = first_status(SkillEffectData.Kind.SHIELD)
	return status.shield_capacity if status != null and (include_hidden or not status.data.hidden) else 0


func gain_shield(effect: SkillEffectData, turn: int) -> int:
	var incoming: int = effect.shield_hp
	var gained: int = maxi(0, incoming - shield_amount())
	if gained == 0:
		return 0
	apply_status(effect, turn)
	return gained


func absorb_damage(amount: int) -> int:
	for status: BattleStatusEffect in statuses.values():
		if status.data.kind != SkillEffectData.Kind.SHIELD or amount <= 0:
			continue
		var absorbed: int = mini(amount, status.shield_hp)
		status.shield_hp -= absorbed
		if status.shield_hp <= 0:
			statuses.erase(status.instance_id)
		return absorbed
	return 0


func status_turns(kind: SkillEffectData.Kind, include_hidden: bool = true) -> int:
	var remaining: int = 0
	for status: BattleStatusEffect in statuses.values():
		if status.data.kind == kind and (include_hidden or not status.data.hidden):
			remaining = maxi(remaining, status.remaining)
	return remaining


func modifier_turns(stat: Constants.CombatStat, modifier_sign: int, include_hidden: bool = true) -> int:
	var remaining: int = 0
	for status: BattleStatusEffect in statuses.values():
		if status.data.changes_stat() and status.data.modified_stat == stat and status.data.modifier_sign == modifier_sign \
				and (include_hidden or not status.data.hidden):
			remaining = maxi(remaining, status.remaining)
	return remaining


func first_status(kind: SkillEffectData.Kind) -> BattleStatusEffect:
	for status: BattleStatusEffect in statuses.values():
		if status.is_active() and status.data.kind == kind:
			return status
	return null


func timed_statuses() -> Array[BattleStatusEffect]:
	var result: Array[BattleStatusEffect] = []
	if health <= 0:
		return result
	for status: BattleStatusEffect in statuses.values():
		if status.is_active() and not status.data.hidden and (status.data.changes_stat()
				or status.data.kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN, SkillEffectData.Kind.WEAKEN,
					SkillEffectData.Kind.FROST, SkillEffectData.Kind.CHARGE, SkillEffectData.Kind.VULNERABILITY, SkillEffectData.Kind.WATER_GUARD]):
			result.append(status.snapshot())
	return result


func apply_status(effect: SkillEffectData, turn: int, damage: float = 0.0) -> void:
	var status: BattleStatusEffect
	# Складываются только наложения периодического урона; прочие используют один слот на ключ.
	if not effect.is_periodic():
		for existing: BattleStatusEffect in statuses.values():
			if existing.is_active() and existing.data.status_key() == effect.status_key():
				status = existing
				break
	if status == null:
		status = BattleStatusEffect.new()
		_next_status_id += 1
		status.instance_id = _next_status_id
		statuses[status.instance_id] = status
	match effect.kind:
		SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN, SkillEffectData.Kind.REFLECT:
			if status.data == null or damage >= status.damage:
				status.data = effect
			status.damage = maxf(status.damage, damage)
		SkillEffectData.Kind.SHIELD:
			if status.data == null or effect.shield_hp >= status.shield_hp:
				status.data = effect
			status.shield_hp = maxi(status.shield_hp, effect.shield_hp)
			status.shield_capacity = status.shield_hp
		SkillEffectData.Kind.MODIFY_STAT, SkillEffectData.Kind.WEAKEN:
			if status.data == null or effect.stat_change_fraction >= status.stat_change_fraction:
				status.data = effect
			status.stat_change_fraction = maxf(status.stat_change_fraction, effect.stat_change_fraction)
		SkillEffectData.Kind.ADD_STAT:
			if status.data == null or effect.stat_change_points >= status.stat_change_points:
				status.data = effect
			status.stat_change_points = maxi(status.stat_change_points, effect.stat_change_points)
		SkillEffectData.Kind.FREEZE, SkillEffectData.Kind.FROST, SkillEffectData.Kind.CHARGE, \
				SkillEffectData.Kind.VULNERABILITY, SkillEffectData.Kind.WATER_GUARD:
			status.data = effect
	status.remaining = -1 if status.remaining == -1 or effect.duration == -1 else maxi(status.remaining, effect.duration)
	if effect.kind == SkillEffectData.Kind.SHIELD:
		status.remaining = 1
	status.total_duration = -1 if status.remaining == -1 else maxi(status.total_duration, status.remaining)
	status.refreshed_turn = turn
	status.application_revision += 1
	if effect.changes_stat():
		_recalculate_effective_stats()


func add_stack(mark: SkillEffectData, limit: int, turn: int) -> bool:
	var count: int = mini(limit, status_turns(mark.kind) + 1)
	apply_status(mark, turn)
	var status: BattleStatusEffect = first_status(mark.kind)
	status.remaining = count
	status.total_duration = limit
	return count == limit


func clear_mark(kind: SkillEffectData.Kind) -> void:
	var status: BattleStatusEffect = first_status(kind)
	if status != null:
		remove_status(status.instance_id)


func apply_status_snapshot(source: BattleStatusEffect) -> void:
	if not source.is_active():
		remove_status(source.instance_id)
		return
	var previous: BattleStatusEffect = statuses.get(source.instance_id)
	var modifier_changed: bool = previous == null or previous.data != source.data \
		or previous.stat_change_fraction != source.stat_change_fraction or previous.stat_change_points != source.stat_change_points
	statuses[source.instance_id] = source.snapshot()
	_next_status_id = maxi(_next_status_id, source.instance_id)
	if modifier_changed and (source.data.changes_stat() or previous != null and previous.data.changes_stat()):
		_recalculate_effective_stats()


func remove_status(instance_id: int) -> void:
	var status: BattleStatusEffect = statuses.get(instance_id)
	if status == null:
		return
	statuses.erase(instance_id)
	if status.data.changes_stat():
		_recalculate_effective_stats()


func clear_statuses() -> void:
	if statuses.is_empty():
		return
	statuses.clear()
	_recalculate_effective_stats()


func has_debuff() -> bool:
	for status: BattleStatusEffect in statuses.values():
		if status.is_active() and status.data.is_debuff():
			return true
	return false


func cleanse() -> void:
	for id: int in statuses.keys():
		if statuses[id].data.is_debuff():
			remove_status(id)


func consume_modifier_charges(stats: Array[Constants.CombatStat], previous: Dictionary[int, BattleStatusEffect]) -> void:
	for status: BattleStatusEffect in previous.values():
		if status.data.changes_stat() and status.data.modified_stat in stats and statuses.has(status.instance_id) \
				and statuses[status.instance_id].application_revision == status.application_revision:
			consume_status_instance(status.instance_id)


func consume_status(kind: int) -> void:
	for status: BattleStatusEffect in statuses.values():
		if status.is_active() and status.data.kind == kind:
			consume_status_instance(status.instance_id)
			return


func consume_status_instance(instance_id: int) -> void:
	var status: BattleStatusEffect = statuses.get(instance_id)
	if status == null or status.remaining == -1:
		return
	status.remaining -= 1
	if status.remaining <= 0:
		remove_status(instance_id)


func snapshot_statuses() -> Dictionary[int, BattleStatusEffect]:
	var result: Dictionary[int, BattleStatusEffect] = {}
	for kind: int in statuses:
		result[kind] = statuses[kind].snapshot()
	return result


func snapshot() -> BattleCombatantState:
	var result: BattleCombatantState = BattleCombatantState.new()
	result.apply_snapshot(self)
	return result


func apply_snapshot(source: BattleCombatantState) -> void:
	data = source.data
	ready_turn = source.ready_turn.duplicate()
	health = source.health
	statuses = source.snapshot_statuses()
	_effective_stats = source._effective_stats.duplicate()
	_next_status_id = source._next_status_id
	if source.pet == null:
		pet = null
	elif pet == null:
		pet = source.pet.snapshot()
	else:
		pet.apply_snapshot(source.pet)

# --- Private ---

func _recalculate_effective_stats() -> void:
	_effective_stats.clear()
	var increases: Dictionary[int, float] = {}
	var decreases: Dictionary[int, float] = {}
	var bonuses: Dictionary[int, float] = {}
	for status: BattleStatusEffect in statuses.values():
		if not status.is_active() or not status.data.changes_stat():
			continue
		var stat: Constants.CombatStat = status.data.modified_stat
		if status.data.kind == SkillEffectData.Kind.ADD_STAT:
			bonuses[stat] = bonuses.get(stat, 0.0) + status.stat_change_points * status.data.modifier_sign
		elif status.data.modifier_sign > 0:
			increases[stat] = increases.get(stat, 0.0) + status.stat_change_fraction
		else:
			decreases[stat] = decreases.get(stat, 0.0) + status.stat_change_fraction
	for stat: Constants.CombatStat in Constants.CombatStat.values():
		var modifier: float = minf(increases.get(stat, 0.0), Constants.MAX_STAT_MODIFIER) \
			- minf(decreases.get(stat, 0.0), Constants.MAX_STAT_MODIFIER)
		var base: int = BattleBalance.stat_value(data, stat)
		_effective_stats[stat] = maxf(0.0, (base + bonuses.get(stat, 0.0)) * (1.0 + modifier))
