class_name BattleCombatantState extends RefCounted

# --- State ---

var data: CombatantData
var base_attack: int = 1
var armor: int = 0 # Permanent equipment defense; never a consumable shield.
var shield: int = 0
var max_shield: int = 5
var statuses: Dictionary[int, BattleStatusEffect] = {}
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


func attack_power() -> int:
	return maxi(1, base_attack - status_power(SkillEffectData.Kind.WEAKEN))


func status_power(kind: SkillEffectData.Kind) -> int:
	return statuses[kind].power if status_turns(kind) > 0 else 0


func status_turns(kind: SkillEffectData.Kind) -> int:
	return statuses[kind].remaining if statuses.has(kind) else 0


func apply_status(effect: SkillEffectData, turn: int) -> void:
	var status: BattleStatusEffect = statuses.get(effect.kind)
	if status == null or status.remaining <= 0:
		status = BattleStatusEffect.new()
		statuses[effect.kind] = status
	status.data = effect
	status.power = maxi(status.power, effect.power)
	status.remaining = maxi(status.remaining, effect.duration)
	status.refreshed_turn = turn


func consume_status(kind: SkillEffectData.Kind) -> void:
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
