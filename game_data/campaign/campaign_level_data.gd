class_name CampaignLevelData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var topic_tag: String
@export var encounter: BattleData
@export var deck: LearningDeck
## Availability only: unlocked content still requires its normal coin purchase.
@export var two_star_unlocks: Array[BaseGameData] = []
@export var three_star_unlocks: Array[BaseGameData] = []

# --- State ---

var is_boss: bool:
	get:
		return encounter != null and encounter.is_boss()


# --- Public ---

func create_encounter() -> BattleData:
	if encounter == null:
		return null
	# Only lesson identity and learning content vary; combat is authored in the encounter.
	var result: BattleData = encounter.duplicate()
	result.id = id
	result.title = display_name
	result.subtitle = topic_tag
	result.deck = deck
	# Preserve a disposable roster for callers that explicitly customize a battle copy.
	result.enemies = []
	for enemy: CombatantData in encounter.enemies:
		result.enemies.append(enemy.duplicate())
	return result


func boss_entry() -> CombatantData:
	return encounter.boss_entry() if encounter != null else null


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
