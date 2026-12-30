class_name CampaignLevelData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var topic: LearningTopic
@export var battle: BattleContent
@export var battle_music: AudioStream
@export var is_boss: bool = false
@export var reward: BaseGameData

# --- State ---

var battle_music_path: String:
	get:
		return battle_music.resource_path

var reward_id: String:
	get:
		return reward.id if reward != null else ""

# --- Public ---

func opponent(index: int) -> EnemyData:
	for wave: BattleWaveData in battle.waves:
		if wave.boss() != null:
			return wave.boss()
	var squad: Array[EnemyData] = battle.waves.back().enemies
	return squad[index % squad.size()]
