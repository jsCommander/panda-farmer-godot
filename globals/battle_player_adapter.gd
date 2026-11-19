class_name BattlePlayerAdapter extends RefCounted

# --- Constants ---

const RIG: PackedScene = preload("res://components/rigs/panda_rig.tscn")
const BASIC_ATTACK: SkillData = preload("res://game_data/skill/basic_attack.tres")

# --- Public ---

static func create(player: PlayerData) -> CombatantData:
	# Only the legacy battle presentation owns these visual fields.
	var result: CombatantData = CombatantData.new()
	result.id = "panda"
	result.display_name = "Панда"
	result.rig_scene = RIG
	result.overhead_offset = Vector2(0, -365)
	result.impact_offset = Vector2(0, -140)
	result.skills = [BASIC_ATTACK]
	result.max_health = _value(player, "max_health")
	result.attack = _value(player, "strength")
	result.defense = _value(player, "defense")
	result.magic = _value(player, "magic")
	result.summoning = _value(player, "summoning")
	return result


static func apply(config: BattleData, player: PlayerData, items: Dictionary[String, ItemData]) -> BattleData:
	# Boundary with the existing battle model; map data never inherits CombatantData.
	var result: BattleData = config.duplicate()
	result.player = create(player)
	# Legacy battle armor stays separate from innate defense, preserving damage rules.
	result.equipment_armor = EquipmentUtils.defense(player, items)
	result.player.defense -= result.equipment_armor
	return result

# --- Private ---

static func _value(player: PlayerData, id: String) -> int:
	return player.stats.value(id) if not player.stats.values.is_empty() else player.base_value(id)
