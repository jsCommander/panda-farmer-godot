class_name BattleText extends RefCounted

# --- Public ---

static func challenge(session: BattleSession) -> Dictionary:
	var next: int = session.challenges_taken + 1
	var shield_gain: int = mini(session.config.waves.challenge_shield, session.config.max_shield - session.shield)
	return {
		"attack": "%d → %d" % [session.hit_damage(), session.config.hit_damage + session.config.waves.damage_bonuses[next]],
		"shield": "%d → %d" % [session.shield, session.shield + shield_gain],
		"stars": "%d → %d" % [1 + session.challenges_taken, 1 + next],
	}


static func result(session: BattleSession, campaign: CampaignData, profile: CampaignProfile,
		zone_access: Array[bool]) -> Dictionary:
	var won: bool = session.state == Constants.BattleState.VICTORY
	return {
		"title": "Победа!" if won else "Попробуем ещё?",
		"detail": _result_detail(session, campaign, profile, zone_access),
		"stats": "Верно: %d из %d   ·   Ошибок: %d" % [session.correct_answers, session.turns,
			session.turns - session.correct_answers],
		"stars": session.reward.stars,
		"coins": "+%d" % (session.reward.coins + session.reward.enemy_coins),
		"coin_details": "За врагов: %d   ·   %s: %d" % [session.reward.enemy_coins,
			"За победу" if won else "За урон", session.reward.coins],
		"tiers": _result_tiers(session, campaign, profile),
	}

# --- Private ---

static func _result_tiers(session: BattleSession, campaign: CampaignData, profile: CampaignProfile) -> Array[BattleResultTier]:
	var tiers: Array[BattleResultTier] = []
	var best: int = maxi(session.reward.stars, profile.stars.get(session.config.id, 0))
	for count: int in range(2, 4):
		var tier: BattleResultTier = BattleResultTier.new()
		tier.stars = count
		tier.unlocked = best >= count
		for level: CampaignLevelData in campaign.all_levels():
			if level.id != session.config.id:
				continue
			for reward: ContentRewardData in level.rewards:
				if reward.stars == count:
					tier.rewards.append(reward)
		tiers.append(tier)
	tiers[0].requirement = "Не менее %s%% верных ответов" % _percent(session.config.reward_rules.two_star_accuracy)
	tiers[1].requirement = "Не менее %s%% верных ответов" % _percent(session.config.reward_rules.three_star_accuracy)
	return tiers


static func _percent(ratio: float) -> String:
	# Preserve fractional authored thresholds instead of rounding them to whole percentages.
	var value: float = floorf(ratio * 1000.0) / 10.0
	return ("%.1f" % value).trim_suffix(".0").replace(".", ",")


static func _result_detail(session: BattleSession, campaign: CampaignData, profile: CampaignProfile,
		zone_access: Array[bool]) -> String:
	if session.state != Constants.BattleState.VICTORY:
		return "Бой не выигран — звезда не получена."
	var level: CampaignLevelData
	var zone: ZoneData
	for candidate: ZoneData in campaign.zones:
		for lesson: CampaignLevelData in candidate.levels:
			if lesson.id == session.config.id:
				level = lesson
				zone = candidate
	if level == null:
		return "Ещё один шаг в путешествии!"
	var zone_index: int = campaign.zones.find(zone)
	# Formatting works before or after reward persistence, without mutating the profile.
	var projected: CampaignProfile = CampaignProfile.new()
	projected.stars.assign(profile.stars)
	projected.stars[level.id] = maxi(session.reward.stars, projected.stars.get(level.id, 0))
	var detail: String
	if not level.is_boss:
		var next: CampaignLevelData = zone.levels[zone.levels.find(level) + 1]
		if projected.is_level_unlocked(next.id, campaign):
			detail = "Следующая локация открыта!"
		elif projected.incomplete_zone_before(zone_index, campaign) != null:
			detail = "Уровень пройден! Сначала заверши предыдущие зоны."
		else:
			detail = "Уровень пройден! Заверши предыдущие уровни хотя бы на 1★."
	elif projected.incomplete_zone_before(zone_index + 1, campaign) != null:
		detail = "Уровень пройден! Заверши все предыдущие уровни хотя бы на 1 ★."
	elif zone_index == campaign.zones.size() - 1:
		detail = "Остров пройден!"
	else:
		detail = "Следующая зона открыта!" if projected.is_zone_unlocked(zone_index + 1, campaign) else "Заверши предыдущие уровни хотя бы на 1★."
	for index: int in range(1, mini(zone_access.size(), campaign.zones.size())):
		if not zone_access[index] and projected.is_zone_unlocked(index, campaign):
			detail = "Открыта зона «%s»!" % campaign.zones[index].display_name
	return detail
