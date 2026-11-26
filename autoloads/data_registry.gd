extends BaseDataRegistry

# --- State ---

var skills: Dictionary[String, SkillData] = {}
var skill_effects: Dictionary[String, SkillEffectData] = {}
var items: Dictionary[String, ItemData] = {}
var campaign: CampaignData
var player_template: PlayerData = preload("res://game_data/player/player.tres")
var enemies: Dictionary[String, EnemyData] = {}
var zones: Dictionary[String, ZoneData] = {}
var levels: Dictionary[String, CampaignLevelData] = {}
var learning_topics: Dictionary[String, LearningTopic] = {}

# --- Lifecycle ---

func _ready() -> void:
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/skill_effect").values():
		if entry is SkillEffectData:
			skill_effects[entry.id] = entry
			var errors: PackedStringArray = (entry as SkillEffectData).validate()
			assert(errors.is_empty(), "Invalid skill effect %s: %s" % [entry.id, "; ".join(errors)])
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/skill").values():
		if entry is SkillData:
			skills[entry.id] = entry
			var errors: PackedStringArray = (entry as SkillData).validate()
			assert(errors.is_empty(), "Invalid skill %s: %s" % [entry.id, "; ".join(errors)])
	_validate_skill_icons()
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/item").values():
		if entry is ItemData:
			items[entry.id] = entry
			var errors: PackedStringArray = (entry as ItemData).validate()
			assert(errors.is_empty(), "Invalid item %s: %s" % [entry.id, "; ".join(errors)])
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/enemy").values():
		if entry is EnemyData:
			enemies[entry.id] = entry
			var errors: PackedStringArray = (entry as EnemyData).validate()
			assert(errors.is_empty(), "Invalid enemy %s: %s" % [entry.id, "; ".join(errors)])
	_validate_creature_artwork()
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/campaign/levels").values():
		if entry is CampaignLevelData:
			levels[entry.id] = entry
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/campaign/zones").values():
		if entry is ZoneData:
			zones[entry.id] = entry
	campaign = load("res://game_data/campaign/main_campaign.tres")
	var player_errors: PackedStringArray = player_template.validate()
	assert(player_errors.is_empty(), "Invalid player template %s: %s" % [player_template.id, "; ".join(player_errors)])
	var campaign_errors: PackedStringArray = campaign.validate()
	assert(campaign_errors.is_empty(), "Invalid campaign %s: %s" % [campaign.id, "; ".join(campaign_errors)])
	_validate_skill_progression()
	_validate_item_progression()
	_validate_encounters()
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/learning/topics").values():
		if entry is LearningTopic:
			learning_topics[entry.id] = entry
			var errors: PackedStringArray = (entry as LearningTopic).validate()
			assert(errors.is_empty(), "Invalid learning topic %s: %s" % [entry.id, "; ".join(errors)])

# --- Public ---

func ordinary_attacks() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill: SkillData in skills.values():
		if skill.ordinary_attack:
			result.append(skill)
	return result


func zone_enemies(zone: ZoneData) -> Array[EnemyData]:
	var result: Array[EnemyData] = []
	for enemy: EnemyData in enemies.values():
		if enemy.zone_id == zone.id:
			result.append(enemy)
	return result

func loadout_skills() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill: SkillData in skills.values():
		if skill.slot != null:
			result.append(skill)
	return result


func zone_by_id(id: String) -> ZoneData:
	return zones.get(id)


func level_by_id(id: String) -> CampaignLevelData:
	return levels.get(id)


func zone_for_level(id: String) -> ZoneData:
	for zone: ZoneData in campaign.zones:
		for level: CampaignLevelData in zone.levels:
			if level.id == id:
				return zone
	return null

# --- Private ---

func _validate_creature_artwork() -> void:
	var actors: Dictionary[EnemyData, int] = {}
	var auras: Dictionary[AuraData, bool] = {}
	for enemy: EnemyData in enemies.values():
		actors[enemy] = Constants.BATTLE_NO_SLOT
	for skill: SkillData in skills.values():
		if skill.pet != null:
			actors[skill.pet.actor] = Constants.BATTLE_PET_SLOT
			for form: EnemyData in skill.pet.upgrades:
				actors[form] = Constants.BATTLE_PET_SLOT
	for actor: EnemyData in actors:
		if actor.aura != null and not auras.has(actor.aura):
			var errors: PackedStringArray = actor.aura.validate()
			assert(errors.is_empty(), "Invalid aura %s for %s: %s" % [actor.aura.resource_path, actor.id, "; ".join(errors)])
			auras[actor.aura] = true
		assert(actor.texture != null, "Creature requires artwork: " + actor.id)
		var expected: Vector2i = BattleFighter.source_artwork_size(actor, actors[actor])
		for texture: Texture2D in [actor.texture, actor.defeated_texture]:
			if texture == null:
				continue
			var path: String = texture.resource_path
			assert(texture.get_size() == Vector2(expected),
				"Normalize creature PNG %s: expected canvas %s for %s" % [path, expected, actor.id])
			var bounds: Rect2i = texture.get_image().get_used_rect()
			assert((actor.role == Constants.EnemyRole.BOSS or bounds.position.y == 0) and bounds.end.y == expected.y
				and absf(float(bounds.position.x + bounds.end.x - expected.x)) <= 1.0,
				"Normalize creature PNG %s: centered art with its bottom on the ground is required; only enemy and pet poses fill the canvas height" % path)


func _validate_skill_icons() -> void:
	var owners: Dictionary[String, String] = {}
	for skill: SkillData in skills.values():
		var path: String = skill.icon_texture.resource_path
		assert(path.begins_with("res://assets/battle/icons/skills/cards/"),
			"Skill %s must use its own illustration under icons/skills/cards/, not a stat or effect icon: %s" % [skill.id, path])
		assert(not owners.has(path), "Skills %s and %s share an illustration: %s" % [owners.get(path, ""), skill.id, path])
		owners[path] = skill.id
		for texture: Texture2D in [skill.cast_texture, skill.hit_texture, skill.after_hit_texture]:
			assert(texture == null or not texture.resource_path.begins_with("res://assets/battle/icons/skills/cards/"),
				"Skill %s must use particle artwork separately from its card illustration: %s" % [skill.id, skill.resource_path])
	for effect: SkillEffectData in skill_effects.values():
		for texture: Texture2D in [effect.icon_texture, effect.particle_texture, effect.tick_texture]:
			assert(texture == null or not texture.resource_path.begins_with("res://assets/battle/icons/skills/cards/"),
				"Effect %s must not use a skill illustration: %s" % [effect.id, effect.resource_path])


func _validate_skill_progression() -> void:
	var starters: Dictionary[String, bool] = {}
	for slot: SkillSlotData in player_template.skill_slots:
		assert(slot.skill != null, "Player template requires one starter skill in slot: " + slot.id)
		assert(not slot.skill.has_effect(SkillEffectData.Kind.SUMMON),
			"Starter skill %s must not summon a pet; summons unlock only from levels: %s" % [slot.skill.id, slot.skill.resource_path])
		starters[slot.skill.id] = true
	assert(starters.size() == 5, "Player template requires five distinct starter skills, one per slot.")
	for skill: SkillData in skills.values():
		if not skill.ordinary_attack and skill.slot == null:
			continue
		var rule: Dictionary = ProgressionUtils.requirement(skill, campaign)
		assert(rule.is_empty() == starters.has(skill.id),
			"Skill %s must either be a slot's one common starter or unlock from a level: %s" % [skill.id, skill.resource_path])
	var expected: Dictionary[String, int] = {"ordinary": 1, "attack": 2, "ultimate": 1, "tactic": 1, "support": 1}
	for zone: ZoneData in campaign.zones:
		var counts: Dictionary[String, int] = {"ordinary": 0, "attack": 0, "ultimate": 0, "tactic": 0, "support": 0}
		for level: CampaignLevelData in zone.levels:
			for content: BaseGameData in level.all_unlocks():
				if content is SkillData:
					var skill: SkillData = content as SkillData
					assert(skill.ordinary_attack or skill.slot != null,
						"Level %s must reward an equippable player skill: %s" % [level.id, skill.id])
					var role: String = "ordinary" if skill.ordinary_attack else skill.slot.id
					counts[role] = counts.get(role, 0) + 1
		assert(counts == expected, "Zone %s requires 1 ordinary attack, 2 attacks, 1 ultimate, 1 tactic and 1 defensive support: %s" % [zone.id, counts])


func _validate_item_progression() -> void:
	var counts: Dictionary[String, Vector2i] = {}
	for item: ItemData in items.values():
		var rule: Dictionary = ProgressionUtils.requirement(item, campaign)
		assert(not rule.is_empty() and rule.stars == 2,
			"Catalog item requires a 2-star level unlock: %s (%s)" % [item.id, item.resource_path])
		var level: CampaignLevelData = rule.level
		assert(not level.is_boss, "Equipment must unlock before the boss: %s (%s)" % [item.id, level.id])
		var zone: ZoneData = rule.zone
		var count: Vector2i = counts.get(zone.id, Vector2i.ZERO)
		if item.slot == Constants.EquipmentSlotKind.HAND:
			count.x += 1
		else:
			count.y += 1
		counts[zone.id] = count
	for zone: ZoneData in campaign.zones:
		assert(counts.get(zone.id, Vector2i.ZERO) == Vector2i(3, 3),
			"Zone %s requires three weapons and three head-slot armors." % zone.id)


func _validate_encounters() -> void:
	for level: CampaignLevelData in campaign.all_levels():
		assert(not level.is_boss or level.waves.size() == 3,
			"Boss level requires three real waves: %s (%s)" % [level.id, level.resource_path])
		for wave: BattleWaveData in level.waves:
			assert((wave.boss() != null) == level.is_boss,
				"Each boss wave needs one boss; ordinary waves cannot contain one: %s (%s)" % [level.id, wave.resource_path])
			for enemy: EnemyData in wave.enemies:
				assert(enemy.defeated_texture != null,
					"Campaign enemy must have a defeated pose: %s (%s)" % [enemy.id, enemy.resource_path])
