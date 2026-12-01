class_name BattleText extends RefCounted

# --- Public ---

static func result(battle: BattleLevel, campaign: CampaignData, level_id: String) -> Dictionary:
	var won: bool = battle.state == Constants.BattleState.VICTORY
	var reward: BaseGameData
	for level: CampaignLevelData in campaign.all_levels():
		if level.id == level_id:
			reward = level.gold_reward
			break
	var unlocked: bool = CampaignBalance.best_rating(battle.reward.rating,
		campaign.level_ratings.get(level_id, Constants.LevelState.UNLOCKED)) == Constants.LevelState.GOLD
	if reward != null:
		unlocked = unlocked or campaign.is_content_unlocked(reward)
	return {
		"title": "Победа!" if won else "Попробуем ещё?",
		"stats": "%d из %d · %s%%" % [battle.correct_answers, battle.turns,
			ProgressionUtils.percent(float(battle.correct_answers) / maxi(1, battle.turns))],
		"rating": battle.reward.rating,
		"reward": reward,
		"reward_unlocked": unlocked,
	}


static func reward_unlock_requirement() -> String:
	return "Победи с точностью от %s%%" % ProgressionUtils.percent(BattleBalance.GOLD_ACCURACY)
