class_name BattleBalance extends RefCounted

# --- Constants ---

const COMBO_BONUS: float = 0.15
const MISTAKE_PENALTY: float = 0.2
const DEFEAT_FACTOR: float = 0.2
const TWO_STAR_ACCURACY: float = 0.7
const THREE_STAR_ACCURACY: float = 0.9
const MAX_SKILL_MULTIPLIER: float = 1.6

# --- Public ---


static func reward(session: BattleSession) -> BattleReward:
	var result: BattleReward = BattleReward.new()
	if not session.is_finished():
		return result
	var mistakes: int = session.turns - session.correct_answers
	var accuracy: float = float(session.correct_answers) / maxi(1, session.turns)
	result.base_coins = session.config.base_coins
	result.enemy_coins = session.kill_coins_earned
	# Mistakes must not be a way to farm money through support activations.
	result.combo_multiplier = minf(MAX_SKILL_MULTIPLIER,
		1.0 + session.offensive_skills_triggered * COMBO_BONUS)
	result.accuracy_multiplier = 1.0 / (1.0 + mistakes * MISTAKE_PENALTY)
	if session.state == Constants.BattleState.VICTORY:
		result.stars = 1
		if session.turns > 0 and accuracy >= TWO_STAR_ACCURACY:
			result.stars = 2
			if accuracy >= THREE_STAR_ACCURACY:
				result.stars = 3
		result.coins = roundi(result.base_coins * result.combo_multiplier * result.accuracy_multiplier)
	else:
		var average_health: float = 0.0
		for enemy: CombatantData in session.config.enemies:
			average_health += enemy.max_health
		average_health /= maxi(1, session.config.enemies.size())
		var fraction: float = minf(1.0, session.total_damage_dealt / maxf(1.0, average_health * session.config.enemy_goal()))
		result.coins = roundi(result.base_coins * DEFEAT_FACTOR * fraction)
	return result


static func stars_text(stars: int) -> String:
	return "★".repeat(clampi(stars, 0, 3)) + "☆".repeat(3 - clampi(stars, 0, 3))
