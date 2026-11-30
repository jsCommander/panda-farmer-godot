class_name CampaignBalance extends RefCounted

# --- Public ---

static func effective_stats(player: PlayerData, items: Dictionary[String, ItemData]) -> CharacterData:
	var result: CharacterData = CharacterData.new()
	result.id = player.id
	result.max_health = player.max_health
	result.strength = player.strength
	result.physical_defense = player.physical_defense
	result.magic_defense = player.magic_defense
	result.magic = player.magic
	for slot: EquipmentSlotData in player.equipment_slots:
		var item: ItemData = items.get(slot.item_id)
		if item != null and item.slot == slot.kind:
			result.max_health += item.health_bonus
			result.strength += item.strength_bonus
			result.physical_defense += item.physical_defense_bonus
			result.magic_defense += item.magic_defense_bonus
			result.magic += item.magic_bonus
	return result


static func can_purchase(money: int, price: int, unlocked: bool, owned: bool) -> bool:
	return price >= 0 and money >= price and unlocked and not owned


static func money_after_purchase(money: int, price: int) -> int:
	return clampi(money - maxi(0, price), 0, Constants.MAX_MONEY)


static func money_after_reward(money: int, reward_money: int) -> int:
	return clampi(money + maxi(0, reward_money), 0, Constants.MAX_MONEY)


static func best_rating(previous: Constants.LevelState, earned: Constants.LevelState) -> Constants.LevelState:
	return previous if previous >= earned else earned


static func completed_levels(zone: ZoneData, ratings: Dictionary[String, Constants.LevelState]) -> int:
	var count: int = 0
	for level: CampaignLevelData in zone.levels:
		count += int(ratings.get(level.id, Constants.LevelState.UNLOCKED) >= Constants.LevelState.COMPLETED)
	return count


static func incomplete_zone_before(index: int, zones: Array[ZoneData], ratings: Dictionary[String, Constants.LevelState]) -> ZoneData:
	for previous: int in range(0, mini(index, zones.size())):
		var zone: ZoneData = zones[previous]
		if completed_levels(zone, ratings) < zone.levels.size():
			return zone
	return null


static func is_zone_unlocked(index: int, zones: Array[ZoneData], ratings: Dictionary[String, Constants.LevelState]) -> bool:
	return index >= 0 and index < zones.size() and incomplete_zone_before(index, zones, ratings) == null


static func level_state(id: String, zones: Array[ZoneData], ratings: Dictionary[String, Constants.LevelState]) -> Constants.LevelState:
	for zone_index: int in zones.size():
		var zone: ZoneData = zones[zone_index]
		for level_index: int in zone.levels.size():
			var level: CampaignLevelData = zone.levels[level_index]
			if level.id == id:
				if not is_zone_unlocked(zone_index, zones, ratings):
					return Constants.LevelState.LOCKED
				var result: Constants.LevelState = ratings.get(level.id, Constants.LevelState.UNLOCKED)
				if result >= Constants.LevelState.COMPLETED:
					return result
				if level_index == 0 or ratings.get(zone.levels[level_index - 1].id,
						Constants.LevelState.UNLOCKED) >= Constants.LevelState.COMPLETED:
					return Constants.LevelState.UNLOCKED
				return Constants.LevelState.LOCKED
	return Constants.LevelState.LOCKED


static func is_level_unlocked(id: String, zones: Array[ZoneData], ratings: Dictionary[String, Constants.LevelState]) -> bool:
	return level_state(id, zones, ratings) != Constants.LevelState.LOCKED


static func is_content_unlocked(content: BaseGameData, campaign: CampaignData, owned: bool) -> bool:
	var rule: Dictionary = ProgressionUtils.requirement(content, campaign)
	if (content is SkillData or content is ItemData) and content.legacy_only:
		return owned
	return owned or rule.is_empty() or campaign.level_ratings.get(rule.level.id, Constants.LevelState.UNLOCKED) >= rule.rating
