class_name BattleSimulationState extends RefCounted

# --- State ---

var player: BattleCombatantState = BattleCombatantState.new()
var enemies: Array[BattleCombatantState] = []
var skill_slots: Array[SkillSlotData] = []
var charges: Array[int] = []
var turn_number: int = 0
var successful_turns: int = 0
var combo: int = 0
var wave_index: int = 0
var outcome: Constants.BattleOutcome = Constants.BattleOutcome.ACTIVE
var enemy_sources: Array[EnemyData] = []
var enemy_forms: Array[int] = []

# --- Public ---

func snapshot() -> BattleSimulationState:
	var copy: BattleSimulationState = BattleSimulationState.new()
	copy.player = player.snapshot()
	for enemy: BattleCombatantState in enemies:
		copy.enemies.append(enemy.snapshot())
	# Content Resources are shared read-only; runtime collections are independent.
	copy.skill_slots = skill_slots.duplicate()
	copy.charges = charges.duplicate()
	copy.turn_number = turn_number
	copy.successful_turns = successful_turns
	copy.combo = combo
	copy.wave_index = wave_index
	copy.outcome = outcome
	copy.enemy_sources = enemy_sources.duplicate()
	copy.enemy_forms = enemy_forms.duplicate()
	return copy


func actor(slot: int) -> BattleCombatantState:
	if slot == Constants.BATTLE_PLAYER_SLOT:
		return player
	if slot == Constants.BATTLE_PET_SLOT:
		return player.pet
	return enemies[slot] if slot >= 0 and slot < enemies.size() else null


func is_finished() -> bool:
	return outcome != Constants.BattleOutcome.ACTIVE
