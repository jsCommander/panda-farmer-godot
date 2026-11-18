class_name BattleBalance extends RefCounted

# --- Public ---


static func reward(session: BattleSession) -> BattleReward:
	var result: BattleReward = BattleReward.new()
	var rules: RewardRules = session.config.reward_rules
	if rules == null or not session.is_finished():
		return result
	var mistakes: int = session.turns - session.correct_answers
	var accuracy: float = float(session.correct_answers) / maxi(1, session.turns)
	result.base_coins = session.config.base_coins
	result.enemy_coins = session.kill_coins_earned
	# Mistakes must not be a way to farm money through support activations.
	result.combo_multiplier = minf(rules.max_skill_multiplier,
		1.0 + session.offensive_skills_triggered * rules.combo_bonus)
	result.accuracy_multiplier = 1.0 / (1.0 + mistakes * rules.mistake_penalty)
	if session.state == Constants.BattleState.VICTORY:
		result.stars = 1
		if accuracy >= rules.two_star_accuracy:
			result.stars = 2
		if mistakes <= rules.three_star_max_mistakes:
			result.stars = 3
		if session.config.waves != null:
			result.stars = 1 + session.challenges_taken
		result.coins = roundi(result.base_coins * result.combo_multiplier * result.accuracy_multiplier)
	else:
		var average_health: float = 0.0
		for enemy: CombatantData in session.config.enemies:
			average_health += enemy.max_health
		average_health /= maxi(1, session.config.enemies.size())
		var fraction: float = minf(1.0, session.total_damage_dealt / maxf(1.0, average_health * session.config.enemy_goal()))
		result.coins = roundi(result.base_coins * rules.defeat_factor * fraction)
	return result


static func stars_text(stars: int) -> String:
	return "★".repeat(clampi(stars, 0, 3)) + "☆".repeat(3 - clampi(stars, 0, 3))
