class_name ProgressionUtils extends RefCounted

# --- Public ---

static func level_label(level: int) -> String:
	return "LVL %d" % level


static func experience_label(level: int, experience: int, threshold: int) -> String:
	return "%s · %d/%d" % [level_label(level), experience, threshold]


static func requirement(content: BaseGameData, campaign: CampaignData) -> Dictionary:
	if content == null:
		return {}
	for zone: ZoneData in campaign.zones:
		for level: CampaignLevelData in zone.levels:
			var reward: BaseGameData = level.reward
			if reward != null and reward.id == content.id and reward.get_script() == content.get_script():
				return {"zone": zone, "level": level, "rating": Constants.LevelState.GOLD}
	return {}


static func source_text(content: BaseGameData, campaign: CampaignData) -> String:
	if content is ItemData and campaign.is_keeper_reward(content.id):
		return "Разрушенная библиотека времени · награда Хранителя"
	if content is SkillData and campaign.is_library_shop_reward(content.id):
		return "Разрушенная библиотека времени · магазин"
	var rule: Dictionary = requirement(content, campaign)
	if rule.is_empty():
		return "Доступно с начала путешествия"
	return "%s → %s → кубок" % [rule.zone.display_name,
		LearningText.level_title(rule.level, campaign.learning_topic(rule.level))]


static func unlock_text(content: BaseGameData, campaign: CampaignData) -> String:
	if content is ItemData and campaign.is_keeper_reward(content.id):
		return "Победи Хранителя Библиотеки времени."
	if content is SkillData and campaign.is_library_shop_reward(content.id):
		return "Победи Хозяина Бездны, чтобы открыть Библиотеку времени."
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
