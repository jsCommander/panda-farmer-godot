class_name CampaignLevelData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var topic: LearningTopic
@export_file("*.tres") var battle_path: String
@export_file("*.mp3", "*.ogg") var battle_music_path: String
@export var is_boss: bool = false
@export_range(0.1, 10.0, 0.05, "or_greater") var enemy_health_multiplier: float = 1.0
@export_range(0.1, 10.0, 0.05, "or_greater") var enemy_attack_multiplier: float = 1.0
@export var reward_id: String
@export_file("*.tres") var reward_path: String
@export_storage var _reward_override: BaseGameData

# --- State ---

var battle_override: BattleContent
var battle_builder: Callable
var battle_background_source_path: String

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

func battle_source_paths() -> Array[String]:
	assert(not battle_path.is_empty(), "Level '%s' needs a battle resource." % id)
	var paths: Array[String] = [battle_path]
	if not battle_background_source_path.is_empty():
		paths.append(battle_background_source_path)
	return paths


func load_battle() -> BattleContent:
	if battle_override != null:
		return battle_override
	var paths: Array[String] = battle_source_paths()
	var source: BattleContent = load(paths[0]) as BattleContent
	var backdrop: BattleContent = load(paths[1]) as BattleContent if paths.size() == 2 else source
	return resolve_battle(source, backdrop)


func resolve_battle(source: BattleContent, background_source: BattleContent = null) -> BattleContent:
	if battle_override != null:
		return battle_override
	if source != null and battle_builder.is_valid():
		var backdrop: BattleContent = source if battle_background_source_path.is_empty() else background_source
		assert(backdrop != null, "Level '%s' must load its background from a BattleContent resource." % id)
		return battle_builder.call(source, backdrop.background_texture)
	return source
