class_name BattleText extends RefCounted

# --- Public ---

static func result(battle: BattleLevel, campaign: CampaignData, level_id: String) -> Dictionary:
	var won: bool = battle.state == Constants.BattleState.VICTORY
	var reward: BaseGameData
	for level: CampaignLevelData in campaign.all_levels():
		if level.id == level_id:
			reward = level.gold_reward
			break
	var gold: bool = battle.reward.rating == Constants.LevelState.GOLD
	var previously_unlocked: bool = campaign.level_ratings.get(level_id, Constants.LevelState.UNLOCKED) == Constants.LevelState.GOLD
	if reward != null:
		previously_unlocked = previously_unlocked or campaign.is_content_unlocked(reward)
	var accuracy: float = float(battle.correct_answers) / maxi(1, battle.turns)
	return {
		"title": "Победа!" if won else "Попробуем ещё?",
		"stats": "Верные ответы: %d из %d" % [battle.correct_answers, battle.turns],
		"accuracy": accuracy,
		"won": won,
		"rating": battle.reward.rating,
		"reward": reward,
		"reward_unlocked": gold or previously_unlocked,
		"reward_new": gold and not previously_unlocked,
	}


static func reward_unlock_requirement() -> String:
	return "Победи с точностью от %s%%" % ProgressionUtils.percent(BattleBalance.GOLD_ACCURACY)
