class_name BattleCombatantState extends RefCounted

# --- Constants ---

const PET_SCALING_BUFFS: Array[SkillEffectData] = [
	preload("res://game_data/skill_effect/common/summoning_strength.tres"),
	preload("res://game_data/skill_effect/common/summoning_magic.tres"),
]

# --- State ---

var data: CharacterData
# Read-only to callers; status changes go through this object's methods.
var statuses: Dictionary[int, BattleStatusEffect] = {}
var pet: BattleCombatantState
var summon_data: PetData
var form: int = 0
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
	statuses.clear()
	pet = null
	summon_data = null
	form = 0
	_recalculate_effective_stats()


func summon(content: PetData, owner_magic: float) -> void:
	# Health is fixed at summoning; later offensive scaling must not heal or wound the pet.
	var stats: EnemyData = content.actor.duplicate() as EnemyData
	stats.max_health += floori(owner_magic * content.magic_scaling)
	configure(stats, [stats.max_health], 0)
	summon_data = content
	refresh_magic_scaling(owner_magic)


func refresh_magic_scaling(owner_magic: float) -> void:
	if summon_data == null:
		return
	var bonus: int = floori(owner_magic * summon_data.magic_scaling)
	for effect: SkillEffectData in PET_SCALING_BUFFS:
		_set_status_power(effect, bonus)


func can_upgrade() -> bool:
	return summon_data != null and form < summon_data.upgrades.size()


func upgrade(owner_magic: float) -> void:
	assert(can_upgrade(), "Pet upgrade requires a remaining form.")
	var previous: EnemyData = summon_data.actor if form == 0 else summon_data.upgrades[form - 1]
	var incoming: EnemyData = summon_data.upgrades[form].duplicate() as EnemyData
	# Keep the original summoning HP bonus and all wounds/statuses; no replacement heal.
	incoming.max_health += data.max_health - previous.max_health
	health += incoming.max_health - data.max_health
	data = incoming
	form += 1
	_recalculate_effective_stats()
	refresh_magic_scaling(owner_magic)


func attack_power() -> int:
	return roundi(stat_value(Constants.CombatStat.STRENGTH))


func stat_value(stat: Constants.CombatStat) -> float:
	return _effective_stats.get(stat, 0.0)


func shield_amount(include_hidden: bool = true) -> int:
	return roundi(status_power(SkillEffectData.Kind.SHIELD, include_hidden))


func gain_shield(effect: SkillEffectData, power: int, turn: int) -> int:
	var incoming: int = clampi(power, 0, Constants.MAX_SHIELD)
	var gained: int = maxi(0, incoming - shield_amount())
	if gained == 0:
		return 0
	apply_status(effect, turn, incoming)
	return gained


func absorb_damage(amount: int) -> int:
	for status: BattleStatusEffect in statuses.values():
		if status.data.kind != SkillEffectData.Kind.SHIELD or amount <= 0:
			continue
		status.power -= 1.0
		if status.power <= 0.0:
			statuses.erase(status.instance_id)
		return amount
	return 0


func status_power(kind: SkillEffectData.Kind, include_hidden: bool = true) -> float:
	var total: float = 0.0
	for status: BattleStatusEffect in statuses.values():
		if status.is_active() and status.data.kind == kind and (include_hidden or not status.data.hidden):
			total += status.power
	return total


func status_turns(kind: SkillEffectData.Kind, include_hidden: bool = true) -> int:
	var remaining: int = 0
	for status: BattleStatusEffect in statuses.values():
		if status.data.kind == kind and (include_hidden or not status.data.hidden):
			remaining = maxi(remaining, status.remaining)
	return remaining


func modifier_turns(stat: Constants.CombatStat, sign: int, include_hidden: bool = true) -> int:
	var remaining: int = 0
	for status: BattleStatusEffect in statuses.values():
		if status.data.changes_stat() and status.data.modified_stat == stat and status.data.modifier_sign == sign \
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
				or status.data.kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN, SkillEffectData.Kind.WEAKEN]):
			result.append(status.snapshot())
	return result


func apply_status(effect: SkillEffectData, turn: int, resolved_power: float = -1.0) -> void:
	var status: BattleStatusEffect
	# Only periodic damage stacks. Other effects share one slot per status key.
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
	var incoming: float = resolved_power if resolved_power >= 0.0 else effect.magnitude
	if status.data == null or incoming >= status.power:
		status.data = effect
	status.power = maxf(status.power, incoming)
	status.remaining = -1 if status.remaining == -1 or effect.duration == -1 else maxi(status.remaining, effect.duration)
	if effect.kind == SkillEffectData.Kind.SHIELD:
		status.remaining = 1
	status.total_duration = -1 if status.remaining == -1 else maxi(status.total_duration, status.remaining)
	status.refreshed_turn = turn
	status.application_revision += 1
	if effect.changes_stat():
		_recalculate_effective_stats()


func apply_status_snapshot(source: BattleStatusEffect) -> void:
	if not source.is_active():
		remove_status(source.instance_id)
		return
	var previous: BattleStatusEffect = statuses.get(source.instance_id)
	var modifier_changed: bool = previous == null or previous.data != source.data or previous.power != source.power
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
	health = source.health
	statuses = source.snapshot_statuses()
	_effective_stats = source._effective_stats.duplicate()
	_next_status_id = source._next_status_id
	summon_data = source.summon_data
	form = source.form
	if source.pet == null:
		pet = null
	elif pet == null:
		pet = source.pet.snapshot()
	else:
		pet.apply_snapshot(source.pet)

# --- Private ---

func _set_status_power(effect: SkillEffectData, power: float) -> void:
	for status: BattleStatusEffect in statuses.values():
		if status.data.id != effect.id:
			continue
		if power <= 0.0:
			remove_status(status.instance_id)
		elif not is_equal_approx(status.power, power):
			status.power = power
			status.application_revision += 1
			if status.data.changes_stat():
				_recalculate_effective_stats()
		return
	if power > 0.0:
		apply_status(effect, 0, power)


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
			bonuses[stat] = bonuses.get(stat, 0.0) + status.power * status.data.modifier_sign
		elif status.data.modifier_sign > 0:
			increases[stat] = increases.get(stat, 0.0) + status.power
		else:
			decreases[stat] = decreases.get(stat, 0.0) + status.power
	for stat: Constants.CombatStat in Constants.CombatStat.values():
		var modifier: float = minf(increases.get(stat, 0.0), Constants.MAX_STAT_MODIFIER) \
			- minf(decreases.get(stat, 0.0), Constants.MAX_STAT_MODIFIER)
		var base: int = BattleBalance.stat_value(data, stat)
		_effective_stats[stat] = maxf(0.0, (base + bonuses.get(stat, 0.0)) * (1.0 + modifier))
