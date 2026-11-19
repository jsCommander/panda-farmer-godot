class_name CampaignData extends BaseGameData

# --- Exports ---

@export var title: String
@export var zones: Array[ZoneData] = []


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if zones.is_empty():
		errors.append("Campaign must contain zones.")
	var ids: Dictionary[String, bool] = {}
	var level_ids: Dictionary[String, bool] = {}
	var unlocks: Dictionary[String, bool] = {}
	for zone: ZoneData in zones:
		if zone == null or zone.id.is_empty():
			errors.append("Zone requires an id.")
			continue
		if ids.has(zone.id):
			errors.append("Duplicate zone: %s" % zone.id)
		ids[zone.id] = true
		if zone.levels.is_empty():
			errors.append("Zone requires levels: %s" % zone.id)
		for level: CampaignLevelData in zone.levels:
			if level == null or level.id.is_empty() or level.encounter == null:
				errors.append("Level requires an id and encounter.")
				continue
			if level_ids.has(level.id):
				errors.append("Duplicate level: %s" % level.id)
			level_ids[level.id] = true
			if level.display_name.is_empty() or level.topic_tag.is_empty():
				errors.append("Level needs a title and topic: %s" % level.id)
			for content: BaseGameData in level.all_unlocks():
				if content == null or not (content is CosmeticData or content is SkillData) or content.id.is_empty():
					errors.append("Level unlocks must be items or skills with an id: " + level.id)
					continue
				var key: String = ("item:" if content is CosmeticData else "skill:") + content.id
				if unlocks.has(key):
					errors.append("Duplicate content unlock: " + key)
				unlocks[key] = true
			errors.append_array(level.create_encounter().validate())
	return errors


func all_levels() -> Array[CampaignLevelData]:
	var result: Array[CampaignLevelData] = []
	for zone: ZoneData in zones:
		result.append_array(zone.levels)
	return result
