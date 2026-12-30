class_name BattleText extends RefCounted

# --- Public ---

static func result(battle: BattleLevel, campaign: CampaignData, level_id: String) -> Dictionary:
	var won: bool = battle.state == Constants.BattleState.VICTORY
	var stats: String = "Верные ответы: %d из %d" % [battle.correct_answers, battle.turns]
	var loot: Array[String] = []
	if battle.record_rewards:
		var keys: Array[String] = Crafting.materials(Crafting.region(campaign.zone_for_level(level_id).id))
		if battle.ore_found > 0:
			loot.append("%s +%d" % [Crafting.label(keys[0]), battle.ore_found])
		if won:
			loot.append(Crafting.label(keys[1]) + " +1")
		if battle.enemy_money_earned > 0:
			loot.append("Монеты +%d" % battle.enemy_money_earned)
	var accuracy: float = float(battle.correct_answers) / maxi(1, battle.turns)
	var prize: BaseGameData = battle.level_data.reward if won and level_id == CampaignData.LIBRARY_KEEPER_ID else null
	return {
		"title": "Победа!" if won else "Попробуем ещё?",
		"stats": stats,
		"loot": " · ".join(loot),
		"accuracy": accuracy,
		"won": won,
		"rating": battle.reward.rating,
		"reward": prize,
		"reward_unlocked": prize != null,
		"reward_new": prize != null and not campaign.is_content_unlocked(prize),
	}


static func reward_unlock_requirement() -> String:
	return "Победи с точностью от %s%%" % ProgressionUtils.percent(BattleBalance.GOLD_ACCURACY)
