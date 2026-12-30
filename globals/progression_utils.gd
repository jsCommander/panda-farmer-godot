class_name ProgressionUtils extends RefCounted

# --- Public ---

static func level_from_experience(experience: int, threshold: int) -> int:
	return 1 + floori(float(experience) / threshold)


static func level_label(level: int) -> String:
	return "Ур. %d" % level


static func experience_label(level: int, experience: int, threshold: int, skill: bool = false) -> String:
	var unit: String = "Применения" if skill else "Опыт"
	return "%s · %s: %d/%d" % [level_label(level), unit, experience, threshold]


static func requirement(content: BaseGameData, campaign: CampaignData) -> Dictionary:
	if content == null:
		return {}
	for zone: ZoneData in campaign.zones:
		for level: CampaignLevelData in zone.levels:
			if level.reward_id == content.id:
				return {"zone": zone, "level": level, "rating": Constants.LevelState.GOLD}
	return {}


static func source_text(content: BaseGameData, campaign: CampaignData) -> String:
	if (content is ItemData and campaign.is_keeper_reward(content.id)) \
			or (content is SkillData and campaign.is_library_shop_reward(content.id)):
		return "Разрушенная библиотека времени · награда Хранителя"
	var rule: Dictionary = requirement(content, campaign)
	if rule.is_empty():
		return "Доступно с начала путешествия"
	return "%s → %s → кубок" % [rule.zone.display_name,
		LearningText.level_title(rule.level, campaign.learning_topic(rule.level))]


static func unlock_text(content: BaseGameData, campaign: CampaignData) -> String:
	if (content is ItemData and campaign.is_keeper_reward(content.id)) \
			or (content is SkillData and campaign.is_library_shop_reward(content.id)):
		return "Победи Хранителя Библиотеки времени."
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
