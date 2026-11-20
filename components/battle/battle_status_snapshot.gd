class_name BattleStatusSnapshot extends RefCounted

# --- State ---

var player: Array[BattleStatusEffect] = []
var pet: Array[BattleStatusEffect] = []
var enemies: Array[Dictionary] = []
var shield: int = 0
var freeze_charges: int = 0
var reflect_charges: int = 0
var hint_charges: int = 0
var hint_visible: bool = false

# --- Public ---

func capture(owner: BattleCombatantState, opponents: Array[BattleCombatantState]) -> void:
	player = owner.timed_statuses()
	shield = owner.shield_amount()
	freeze_charges = owner.status_turns(SkillEffectData.Kind.FREEZE)
	reflect_charges = owner.status_turns(SkillEffectData.Kind.REFLECT)
	hint_charges = owner.status_turns(SkillEffectData.Kind.HINT)
	pet.clear()
	enemies.clear()
	if owner.pet != null:
		pet = owner.pet.actor.timed_statuses()
	for opponent: BattleCombatantState in opponents:
		var effects: Dictionary[int, BattleStatusEffect] = {}
		for status: BattleStatusEffect in opponent.timed_statuses():
			effects[status.instance_id] = status
		enemies.append(effects)


func enemy_effects(slot: int) -> Array[BattleStatusEffect]:
	var result: Array[BattleStatusEffect] = []
	if slot >= 0 and slot < enemies.size():
		result.assign(enemies[slot].values())
	return result


static func remaining(effects: Array[BattleStatusEffect], kind: SkillEffectData.Kind) -> int:
	var turns: int = 0
	for effect: BattleStatusEffect in effects:
		if effect.data.kind == kind:
			turns = maxi(turns, effect.remaining)
	return turns
