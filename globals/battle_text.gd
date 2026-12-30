class_name BattleText extends RefCounted

# --- Public ---

static func result(battle: BattleLevel, campaign: CampaignData, level_id: String) -> Dictionary:
	var won: bool = battle.state == Constants.BattleState.VICTORY
	var stats: String = "Верные ответы: %d из %d" % [battle.correct_answers, battle.turns]
	var region: int = 0
	var key: bool = false
	if battle.record_rewards:
		var zone: ZoneData = campaign.zone_for_level(level_id)
		region = Crafting.region(zone.id)
		key = won and not campaign.is_zone_completed(zone) and zone.levels.find(zone.level_by_id(level_id)) < CampaignData.LIEUTENANTS
	var prize: BaseGameData = battle.level_data.reward if won and level_id == CampaignData.LIBRARY_KEEPER_ID else null
	return {
		"title": "Победа!" if won else "Попробуем ещё?",
		"stats": stats,
		"ore": battle.ore_found if battle.record_rewards else 0,
		"essence": int(won and battle.record_rewards),
		"wood": int(won and battle.record_rewards),
		"coins": battle.enemy_money_earned if battle.record_rewards else 0,
		"region": region,
		"key": key,
		"won": won,
		"reward": prize,
		"reward_unlocked": prize != null,
		"reward_new": prize != null and not campaign.is_content_unlocked(prize),
	}
