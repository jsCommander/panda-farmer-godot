class_name CampaignLevelData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var topic: LearningTopic
@export_file("*.tres") var battle_path: String
@export var is_boss: bool = false
@export_range(0.1, 10.0, 0.05, "or_greater") var enemy_health_multiplier: float = 1.0
@export_range(0.1, 10.0, 0.05, "or_greater") var enemy_attack_multiplier: float = 1.0
@export var reward_id: String
@export_file("*.tres") var reward_path: String
@export_storage var _reward_override: BaseGameData

# --- State ---

var battle_override: BattleContent
var battle_builder: Callable

var reward: BaseGameData:
	get:
		if _reward_override != null or reward_path.is_empty():
			return _reward_override
		return load(reward_path) as BaseGameData
	set(value):
		reward_id = value.id if value != null else ""
		reward_path = ""
		_reward_override = value

# --- Public ---

func load_battle() -> BattleContent:
	if battle_override != null:
		return battle_override
	assert(not battle_path.is_empty(), "Level '%s' needs a battle resource." % id)
	return resolve_battle(load(battle_path) as BattleContent)


func resolve_battle(source: BattleContent) -> BattleContent:
	if battle_override != null:
		return battle_override
	if source != null and battle_builder.is_valid():
		return battle_builder.call(source)
	return source
