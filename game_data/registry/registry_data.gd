class_name RegistryData extends Resource

# --- Exports ---

@export var player: PlayerData
@export var campaign: CampaignData
@export var levels: Dictionary[String, CampaignLevelData] = {}
@export var items: Dictionary[String, ItemData] = {}
@export var skills: Dictionary[String, SkillData] = {}
@export var enemies: Dictionary[String, EnemyData] = {}
@export var courses: Dictionary[String, LearningCourse] = {}
@export var topics: Dictionary[String, LearningTopic] = {}
