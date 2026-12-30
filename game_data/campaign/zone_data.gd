class_name ZoneData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var color: Color = Color.WHITE
@export var levels: Array[CampaignLevelData] = []
@export var particle_texture: Texture2D

@export_group("История")
@export var guide: Texture2D
@export var guide_name: String
@export_multiline var opening: String
@export_multiline var request: String
@export_multiline var ending: String

@export_group("Награды")
@export var equipment_reward_ids: Array[String] = []
@export var skill_reward_ids: Array[String] = []

# --- Public ---

func level_by_id(level_id: String) -> CampaignLevelData:
	for level: CampaignLevelData in levels:
		if level.id == level_id:
			return level
	return null
