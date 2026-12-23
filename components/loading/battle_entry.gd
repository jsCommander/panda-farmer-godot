class_name BattleEntry extends LevelEntry

# --- State ---

var level: CampaignLevelData
var stats: CharacterData
var slots: Array[SkillSlotData]
var content: BattleContent
var visuals: Array[Resource]

# --- Lifecycle ---

func _init(loaded_scene: PackedScene, loaded_music: AudioStream, lesson: CampaignLevelData,
		player_stats: CharacterData, skill_slots: Array[SkillSlotData], battle: BattleContent,
		artwork: Array[Resource]) -> void:
	super(loaded_scene, loaded_music)
	level = lesson
	stats = player_stats
	slots = skill_slots
	content = battle
	visuals = artwork
