class_name StateFixture extends RefCounted

# --- State ---

var player: PlayerData
var campaign: CampaignData
var effective_stats: CharacterData
var learning_language: String = Constants.DEFAULT_LEARNING_LANGUAGE
var language_profiles: Dictionary = {}

# --- Lifecycle ---

func _init() -> void:
	restore({})

# --- Public ---

func restore(data: Dictionary, content: CampaignData = null, skills: Dictionary[String, SkillData] = {},
		items: Dictionary[String, ItemData] = {}, initial: PlayerData = null) -> void:
	var source: CampaignData = content if content != null else DR.campaign
	var template: PlayerData = initial if initial != null else DR.player_template
	var skill_catalog: Dictionary[String, SkillData] = skills if not skills.is_empty() else DR.skills
	var item_catalog: Dictionary[String, ItemData] = items if not items.is_empty() else DR.items
	player = template.create_state()
	campaign = source.create_state()
	var saved: Dictionary = SaveMigration.migrate_save(data, player, campaign, skill_catalog, item_catalog, DR.enemies)
	learning_language = saved.get("learning_language", Constants.DEFAULT_LEARNING_LANGUAGE)
	language_profiles = SaveUtils.dictionary(saved.get("language_profiles")).duplicate(true)
	campaign.learning_course = DR.learning_courses[learning_language]
	campaign.restore(SaveUtils.dictionary(saved.get("campaign")), item_catalog, skill_catalog, player, DR.enemies)
	player.restore(SaveUtils.dictionary(saved.get("player")), campaign, item_catalog, skill_catalog)
	effective_stats = CampaignBalance.effective_stats(player, item_catalog)


func serialize() -> Dictionary:
	return {"version": SaveMigration.SAVE_VERSION, "learning_language": learning_language,
		"language_profiles": language_profiles.duplicate(true), "player": player.serialize(), "campaign": campaign.serialize()}


static func skill_ids(data: PlayerData) -> Array[String]:
	var result: Array[String] = []
	for slot: SkillSlotData in data.skill_slots:
		if slot.trigger != Constants.SkillTrigger.CORRECT_ANSWER:
			result.append(slot.skill.id if slot.skill != null else "")
	return result


static func set_skills(data: PlayerData, ids: Array[String]) -> void:
	var index: int = 0
	for slot: SkillSlotData in data.skill_slots:
		if slot.trigger == Constants.SkillTrigger.CORRECT_ANSWER:
			continue
		if index < ids.size():
			slot.skill = DR.skills.get(ids[index])
		index += 1


static func refresh_live() -> void:
	# Direct fixture edits bypass normal PD transactions, so update their derived values explicitly.
	PD.campaign.refresh_unlocks(DR.items, DR.skills)
	PD.effective_stats = CampaignBalance.effective_stats(PD.player, DR.items)
	SB.player_changed.emit()
