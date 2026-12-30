class_name Crafting extends RefCounted

# --- Constants ---

const REQUIRED_HITS: int = 10
const MAX_RANK: int = 4
const RANKS: Array[String] = ["Простой", "Необычный", "Редкий", "Эпический", "Легендарный"]
const ORES: Array[String] = ["Медь", "Серебро", "Мифрил"]
const SIZES: Array[String] = ["Малая", "Большая", "Великая"]
const ESSENCES: Array[String] = ["огня", "льда", "молнии", "яда", "воды"]
const COLORS: Array[Color] = [Color("fb8b2b"), Color("98e7ff"), Color("ffe668"), Color("9ccb41"), Color("2f91ce")]
const METALS: Array[Color] = [Color("dda868"), Color.WHITE, Color("98e7ff")]
const SYNERGIES: Array[String] = ["двойной урон ожога", "ещё один слой инея", "двойной урон разряда", "ещё один слой уязвимости", "ещё один заряд пузыря"]
const SLOTS: Array[String] = ["Голова", "Оружие", "Броня", "Обувь"]
const REGIONS: Array[String] = [
	"necropolis", "space", "robots", "forest", "ocean",
	"lava", "ice", "district", "dinosaurs", "lab",
	"forge", "dunes", "computer", "demon_zoo", "abyss",
]
const STARTERS: Array[String] = ["mage_fireball", "common_heal"]

const SKILLS: Dictionary[String, Array] = {
	"forest": ["warrior_blade_whirlwind", "forest_ward", "warrior_power_strike", "warrior_sweeping_strike"],
	"robots": ["robots_chain_discharge"],
	"ocean": ["summoner_crab", "mage_ice_storm"],
	"space": [],
	"necropolis": ["summoner_skeleton"],
	"district": [],
	"lava": ["lava_coal_helper"],
	"dinosaurs": [],
	"ice": ["ice_snow_fox", "ice_avalanche", "library_still_second"],
	"lab": ["lab_caustic_splash"],
	"demon_zoo": ["demon_zoo_cthulhu"],
	"computer": ["computer_parallel_burst"],
	"forge": ["forge_helper"],
	"dunes": [],
	"abyss": ["abyss_lantern"],
	"time_library": ["library_bookmark", "library_owl"],
}
const LEGACY: Dictionary[String, Array] = {
	"forest": ["summoner_first_helper"],
	"robots": ["common_party_heal", "lab_safety_screen"],
	"ocean": ["abyss_shell"],
	"space": ["mage_starfall", "mage_collapse", "common_frozen_time"],
	"necropolis": ["summoner_dark_power", "library_ink"],
	"district": ["district_shoulder_bash", "district_thermos_tea", "warrior_armor_piercing_strike"],
	"lava": ["lava_ash_vortex", "lava_obsidian_barrier"],
	"dinosaurs": ["dinosaurs_amber_rest", "dinosaurs_tail_sweep", "dinosaurs_primal_roar"],
	"lab": ["lab_quarantine", "lab_pressure_burst"],
	"demon_zoo": ["demon_zoo_all_seeing_eye", "library_seal_break"],
	"computer": ["computer_backup", "library_seal"],
	"forge": ["forge_firelord", "forge_forge_heat", "forge_tempering"],
	"dunes": ["dunes_oasis_mirage", "dunes_thorn_burst", "dunes_oasis_sip", "dunes_beacon"],
	"abyss": ["abyss_acid", "abyss_ink_volley"],
	"time_library": ["library_cover", "library_sweep"],
}
const ITEMS: Dictionary[String, Array] = {
	"forest": ["rootbreaker", "shepherd_hood", "thicket_staff", "forest_cuirass", "forest_boot"],
	"robots": ["robots_capacitor_crown", "robots_grounded_helmet", "robots_tesla_coil", "robots_cuirass", "robots_boot"],
	"ocean": ["ocean_anchor_hammer", "ocean_depths_crown", "ocean_shell_helmet", "ocean_summoning_shell", "ocean_cuirass", "ocean_boot"],
	"space": ["space_meteor_hammer", "space_navigator_helmet", "space_stellar_staff", "space_cuirass", "space_boot"],
	"necropolis": ["necropolis_bone_helmet", "necropolis_soul_keeper_hood", "necropolis_soul_staff", "necropolis_spirit_crown", "necropolis_cuirass", "necropolis_boot"],
	"district": ["district_cassette_radio", "district_courtyard_bat", "district_flat_cap", "district_ushanka"],
	"lava": ["lava_basalt_hammer", "lava_lava_wand", "lava_volcanic_hood"],
	"dinosaurs": ["dinosaurs_amber_crown", "dinosaurs_amber_staff", "dinosaurs_horn_helmet", "dinosaurs_jungle_hood"],
	"ice": ["ice_aurora_scepter", "ice_glacier_hammer", "ice_ice_helmet", "ice_polar_hood"],
	"lab": ["lab_coil_probe", "lab_containment_cap", "lab_sample_tongs"],
	"demon_zoo": ["demon_zoo_bone_crown", "demon_zoo_fang_cleaver", "demon_zoo_horned_helmet", "demon_zoo_warden_wand"],
	"computer": ["computer_bus_blade", "computer_circuit_helmet", "computer_claude_staff", "computer_cooling_crown"],
	"forge": ["forge_goggles", "forge_hammer"],
	"dunes": ["dunes_staff", "dunes_turban"],
	"abyss": ["abyss_cap", "abyss_probe"],
	"time_library": ["library_cowl", "library_crown", "library_scythe", "library_staff"],
}

# --- Public ---

static func recipes_for(zone: String) -> Array[String]:
	var result: Array[String] = []
	result.append_array(SKILLS[zone])
	result.append_array(ITEMS[zone])
	return result


static func all_recipes() -> Array[String]:
	var result: Array[String] = []
	for zone: String in SKILLS:
		result.append_array(recipes_for(zone))
	return result


static func zone_id(id: String) -> String:
	if id == "mage_fireball":
		return "lava"
	if id == "common_heal":
		return "forest"
	for key: String in SKILLS:
		if id in SKILLS[key] or id in ITEMS[key] or id in LEGACY.get(key, []):
			return key
	return ""


static func price(content: BaseGameData) -> int:
	var cost: int = (content as SkillData).price if content is SkillData else (content as ItemData).price
	return maxi(1, ceili(cost * 0.5))


static func region(zone: String) -> int:
	return 14 if zone == "time_library" else REGIONS.find(zone)


static func materials(index: int) -> Array[String]:
	return ["ore_%d" % floori(index / 5.0), "essence_%d" % index]


static func label(key: String) -> String:
	if key == "wood":
		return "Дерево"
	var index: int = key.get_slice("_", 1).to_int()
	if key.begins_with("ore_"):
		return ORES[index]
	return "%s эссенция %s" % [SIZES[floori(index / 5.0)], ESSENCES[index % 5]]


static func affinity(item: ItemData) -> int:
	return region(zone_id(item.id)) % 5


static func points(item: ItemData) -> int:
	if item.id == PlayerData.TWIG.id:
		return 0
	return 3 if item.slot in [Constants.EquipmentSlotKind.HAND, Constants.EquipmentSlotKind.BODY] else 2


static func item_hint(item: ItemData) -> String:
	if item.id == PlayerData.TWIG.id:
		return SLOTS[item.slot]
	return "%s · %s +%d" % [SLOTS[item.slot], SkillText.ELEMENT_NAMES[affinity(item)], points(item)]


static func upgrade_hint(content: BaseGameData, rank: int) -> String:
	if content is ItemData:
		return "+1 к интеллекту" if content.magic_bonus > content.strength_bonus else "+1 к силе"
	if rank == Constants.Rarity.EPIC:
		return "+10% и при склонности 8: " + SYNERGIES[content.element]
	return "+10% к базовой силе карты"


static func upgradable(content: BaseGameData) -> bool:
	if content.id == PlayerData.TWIG.id:
		return false
	return (content is SkillData and not content.has_pet()) or (content is ItemData and content.slot == Constants.EquipmentSlotKind.HAND)


static func source_region(content: BaseGameData, rank: int) -> int:
	var origin: int = region(zone_id(content.id))
	if rank == 0:
		return origin
	var element: int = content.element if content is SkillData else affinity(content)
	var tier: int = maxi(floori(origin / 5.0), floori(rank / 2.0))
	return tier * 5 + element


static func cost(content: BaseGameData, rank: int) -> Dictionary[String, int]:
	var index: int = source_region(content, rank)
	var keys: Array[String] = materials(index)
	var tier: int = floori(index / 5.0)
	return {keys[0]: (1 if content is SkillData else 3) + rank * 2 + tier, keys[1]: 1 + rank + tier}


static func cost_text(content: BaseGameData, rank: int) -> String:
	var parts: Array[String] = []
	var amounts: Dictionary[String, int] = cost(content, rank)
	for key: String in amounts:
		parts.append("%s × %d" % [label(key), amounts[key]])
	return " · ".join(parts)


static func owned(content: BaseGameData, campaign: CampaignData) -> bool:
	return content.id in (campaign.owned_skill_ids if content is SkillData else campaign.owned_item_ids)


static func hint(content: BaseGameData, campaign: CampaignData) -> String:
	if content.id == CampaignData.FIRST_PET:
		return "Росток-лекарь ждёт у тренера на корабле." if campaign.trainer_rescued else "Спаси тренера на Фабрике роботов."
	if content.id in campaign.recipes:
		return "Рецепт куплен. Создай в магической кузнице."
	if content.id in campaign.unlocks.recipes:
		return "Ищи свиток на полках в лавке на корабле."
	var zone: ZoneData = campaign.zone_by_id(zone_id(content.id))
	return "Высадись на острове «%s», чтобы получить рецепт в лавке." % (zone.display_name if zone != null else "Библиотека времени")
