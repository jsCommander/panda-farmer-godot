class_name BattleText extends RefCounted

# --- Public ---

static func result(session: BattleSession, campaign: CampaignData,
		zone_access: Array[bool], level_id: String) -> Dictionary:
	var won: bool = session.state == Constants.BattleState.VICTORY
	return {
		"title": "Победа!" if won else "Попробуем ещё?",
		"detail": _result_detail(session, campaign, zone_access, level_id),
		"stats": "Верно: %d из %d   ·   Ошибок: %d" % [session.correct_answers, session.turns,
			session.turns - session.correct_answers],
		"stars": session.reward.stars,
		"coins": "+%d" % (session.reward.money + session.reward.enemy_money),
		"coin_details": "За врагов: %d   ·   %s: %d" % [session.reward.enemy_money,
			"За победу" if won else "За урон", session.reward.money],
		"tiers": _result_tiers(session, campaign, level_id),
	}

# --- Private ---

static func _result_tiers(session: BattleSession, campaign: CampaignData, level_id: String) -> Array[BattleResultTier]:
	var tiers: Array[BattleResultTier] = []
	var best: int = maxi(session.reward.stars, campaign.level_ratings.get(level_id, 0))
	for count: int in range(2, 4):
		var tier: BattleResultTier = BattleResultTier.new()
		tier.stars = count
		tier.unlocked = best >= count
		for level: CampaignLevelData in campaign.all_levels():
			if level.id != level_id:
				continue
			tier.rewards.assign(level.unlocks_for_rating(count))
		tiers.append(tier)
	tiers[0].requirement = "Не менее %s%% верных ответов" % _percent(BattleBalance.TWO_STAR_ACCURACY)
	tiers[1].requirement = "Не менее %s%% верных ответов" % _percent(BattleBalance.THREE_STAR_ACCURACY)
	return tiers


static func _percent(ratio: float) -> String:
	# Preserve fractional authored thresholds instead of rounding them to whole percentages.
	var value: float = floorf(ratio * 1000.0) / 10.0
	return ("%.1f" % value).trim_suffix(".0").replace(".", ",")


static func _result_detail(session: BattleSession, campaign: CampaignData,
		zone_access: Array[bool], level_id: String) -> String:
	if session.state != Constants.BattleState.VICTORY:
		return "Бой не выигран — звезда не получена."
	var level: CampaignLevelData
	var zone: ZoneData
	for candidate: ZoneData in campaign.zones:
		for lesson: CampaignLevelData in candidate.levels:
			if lesson.id == level_id:
				level = lesson
				zone = candidate
	if level == null:
		return "Ещё один шаг в путешествии!"
	var zone_index: int = campaign.zones.find(zone)
	# Formatting works before or after persistence, without mutating campaign state.
	var projected: CampaignData = campaign.create_state()
	projected.level_ratings[level.id] = maxi(session.reward.stars, projected.level_ratings.get(level.id, 0))
	var detail: String
	if not level.is_boss:
		var next: CampaignLevelData = zone.levels[zone.levels.find(level) + 1]
		if projected.is_level_unlocked(next.id):
			detail = "Следующая локация открыта!"
		elif projected.incomplete_zone_before(zone_index) != null:
			detail = "Уровень пройден! Сначала заверши предыдущие зоны."
		else:
			detail = "Уровень пройден! Заверши предыдущие уровни хотя бы на 1★."
	elif projected.incomplete_zone_before(zone_index + 1) != null:
		detail = "Уровень пройден! Заверши все предыдущие уровни хотя бы на 1 ★."
	elif zone_index == campaign.zones.size() - 1:
		detail = "Остров пройден!"
	else:
		detail = "Следующая зона открыта!" if projected.is_zone_unlocked(zone_index + 1) else "Заверши предыдущие уровни хотя бы на 1★."
	for index: int in range(1, mini(zone_access.size(), campaign.zones.size())):
		if not zone_access[index] and projected.is_zone_unlocked(index):
			detail = "Открыта зона «%s»!" % campaign.zones[index].display_name
	return detail
