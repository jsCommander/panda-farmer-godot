class_name ProgressionUtils extends RefCounted

# --- Public ---

static func requirement(content: BaseGameData, campaign: CampaignData) -> Dictionary:
	for zone: ZoneData in campaign.zones:
		for level: CampaignLevelData in zone.levels:
			for reward: ContentRewardData in level.rewards:
				if reward.content != null and reward.content.id == content.id:
					return {"zone": zone, "level": level, "stars": reward.stars}
	return {}


static func source_text(content: BaseGameData, campaign: CampaignData) -> String:
	var rule: Dictionary = requirement(content, campaign)
	if rule.is_empty():
		return "Доступно с начала путешествия"
	return "%s → %s → %d★" % [rule.zone.display_name, rule.level.display_name, rule.stars]


static func unlock_text(content: BaseGameData, campaign: CampaignData) -> String:
	var rule: Dictionary = requirement(content, campaign)
	if rule.is_empty():
		return ""
	return "Получи %d★ за «%s» (%s)." % [rule.stars, rule.level.display_name, rule.zone.display_name]


static func zone_id(content: BaseGameData, campaign: CampaignData) -> String:
	var rule: Dictionary = requirement(content, campaign)
	return rule.zone.id if not rule.is_empty() else ""
