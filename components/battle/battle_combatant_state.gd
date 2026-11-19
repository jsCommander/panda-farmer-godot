class_name BattleCombatantState extends RefCounted

# --- State ---

var data: CombatantData
var base_attack: int = 1
var armor: int = 0 # Permanent equipment defense; never a consumable shield.
var shield: int = 0
var max_shield: int = 5
var statuses: Dictionary[int, BattleStatusEffect] = {}
var pet: BattlePetState
var _health: Array[int] = [0]
var _slot: int = 0

var health: int:
	get:
		return _health[_slot]
	set(value):
		_health[_slot] = maxi(0, value)


# --- Public ---

func configure(combatant: CombatantData, health_pool: Array[int], slot: int, shield_limit: int) -> void:
	data = combatant
	base_attack = data.attack
	_health = health_pool
	_slot = slot
	max_shield = shield_limit
	armor = 0
	shield = 0
	statuses.clear()
	pet = null


func attack_power() -> int:
	return maxi(1, stat_value(Constants.CombatStat.STRENGTH) - status_power(SkillEffectData.Kind.WEAKEN))


func stat_value(stat: Constants.CombatStat) -> int:
	var base: int = 0
	match stat:
		Constants.CombatStat.STRENGTH:
			base = base_attack
		Constants.CombatStat.MAGIC:
			base = data.magic
		Constants.CombatStat.SUMMONING:
			base = data.summoning
		Constants.CombatStat.DEFENSE:
			base = data.defense + armor
	return maxi(0, base + stat_modifier(stat))


func stat_modifier(stat: Constants.CombatStat) -> int:
	var total: int = 0
	for status: BattleStatusEffect in statuses.values():
		if status.remaining > 0 and status.data.kind == SkillEffectData.Kind.MODIFY_STAT and status.data.modified_stat == stat:
			total += status.power * status.data.modifier_sign
	return total


func debuff_count() -> int:
	var count: int = 0
	for status: BattleStatusEffect in statuses.values():
		if status.remaining > 0 and (status.data.kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN, SkillEffectData.Kind.WEAKEN]
				or (status.data.kind == SkillEffectData.Kind.MODIFY_STAT and
				((status.data.modifier_sign < 0 and status.data.modified_stat != Constants.CombatStat.DOT_VULNERABILITY)
				or (status.data.modifier_sign > 0 and status.data.modified_stat == Constants.CombatStat.DOT_VULNERABILITY)))):
			count += 1
	return count


func status_power(kind: SkillEffectData.Kind) -> int:
	return statuses[kind].power if status_turns(kind) > 0 else 0


func status_turns(kind: SkillEffectData.Kind) -> int:
	return statuses[kind].remaining if statuses.has(kind) else 0


func apply_status(effect: SkillEffectData, turn: int, resolved_power: int = -1) -> void:
	var key: int = effect.status_key()
	var status: BattleStatusEffect = statuses.get(key)
	if status == null or status.remaining <= 0:
		status = BattleStatusEffect.new()
		statuses[key] = status
	status.data = effect
	status.power = maxi(status.power, resolved_power if resolved_power >= 0 else effect.power)
	status.remaining = maxi(status.remaining, effect.duration)
	status.refreshed_turn = turn


func consume_status(kind: int) -> void:
	if not statuses.has(kind):
		return
	statuses[kind].remaining -= 1
	if statuses[kind].remaining <= 0:
		statuses.erase(kind)


func snapshot_statuses() -> Dictionary[int, BattleStatusEffect]:
	var result: Dictionary[int, BattleStatusEffect] = {}
	for kind: int in statuses:
		result[kind] = statuses[kind].snapshot()
	return result
