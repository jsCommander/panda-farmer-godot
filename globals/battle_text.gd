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
		"stats": "%d врагов  ·  %d ошибок  ·  %d%% верных" % [session.defeated_count,
			session.turns - session.correct_answers, LearningUtils.accuracy(session.correct_answers, session.turns)],
		"stars": session.reward.stars,
		"coins": "+%d" % (session.reward.coins + session.reward.enemy_coins),
		"coin_details": "Монеты за врагов: %d · Бонус за бой: %d" % [session.reward.enemy_coins, session.reward.coins],
	}

# --- Private ---

static func _result_detail(session: BattleSession, campaign: CampaignData, profile: CampaignProfile,
		zone_access: Array[bool]) -> String:
	if session.state != Constants.BattleState.VICTORY:
		return "Отдохни и попробуй снова."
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
			detail = "Уровень пройден! Для продолжения зоны нужно ещё %d ★." % (zone.required_stars - projected.total_stars())
	elif projected.incomplete_zone_before(zone_index + 1, campaign) != null:
		detail = "Уровень пройден! Заверши все предыдущие уровни хотя бы на 1 ★."
	elif zone_index == campaign.zones.size() - 1:
		detail = "Остров пройден!"
	else:
		var needed: int = campaign.zones[zone_index + 1].required_stars
		detail = "Следующая зона открыта!" if projected.is_zone_unlocked(zone_index + 1, campaign) else "Зона пройдена! До следующей зоны осталось %d ★." % (needed - projected.total_stars())
	for index: int in range(1, mini(zone_access.size(), campaign.zones.size())):
		if not zone_access[index] and projected.is_zone_unlocked(index, campaign):
			detail = "Открыта зона «%s»!" % campaign.zones[index].display_name
	return detail
