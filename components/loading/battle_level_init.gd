class_name BattleLevelInit extends LevelInit

# --- State ---

var level: CampaignLevelData
var player_stats: CharacterData
var skill_slots: Array[SkillSlotData]
var content: BattleContent
var actors: Dictionary[String, EnemyData.Prepared] = {}
var skills: Dictionary[String, SkillData.Prepared] = {}
var items: Dictionary[String, ItemData.Prepared] = {}
var reward: BaseGameData
var reward_icon: Texture2D
