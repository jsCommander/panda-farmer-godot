class_name CampaignLevelData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var topic: LearningTopic
@export var background_texture: Texture2D
@export var waves: Array[BattleWaveData] = []
@export var is_boss: bool = false
@export_range(0.1, 10.0, 0.05, "or_greater") var enemy_health_multiplier: float = 1.0
@export_range(0.1, 10.0, 0.05, "or_greater") var enemy_attack_multiplier: float = 1.0
@export var reward: BaseGameData
