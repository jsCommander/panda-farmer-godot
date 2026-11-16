class_name ZoneData extends BaseGameData

@export var display_name: String
@export var theme_name: String
@export_multiline var description: String
@export var encounter: BattleData
@export var map_position: Vector2
@export var island_texture: Texture2D
@export var island_rect: Rect2
@export var color: Color = Color.WHITE
@export var icon: String
@export_range(0, 300) var required_stars: int = 0
@export var levels: Array[CampaignLevelData] = []
