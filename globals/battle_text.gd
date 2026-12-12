class_name BattleText extends RefCounted

# --- Public ---

static func result(battle: BattleLevel, campaign: CampaignData, level_id: String) -> Dictionary:
	var won: bool = battle.state == Constants.BattleState.VICTORY
	var level: CampaignLevelData = campaign.level_by_id(level_id)
	var keeper: bool = level_id == CampaignData.LIBRARY_KEEPER_ID
	var reward: BaseGameData
	if level != null and (not keeper or won):
		reward = level.reward
	var gold: bool = battle.reward.rating == Constants.LevelState.GOLD
	var unlock_earned: bool = won if keeper else gold
	var previously_unlocked: bool = campaign.level_ratings.get(level_id, Constants.LevelState.UNLOCKED) == Constants.LevelState.GOLD
	if reward != null:
		var owned: bool = campaign.owned_item_ids.has(reward.id) if reward is ItemData \
			else campaign.owned_skill_ids.has(reward.id)
		previously_unlocked = previously_unlocked or owned or campaign.is_content_unlocked(reward)
	var accuracy: float = float(battle.correct_answers) / maxi(1, battle.turns)
	return {
		"title": "Победа!" if won else "Попробуем ещё?",
		"stats": "Верные ответы: %d из %d" % [battle.correct_answers, battle.turns],
		"accuracy": accuracy,
		"won": won,
		"rating": battle.reward.rating,
		"reward": reward,
		"reward_unlocked": unlock_earned or previously_unlocked,
		"reward_new": unlock_earned and not previously_unlocked,
	}


static func reward_unlock_requirement() -> String:
	return "Победи с точностью от %s%%" % ProgressionUtils.percent(BattleBalance.GOLD_ACCURACY)
