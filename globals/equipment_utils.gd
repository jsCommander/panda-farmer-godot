class_name EquipmentUtils extends RefCounted

# --- Public ---


static func attack(profile: CampaignProfile, catalog: Dictionary[String, CosmeticData]) -> int:
	var total: int = 0
	for id: String in profile.equipped_cosmetics.values():
		if profile.owned_cosmetics.has(id) and catalog.has(id):
			total += catalog[id].attack_bonus
	return total


static func defense(profile: CampaignProfile, catalog: Dictionary[String, CosmeticData]) -> int:
	var total: int = 0
	for id: String in profile.equipped_cosmetics.values():
		if profile.owned_cosmetics.has(id) and catalog.has(id):
			total += catalog[id].defense_bonus
	return total


static func health(profile: CampaignProfile, catalog: Dictionary[String, CosmeticData]) -> int:
	var total: int = 0
	for id: String in profile.equipped_cosmetics.values():
		if profile.owned_cosmetics.has(id) and catalog.has(id):
			total += catalog[id].health_bonus
	return total


static func magic(profile: CampaignProfile, catalog: Dictionary[String, CosmeticData]) -> int:
	var total: int = 0
	for id: String in profile.equipped_cosmetics.values():
		if profile.owned_cosmetics.has(id) and catalog.has(id):
			total += catalog[id].magic_bonus
	return total


static func summoning(profile: CampaignProfile, catalog: Dictionary[String, CosmeticData]) -> int:
	var total: int = 0
	for id: String in profile.equipped_cosmetics.values():
		if profile.owned_cosmetics.has(id) and catalog.has(id):
			total += catalog[id].summoning_bonus
	return total


static func apply(config: BattleData, profile: CampaignProfile, catalog: Dictionary[String, CosmeticData]) -> BattleData:
	var result: BattleData = config.duplicate()
	result.player = player_stats(config.player, profile, catalog)
	# Equipment armor stays separate from innate defense during damage resolution.
	result.equipment_armor = defense(profile, catalog)
	return result


static func player_stats(base: CombatantData, profile: CampaignProfile,
		catalog: Dictionary[String, CosmeticData]) -> CombatantData:
	var result: CombatantData = base.duplicate()
	result.max_health += health(profile, catalog)
	result.attack += attack(profile, catalog)
	result.magic += magic(profile, catalog)
	result.summoning += summoning(profile, catalog)
	return result
