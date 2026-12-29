class_name SkillEffectResult extends RefCounted

# --- State ---

var caster: BattleCombatantState
var opponents: Array[BattleCombatantState] = []
var allies: Array[BattleCombatantState] = []
var ally_targets: Array[int] = []
var discharge: bool = false

var damage: Array[int] = []
var applied: Array[Dictionary] = []
var healing: int = 0
var shielding: int = 0
var absorbed: int = 0
var reflected: int = 0
var frozen: bool = false
var enemy_summons: Array[EnemySummonData] = []


# --- Lifecycle ---

func _init(target_count: int = 0) -> void:
	damage.resize(target_count)
	damage.fill(0)
	for index: int in target_count:
		applied.append({})


# --- Public ---

func merge(other: SkillEffectResult) -> void:
	discharge = discharge or other.discharge
	for index: int in damage.size():
		damage[index] += other.damage[index]
		applied[index].merge(other.applied[index], true)
	healing += other.healing
	shielding += other.shielding
	absorbed += other.absorbed
	reflected += other.reflected
	frozen = frozen or other.frozen
	enemy_summons.append_array(other.enemy_summons)
