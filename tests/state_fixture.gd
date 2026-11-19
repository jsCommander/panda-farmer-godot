class_name StateFixture extends RefCounted

# --- State ---

var player: PlayerData
var campaign: CampaignData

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
	var saved: Dictionary = ProfileUtils.migrate_save(data, player, campaign, skill_catalog)
	campaign.restore(ProfileUtils.dictionary(saved.get("campaign")), item_catalog, skill_catalog, player, DR.enemies)
	player.restore(ProfileUtils.dictionary(saved.get("player")), campaign, item_catalog, skill_catalog)


func serialize() -> Dictionary:
	return {"version": ProfileUtils.SAVE_VERSION, "player": player.serialize(), "campaign": campaign.serialize()}


func loadout() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for slot: SkillSlotData in player.skill_slots:
		result.append(DR.skills.get(slot.skill_id))
	return result


static func default_skills() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for slot: SkillSlotData in DR.player_template.skill_slots:
		result.append(DR.skills.get(slot.skill_id))
	return result


static func skill_ids(data: PlayerData) -> Array[String]:
	var result: Array[String] = []
	for slot: SkillSlotData in data.skill_slots:
		result.append(slot.skill_id)
	return result


static func set_skills(data: PlayerData, ids: Array) -> void:
	for index: int in mini(data.skill_slots.size(), ids.size()):
		data.skill_slots[index].skill_id = ids[index]


static func refresh_live() -> void:
	# Direct fixture edits bypass normal PD transactions, so update their derived values explicitly.
	PD.campaign.refresh_unlocks(DR.items, DR.skills)
	PD.player.stats.update(PD.player.base_stats, PD.player.equipment_slots, DR.items)
	SB.player_changed.emit()
