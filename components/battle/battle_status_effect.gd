class_name BattleStatusEffect extends RefCounted

# --- State ---

# Runtime state only. The shared content Resource is never edited.
var instance_id: int
var data: SkillEffectData
var power: float
var remaining: int
var total_duration: int
var refreshed_turn: int
var application_revision: int = 0


# --- Public ---

func is_active() -> bool:
	return remaining > 0 or remaining == -1


func snapshot() -> BattleStatusEffect:
	var result: BattleStatusEffect = BattleStatusEffect.new()
	result.instance_id = instance_id
	result.data = data
	result.power = power
	result.remaining = remaining
	result.total_duration = total_duration
	result.refreshed_turn = refreshed_turn
	result.application_revision = application_revision
	return result
