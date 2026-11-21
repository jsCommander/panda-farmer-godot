class_name CampaignLevelData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var topic: LearningTopic
@export var background_texture: Texture2D
@export var waves: Array[BattleWaveData] = []
@export_range(0, 10000) var reward_money: int = 0
@export var is_boss: bool = false
## Availability only: unlocked content still requires its normal coin purchase.
@export var two_star_unlocks: Array[BaseGameData] = []
@export var three_star_unlocks: Array[BaseGameData] = []

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty() or background_texture == null:
		errors.append("Level requires identity and a background.")
	if reward_money < 0 or waves.is_empty():
		errors.append("Level requires waves and a nonnegative money reward.")
	for wave: BattleWaveData in waves:
		if wave == null:
			errors.append("Level contains a missing wave.")
		else:
			errors.append_array(wave.validate())
	if is_boss and topic != null:
		errors.append("Boss levels use their zone's topics, not a separate learning topic.")
	elif not is_boss and topic == null:
		errors.append("Level requires a learning topic.")
	return errors


func unlocks_for_rating(rating: int) -> Array[BaseGameData]:
	if rating == 2:
		return two_star_unlocks
	if rating == 3:
		return three_star_unlocks
	return []


func all_unlocks() -> Array[BaseGameData]:
	var result: Array[BaseGameData] = two_star_unlocks.duplicate()
	result.append_array(three_star_unlocks)
	return result


func unlock_rating(content: BaseGameData) -> int:
	if content == null:
		return 0
	for rating: int in range(2, 4):
		for candidate: BaseGameData in unlocks_for_rating(rating):
			if candidate != null and candidate.id == content.id and candidate.get_script() == content.get_script():
				return rating
	return 0
