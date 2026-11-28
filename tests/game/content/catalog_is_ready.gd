extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await story.reset_case("authored_resources_satisfy_their_content_rules")
	_check_resource_contracts()
	if story.failures > 0:
		await story.finish()
		return
	await story.reset_case("authored_skill_effects_fit_their_rarity_budgets")
	_check_skill_budgets()
	await story.reset_case("skills_have_distinct_card_artwork_separate_from_particles")
	_check_skill_icons()
	await story.reset_case("creature_poses_share_the_required_canvas_and_ground_alignment")
	_check_creature_artwork()
	await story.reset_case("player_skills_have_starters_build_recommendations_and_zone_rewards")
	_check_skill_progression()
	await story.reset_case("equipment_has_build_recommendations_and_preboss_zone_rewards")
	_check_item_progression()
	await story.reset_case("campaign_encounters_have_boss_waves_and_defeated_poses")
	_check_encounters()
	await story.finish()


func _check_resource_contracts() -> void:
	for effect: SkillEffectData in DR.skill_effects.values():
		var errors: PackedStringArray = effect.validate()
		story.check(errors.is_empty(), "Invalid skill effect %s (%s): %s" % [effect.id, effect.resource_path, "; ".join(errors)])
	for skill: SkillData in DR.skills.values():
		var errors: PackedStringArray = skill.validate()
		story.check(errors.is_empty(), "Invalid skill %s (%s): %s" % [skill.id, skill.resource_path, "; ".join(errors)])
	for item: ItemData in DR.items.values():
		var errors: PackedStringArray = item.validate()
		story.check(errors.is_empty(), "Invalid item %s (%s): %s" % [item.id, item.resource_path, "; ".join(errors)])
	for enemy: EnemyData in DR.enemies.values():
		var errors: PackedStringArray = enemy.validate()
		story.check(errors.is_empty(), "Invalid enemy %s (%s): %s" % [enemy.id, enemy.resource_path, "; ".join(errors)])
	var player_errors: PackedStringArray = DR.player_template.validate()
	story.check(player_errors.is_empty(), "Invalid player template %s: %s" % [DR.player_template.resource_path, "; ".join(player_errors)])
	var campaign_errors: PackedStringArray = DR.campaign.validate()
	story.check(campaign_errors.is_empty(), "Invalid campaign %s: %s" % [DR.campaign.resource_path, "; ".join(campaign_errors)])
	for topic: LearningTopic in DR.learning_topics.values():
		var errors: PackedStringArray = topic.validate()
		story.check(errors.is_empty(), "Invalid learning topic %s (%s): %s" % [topic.id, topic.resource_path, "; ".join(errors)])


func _check_skill_budgets() -> void:
	var budget: SkillBudget = SkillBudget.new()
	var tariff_errors: PackedStringArray = budget.validate()
	if not story.check(tariff_errors.is_empty(), "Invalid test tariffs: " + "; ".join(tariff_errors)):
		return
	var skills: Dictionary[SkillData, bool] = {}
	for skill: SkillData in DR.skills.values():
		skills[skill] = true
		if skill.pet != null:
			var forms: Array[EnemyData] = [skill.pet.actor]
			forms.append_array(skill.pet.upgrades)
			for form: EnemyData in forms:
				for attack: SkillData in form.skills:
					skills[attack] = true
	for skill: SkillData in skills:
		var errors: PackedStringArray = budget.validate_skill(skill)
		story.check(errors.is_empty(), "Invalid skill budget %s (%s): %s" % [skill.id, skill.resource_path, "; ".join(errors)])
	var summon: SkillData = DR.skills["summoner_first_helper"]
	story.check(summon.pet.actor.skills.size() == 1 and budget.cost(summon.pet.actor.skills[0]) == 100.0,
		"The summon has exactly one separately priced pet attack at 100 points")


func _check_skill_icons() -> void:
	var owners: Dictionary[String, String] = {}
	for skill: SkillData in DR.skills.values():
		var path: String = skill.icon_texture.resource_path
		story.check(path.begins_with("res://assets/battle/icons/skills/cards/"),
			"Skill %s must use its own illustration under icons/skills/cards/, not a stat or effect icon: %s" % [skill.id, path])
		story.check(not owners.has(path), "Skills %s and %s share an illustration: %s" % [owners.get(path, ""), skill.id, path])
		owners[path] = skill.id
		for texture: Texture2D in [skill.cast_texture, skill.hit_texture, skill.after_hit_texture]:
			story.check(texture == null or not texture.resource_path.begins_with("res://assets/battle/icons/skills/cards/"),
				"Skill %s must use particle artwork separately from its card illustration: %s" % [skill.id, skill.resource_path])
	for effect: SkillEffectData in DR.skill_effects.values():
		for texture: Texture2D in [effect.icon_texture, effect.particle_texture, effect.tick_texture]:
			story.check(texture == null or not texture.resource_path.begins_with("res://assets/battle/icons/skills/cards/"),
				"Effect %s must not use a skill illustration: %s" % [effect.id, effect.resource_path])


func _check_creature_artwork() -> void:
	var actors: Dictionary[EnemyData, int] = {}
	var auras: Dictionary[AuraData, bool] = {}
	for enemy: EnemyData in DR.enemies.values():
		actors[enemy] = Constants.BATTLE_NO_SLOT
	for skill: SkillData in DR.skills.values():
		if skill.pet != null:
			actors[skill.pet.actor] = Constants.BATTLE_PET_SLOT
			for form: EnemyData in skill.pet.upgrades:
				actors[form] = Constants.BATTLE_PET_SLOT
	for actor: EnemyData in actors:
		if actor.aura != null and not auras.has(actor.aura):
			var errors: PackedStringArray = actor.aura.validate()
			story.check(errors.is_empty(), "Invalid aura %s for %s: %s" % [actor.aura.resource_path, actor.id, "; ".join(errors)])
			auras[actor.aura] = true
		story.check(actor.texture != null, "Creature requires artwork: " + actor.id)
		var expected: Vector2i = BattleFighter.source_artwork_size(actor, actors[actor])
		for texture: Texture2D in [actor.texture, actor.defeated_texture]:
			if texture == null:
				continue
			var path: String = texture.resource_path
			story.check(texture.get_size() == Vector2(expected),
				"Normalize creature PNG %s: expected canvas %s for %s" % [path, expected, actor.id])
			var bounds: Rect2i = texture.get_image().get_used_rect()
			story.check((actor.role == Constants.EnemyRole.BOSS or bounds.position.y == 0) and bounds.end.y == expected.y
				and absf(float(bounds.position.x + bounds.end.x - expected.x)) <= 1.0,
				"Normalize creature PNG %s: centered art with its bottom on the ground is required; only enemy and pet poses fill the canvas height" % path)


func _check_skill_progression() -> void:
	var starters: Dictionary[String, bool] = {}
	for slot: SkillSlotData in DR.player_template.skill_slots:
		if not story.check(slot.skill != null, "Player template requires one starter skill in slot: " + slot.id):
			continue
		story.check(not slot.skill.has_effect(SkillEffectData.Kind.SUMMON),
			"Starter skill %s must not summon a pet; summons unlock only from levels: %s" % [slot.skill.id, slot.skill.resource_path])
		starters[slot.skill.id] = true
	story.check(starters.size() == 5, "Player template requires five distinct starter skills, one per slot.")
	for skill: SkillData in DR.skills.values():
		if not skill.ordinary_attack and skill.slot == null:
			continue
		var rule: Dictionary = ProgressionUtils.requirement(skill, DR.campaign)
		story.check(not skill.archetypes.is_empty(), "Player skill requires recommended build archetypes: " + skill.resource_path)
		var expected_rarity: int = Constants.Rarity.COMMON if rule.is_empty() else floori(float(DR.campaign.zones.find(rule.zone)) / Constants.ZONES_PER_RARITY)
		story.check(skill.rarity == expected_rarity, "Skill rarity must follow three zones per tier: " + skill.resource_path)
		story.check(rule.is_empty() == starters.has(skill.id),
			"Skill %s must either be a slot's one common starter or unlock from a level: %s" % [skill.id, skill.resource_path])
	var expected: Dictionary[String, int] = {"ordinary": 1, "attack": 2, "ultimate": 1, "tactic": 1, "support": 1}
	for zone: ZoneData in DR.campaign.zones:
		var counts: Dictionary[String, int] = {"ordinary": 0, "attack": 0, "ultimate": 0, "tactic": 0, "support": 0}
		for level: CampaignLevelData in zone.levels:
			for content: BaseGameData in level.all_unlocks():
				if content is SkillData:
					var skill: SkillData = content as SkillData
					if not story.check(skill.ordinary_attack or skill.slot != null,
						"Level %s must reward an equippable player skill: %s" % [level.id, skill.id]):
						continue
					var role: String = "ordinary" if skill.ordinary_attack else skill.slot.id
					counts[role] = counts.get(role, 0) + 1
		story.check(counts == expected, "Zone %s requires 1 ordinary attack, 2 attacks, 1 ultimate, 1 tactic and 1 defensive support: %s" % [zone.id, counts])


func _check_item_progression() -> void:
	var counts: Dictionary[String, Vector2i] = {}
	for item: ItemData in DR.items.values():
		var rule: Dictionary = ProgressionUtils.requirement(item, DR.campaign)
		if not story.check(not rule.is_empty() and rule.stars == 2,
			"Catalog item requires a 2-star level unlock: %s (%s)" % [item.id, item.resource_path]):
			continue
		var level: CampaignLevelData = rule.level
		story.check(not level.is_boss, "Equipment must unlock before the boss: %s (%s)" % [item.id, level.id])
		var zone: ZoneData = rule.zone
		story.check(not item.archetypes.is_empty(), "Catalog item requires recommended build archetypes: " + item.resource_path)
		story.check(item.rarity == floori(float(DR.campaign.zones.find(zone)) / Constants.ZONES_PER_RARITY),
			"Item rarity must follow three zones per tier: " + item.resource_path)
		var count: Vector2i = counts.get(zone.id, Vector2i.ZERO)
		if item.slot == Constants.EquipmentSlotKind.HAND:
			count.x += 1
		else:
			count.y += 1
		counts[zone.id] = count
	for zone: ZoneData in DR.campaign.zones:
		story.check(counts.get(zone.id, Vector2i.ZERO) == Vector2i(3, 3),
			"Zone %s requires three weapons and three head-slot armors." % zone.id)


func _check_encounters() -> void:
	for level: CampaignLevelData in DR.campaign.all_levels():
		story.check(not level.is_boss or level.waves.size() == 3,
			"Boss level requires three real waves: %s (%s)" % [level.id, level.resource_path])
		for wave: BattleWaveData in level.waves:
			story.check((wave.boss() != null) == level.is_boss,
				"Each boss wave needs one boss; ordinary waves cannot contain one: %s (%s)" % [level.id, wave.resource_path])
			for enemy: EnemyData in wave.enemies:
				story.check(enemy.defeated_texture != null,
					"Campaign enemy must have a defeated pose: %s (%s)" % [enemy.id, enemy.resource_path])
