class_name CampaignLevelData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var topic: LearningTopic
@export var background_texture: Texture2D
@export var waves: Array[BattleWaveData] = []
@export var is_boss: bool = false
## Availability only: unlocked content still requires its normal coin purchase.
@export var gold_reward: BaseGameData

# --- Public ---

func all_unlocks() -> Array[BaseGameData]:
	var result: Array[BaseGameData] = []
	if gold_reward != null:
		result.append(gold_reward)
	return result


func unlock_rating(content: BaseGameData) -> Constants.LevelState:
	if content == null:
		return Constants.LevelState.UNLOCKED
	if gold_reward != null and gold_reward.id == content.id and gold_reward.get_script() == content.get_script():
		return Constants.LevelState.GOLD
	return Constants.LevelState.UNLOCKED
