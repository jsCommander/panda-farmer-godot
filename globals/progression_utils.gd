class_name ProgressionUtils extends RefCounted

# --- Public ---

static func requirement(content: BaseGameData, campaign: CampaignData) -> Dictionary:
	for zone: ZoneData in campaign.zones:
		for level: CampaignLevelData in zone.levels:
			var rating: Constants.LevelState = level.unlock_rating(content)
			if rating >= Constants.LevelState.COMPLETED:
				return {"zone": zone, "level": level, "rating": rating}
	return {}


static func source_text(content: BaseGameData, campaign: CampaignData) -> String:
	var rule: Dictionary = requirement(content, campaign)
	if rule.is_empty():
		return "Доступно с начала путешествия"
	return "%s → %s → кубок" % [rule.zone.display_name,
		LearningText.level_title(rule.level, campaign.learning_topic(rule.level))]


static func unlock_text(content: BaseGameData, campaign: CampaignData) -> String:
	var rule: Dictionary = requirement(content, campaign)
	if rule.is_empty():
		return ""
	return "Получи кубок за «%s» (%s): не менее %s%% верных ответов и победа." % [
		LearningText.level_title(rule.level, campaign.learning_topic(rule.level)),
		rule.zone.display_name, percent(BattleBalance.GOLD_ACCURACY)]


static func zone_id(content: BaseGameData, campaign: CampaignData) -> String:
	var rule: Dictionary = requirement(content, campaign)
	return rule.zone.id if not rule.is_empty() else ""


static func percent(ratio: float) -> String:
	var value: float = floorf(ratio * 1000.0) / 10.0
	return ("%.1f" % value).trim_suffix(".0").replace(".", ",")
