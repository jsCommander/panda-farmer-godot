class_name CampaignLevelData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var topic: LearningTopic
@export var battle: BattleContent
@export var battle_music: AudioStream
@export var is_boss: bool = false
@export_range(0.1, 10.0, 0.05, "or_greater") var enemy_health_multiplier: float = 1.0
@export_range(0.1, 10.0, 0.05, "or_greater") var enemy_attack_multiplier: float = 1.0
@export var reward: BaseGameData

# --- State ---

var battle_music_path: String:
	get:
		return battle_music.resource_path

var reward_id: String:
	get:
		return reward.id if reward != null else ""
