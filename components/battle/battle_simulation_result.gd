class_name BattleSimulationResult extends RefCounted

class Event extends RefCounted:
	# --- State ---

	var type: Constants.BattleEventType

class SkillUsed extends Event:
	# --- State ---

	var source_slot: int
	var skill: SkillData
	var target_slots: Array[int] = []

	# --- Lifecycle ---

	func _init(source: int, used_skill: SkillData, targets: Array[int]) -> void:
		type = Constants.BattleEventType.SKILL_USED
		source_slot = source
		skill = used_skill
		target_slots = targets.duplicate()

class HealthChanged extends Event:
	# --- State ---

	var slot: int
	var previous_health: int
	var health: int
	var cause: SkillEffectData.Kind

	# --- Lifecycle ---

	func _init(target: int, before: int, after: int, effect: SkillEffectData.Kind) -> void:
		type = Constants.BattleEventType.HEALTH_CHANGED
		slot = target
		previous_health = before
		health = after
		cause = effect

class DamageAbsorbed extends Event:
	# --- State ---

	var slot: int
	var amount: int

	# --- Lifecycle ---

	func _init(target: int, absorbed: int) -> void:
		type = Constants.BattleEventType.DAMAGE_ABSORBED
		slot = target
		amount = absorbed

class EffectTicked extends Event:
	# --- State ---

	var slot: int
	var effect_kind: SkillEffectData.Kind

	# --- Lifecycle ---

	func _init(target: int, effect: SkillEffectData.Kind) -> void:
		type = Constants.BattleEventType.EFFECT_TICKED
		slot = target
		effect_kind = effect

class StatusChanged extends Event:
	# --- State ---

	var slot: int
	var status: BattleStatusEffect

	# --- Lifecycle ---

	func _init(change: Constants.BattleEventType, target: int, effect: BattleStatusEffect) -> void:
		type = change
		slot = target
		status = effect.snapshot()

class ActionBlocked extends Event:
	# --- State ---

	var source_slot: int
	var target_slot: int
	var cause: SkillEffectData.Kind

	# --- Lifecycle ---

	func _init(source: int, target: int, effect: SkillEffectData.Kind) -> void:
		type = Constants.BattleEventType.ACTION_BLOCKED
		source_slot = source
		target_slot = target
		cause = effect

class ActorChanged extends Event:
	# --- State ---

	var slot: int
	var actor: BattleCombatantState
	var form: int
	var source_slot: int
	var previous_actor: BattleCombatantState

	# --- Lifecycle ---

	func _init(change: Constants.BattleEventType, target: int, combatant: BattleCombatantState, form_index: int,
			source: int = Constants.BATTLE_NO_SLOT,
			previous: BattleCombatantState = null) -> void:
		type = change
		slot = target
		actor = combatant.snapshot()
		form = form_index
		source_slot = source
		previous_actor = previous.snapshot() if previous != null else null

class ActorDefeated extends Event:
	# --- State ---

	var slot: int
	var enemy_source: EnemyData
	var form: int

	# --- Lifecycle ---

	func _init(target: int, source: EnemyData = null, form_index: int = -1) -> void:
		type = Constants.BattleEventType.ACTOR_DEFEATED
		slot = target
		enemy_source = source
		form = form_index

class WaveStarted extends Event:
	# --- State ---

	var wave_index: int

	# --- Lifecycle ---

	func _init(index: int) -> void:
		type = Constants.BattleEventType.WAVE_STARTED
		wave_index = index

class BattleFinished extends Event:
	# --- State ---

	var outcome: Constants.BattleOutcome

	# --- Lifecycle ---

	func _init(result: Constants.BattleOutcome) -> void:
		type = Constants.BattleEventType.BATTLE_FINISHED
		outcome = result

# --- State ---

var state: BattleSimulationState
var events: Array[Event] = []
