class_name ZoneData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var color: Color = Color.WHITE
@export var levels: Array[CampaignLevelData] = []
@export var particle_texture: Texture2D

@export_group("Награды")
@export var equipment_rewards: Array[ItemData] = []
@export var skill_rewards: Array[SkillData] = []

# --- Public ---

func level_by_id(level_id: String) -> CampaignLevelData:
	for level: CampaignLevelData in levels:
		if level.id == level_id:
			return level
	return null
