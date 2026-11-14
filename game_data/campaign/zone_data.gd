class_name ZoneData extends BaseGameData

@export var display_name: String
@export var theme_name: String
@export_multiline var description: String
@export var encounter: BattleData
@export var map_position: Vector2
@export var color: Color = Color.WHITE
@export var icon: String
@export var levels: Array[CampaignLevelData] = []
