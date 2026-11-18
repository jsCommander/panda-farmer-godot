class_name BattleStatusEffect extends RefCounted

# --- State ---

# Runtime state only. The shared content Resource is never edited.
var data: SkillEffectData
var power: int
var remaining: int
var refreshed_turn: int


# --- Public ---

func snapshot() -> BattleStatusEffect:
	var result: BattleStatusEffect = BattleStatusEffect.new()
	result.data = data
	result.power = power
	result.remaining = remaining
	result.refreshed_turn = refreshed_turn
	return result
