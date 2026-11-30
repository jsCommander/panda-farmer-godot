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
		return "Сохранено из прежней коллекции" if (content is SkillData or content is ItemData) and content.legacy_only else "Доступно с начала путешествия"
	return "%s → %s → кубок" % [rule.zone.display_name, rule.level.display_name]


static func unlock_text(content: BaseGameData, campaign: CampaignData) -> String:
	var rule: Dictionary = requirement(content, campaign)
	if rule.is_empty():
		return ""
	return "Получи кубок за «%s» (%s): не менее %s%% верных ответов и победа." % [
		rule.level.display_name, rule.zone.display_name, percent(BattleBalance.GOLD_ACCURACY)]


static func zone_id(content: BaseGameData, campaign: CampaignData) -> String:
	var rule: Dictionary = requirement(content, campaign)
	return rule.zone.id if not rule.is_empty() else ""


static func reward_availability(price: int, unlocked: bool, owned: bool) -> String:
	if owned:
		return "Уже куплено"
	if unlocked:
		return "В магазине · %d монет" % price if price > 0 else "В магазине · бесплатно"
	return "За золото: победа и не менее %s%% верных ответов" % percent(BattleBalance.GOLD_ACCURACY)


static func percent(ratio: float) -> String:
	var value: float = floorf(ratio * 1000.0) / 10.0
	return ("%.1f" % value).trim_suffix(".0").replace(".", ",")
