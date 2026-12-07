class_name BattleStatusEffect extends RefCounted

# --- State ---

# Состояние эффекта в бою. Общий ресурс с настройками не изменяется.
var instance_id: int
var data: SkillEffectData
## Урон одного тика или ответного удара до вычета брони получателя.
var damage: float
## Оставшиеся HP щита.
var shield_hp: int
## Полный запас последнего наложенного щита для его индикатора.
var shield_capacity: int
## Доля изменения силы, интеллекта или защиты; 0.2 = 20%.
var stat_change_fraction: float
## Изменение силы, интеллекта или защиты в целых очках.
var stat_change_points: int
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
	result.damage = damage
	result.shield_hp = shield_hp
	result.shield_capacity = shield_capacity
	result.stat_change_fraction = stat_change_fraction
	result.stat_change_points = stat_change_points
	result.remaining = remaining
	result.total_duration = total_duration
	result.refreshed_turn = refreshed_turn
	result.application_revision = application_revision
	return result
