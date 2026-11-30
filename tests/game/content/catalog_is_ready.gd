extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await tests.describe("Authored content", func() -> void:
		await tests.it("satisfies resource contracts", func() -> void:
			var effects: Dictionary[SkillEffectData, bool] = {}
			for effect: SkillEffectData in DR.skill_effects.values():
				effects[effect] = true
			for skill: SkillData in DR.skills.values():
				var errors: PackedStringArray = skill.validate()
				tests.check(errors.is_empty(), "Invalid skill %s (%s): %s" % [skill.id, skill.resource_path, "; ".join(errors)])
				for effect: SkillEffectData in skill.effects:
					if effect != null:
						effects[effect] = true
			for effect: SkillEffectData in effects:
				var errors: PackedStringArray = effect.validate()
				tests.check(errors.is_empty(), "Invalid skill effect %s (%s): %s" % [effect.id, effect.resource_path, "; ".join(errors)])
			for item: ItemData in DR.items.values():
				var errors: PackedStringArray = item.validate()
				tests.check(errors.is_empty(), "Invalid item %s (%s): %s" % [item.id, item.resource_path, "; ".join(errors)])
			for enemy: EnemyData in DR.enemies.values():
				var errors: PackedStringArray = enemy.validate()
				tests.check(errors.is_empty(), "Invalid enemy %s (%s): %s" % [enemy.id, enemy.resource_path, "; ".join(errors)])
			var player_errors: PackedStringArray = DR.player_template.validate()
			tests.check(player_errors.is_empty(), "Invalid player template %s: %s" % [DR.player_template.resource_path, "; ".join(player_errors)])
			var campaign_errors: PackedStringArray = DR.campaign.validate()
			tests.check(campaign_errors.is_empty(), "Invalid campaign %s: %s" % [DR.campaign.resource_path, "; ".join(campaign_errors)])
			for topic: LearningTopic in DR.learning_topics.values():
				var errors: PackedStringArray = topic.validate()
				tests.check(errors.is_empty(), "Invalid learning topic %s (%s): %s" % [topic.id, topic.resource_path, "; ".join(errors)])
		)

		if tests.failures > 0:
			return
		await tests.it("fits authored skill effects within rarity budgets", func() -> void:
			var budget: SkillBudget = SkillBudget.new()
			var tariff_errors: PackedStringArray = budget.validate()
			if not tests.check(tariff_errors.is_empty(), "Invalid shared effect tariffs: " + "; ".join(tariff_errors)):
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
				tests.check(errors.is_empty(), "Invalid skill budget %s (%s): %s" % [skill.id, skill.resource_path, "; ".join(errors)])
			var summon: SkillData = DR.skills["summoner_first_helper"]
			tests.check(summon.pet.actor.skills.size() == 1 and budget.cost(summon.pet.actor.skills[0]) == 100.0,
				"The summon has exactly one separately priced pet attack at 100 points")
		)

		await tests.it("offers useful distinct pet actions without free damage on support pets", func() -> void:
			var prices: Dictionary[String, int] = {"summoner_first_helper": 200, "summoner_crab": 200,
				"summoner_skeleton": 300, "district_yard_pigeon": 300, "lava_coal_helper": 382, "ice_snow_fox": 390}
			var support_ids: Array[String] = ["summoner_first_helper", "summoner_crab", "district_yard_pigeon", "ice_snow_fox"]
			for id: String in prices:
				var summon: SkillData = DR.skills[id]
				tests.check(summon.price == prices[id], "Pet role has its computed purchase price: " + id)
				if support_ids.has(id):
					tests.check(not summon.pet.actor.skills[0].effects.any(func(effect: SkillEffectData) -> bool: return effect.deals_damage()),
						"A support pet trades its attack for its role: " + id)
					tests.check(summon.pet.final_form_effects.size() == 1
						and summon.pet.final_form_effects[0].kind == SkillEffectData.Kind.SHIELD
						and summon.pet.final_form_effects[0].target == SkillEffectData.Target.PET,
						"Reusing the final support form protects the actual interceptor instead of buffing unused attack stats: " + id)
			var heal: SkillEffectData = DR.skills["summoner_first_helper"].pet.actor.skills[0].effects[0]
			tests.check(heal.kind == SkillEffectData.Kind.HEAL and heal.target == SkillEffectData.Target.ALLY and heal.magnitude == 0.1,
				"Sprout gives a small heal to the most injured living ally")
			var disarm: SkillEffectData = DR.skills["summoner_crab"].pet.actor.skills[0].effects[0]
			tests.check(disarm.modified_stat == Constants.CombatStat.STRENGTH and disarm.modifier_sign == -1
				and disarm.target == SkillEffectData.Target.ALL_OPPONENTS and disarm.magnitude == 0.3 and disarm.duration == 1,
				"Crab weakens the next physical attack of every enemy, not a one-defense percentage on the panda")
			var rally: SkillData = DR.skills["district_yard_pigeon"].pet.actor.skills[0]
			tests.check(rally.effects.size() == 2 and rally.effects[0].modified_stat == Constants.CombatStat.STRENGTH
				and rally.effects[1].modified_stat == Constants.CombatStat.MAGIC,
				"Pigeon serves both physical and magical attack builds")
			for effect: SkillEffectData in rally.effects:
				tests.check(effect.target == SkillEffectData.Target.ALL_ALLIES and effect.modifier_sign == 1
					and effect.magnitude == 0.5 and effect.duration == 1, "Pigeon prepares one fifty-percent attack buff: " + effect.id)
			var rescue: SkillData = DR.skills["ice_snow_fox"].pet.actor.skills[0]
			tests.check(rescue.effects[0].kind == SkillEffectData.Kind.CLEANSE and rescue.effects[0].target == SkillEffectData.Target.ALL_ALLIES
				and rescue.effects[1].modified_stat == Constants.CombatStat.MAGIC and rescue.effects[1].modifier_sign == -1
				and rescue.effects[1].target == SkillEffectData.Target.ALL_OPPONENTS
				and rescue.effects[1].magnitude == 0.3 and rescue.effects[1].duration == 1,
				"Snow rescues the whole squad from statuses and reduces the next magical enemy attacks")
			var single: SkillData = DR.skills["summoner_skeleton"].pet.actor.skills[0]
			var mass: SkillData = DR.skills["lava_coal_helper"].pet.actor.skills[0]
			tests.check(single.effects[0].kind == SkillEffectData.Kind.DAMAGE and single.effects[0].target == SkillEffectData.Target.OPPONENT
				and mass.effects[0].kind == SkillEffectData.Kind.DAMAGE and mass.effects[0].target == SkillEffectData.Target.ALL_OPPONENTS
				and mass.has_effect(SkillEffectData.Kind.BURN), "Single-target and mass-damage pets remain separate offensive choices")
		)

		await tests.it("fits each item's combined stat bonuses within its rarity budget", func() -> void:
			var budget: ItemBudget = ItemBudget.new()
			for item: ItemData in DR.items.values():
				var errors: PackedStringArray = budget.validate_item(item)
				tests.check(errors.is_empty(), "Invalid item budget: " + "; ".join(errors))
		)

		await tests.it("keeps item and skill purchase prices computed rather than serialized", func() -> void:
			var contents: Array[BaseGameData] = []
			contents.assign(DR.items.values())
			contents.append_array(DR.skills.values())
			for content: BaseGameData in contents:
				for property: Dictionary in content.get_property_list():
					if property.name == "price":
						tests.check((int(property.usage) & PROPERTY_USAGE_STORAGE) == 0,
							"Purchase price must not be an independently stored Resource field: " + content.resource_path)
		)

		await tests.it("uses distinct skill card illustrations separate from particles", func() -> void:
			var owners: Dictionary[String, String] = {}
			for skill: SkillData in DR.skills.values():
				var path: String = skill.icon_texture.resource_path
				tests.check(path.begins_with("res://assets/battle/icons/skills/cards/"),
					"Skill %s must use its own illustration under icons/skills/cards/, not a stat or effect icon: %s" % [skill.id, path])
				if skill.ordinary_attack or skill.slot != null or skill.pet_attack:
					tests.check(not owners.has(path), "Player cards %s and %s share an illustration: %s" % [owners.get(path, ""), skill.id, path])
					owners[path] = skill.id
				for texture: Texture2D in [skill.cast_texture, skill.hit_texture, skill.after_hit_texture]:
					tests.check(texture == null or not texture.resource_path.begins_with("res://assets/battle/icons/skills/cards/"),
						"Skill %s must use particle artwork separately from its card illustration: %s" % [skill.id, skill.resource_path])
			for effect: SkillEffectData in DR.skill_effects.values():
				for texture: Texture2D in [effect.icon_texture, effect.particle_texture, effect.tick_texture]:
					tests.check(texture == null or not texture.resource_path.begins_with("res://assets/battle/icons/skills/cards/"),
						"Effect %s must not use a skill illustration: %s" % [effect.id, effect.resource_path])
		)

		await tests.it("keeps elemental particle artwork and motion in authored resources", func() -> void:
			var skills: Dictionary[String, String] = {
				"mage_coral_surge": "water_splash.png", "mage_collapse": "void_mote.png",
				"monster_magic_projectile": "arcane_spark.png", "dinosaurs_fern_spores": "sound_wave.png",
				"common_shield": "barrier_spark.png", "lava_coal_helper": "flame.png",
			}
			for id: String in skills:
				var skill: SkillData = DR.skills[id]
				_check_particle_art(skill.cast_texture, skills[id], skill.resource_path)
				if skill.hit_scene != null:
					_check_particle_art(skill.hit_texture, skills[id], skill.resource_path)
			var periodic: Dictionary[String, String] = {
				"warrior_blade_whirlwind_2": "blood_drop.png", "mage_coral_surge_current": "water_splash.png",
				"dinosaurs_fern_spores_2": "sound_wave.png",
			}
			for id: String in periodic:
				var effect: SkillEffectData = DR.skill_effects[id]
				_check_particle_art(effect.particle_texture, periodic[id], effect.resource_path)
				_check_particle_art(effect.tick_texture, periodic[id], effect.resource_path)
				tests.check(effect.tick_scene == effect.particle_scene,
					"Application and ticks retain the same authored motion: " + effect.resource_path)
			var bleeding: ParticleEffect = DR.skill_effects["warrior_blade_whirlwind_2"].tick_scene.instantiate() as ParticleEffect
			var drops: GPUParticles2D = bleeding.get_node("%Emitter") as GPUParticles2D
			tests.check((drops.process_material as ParticleProcessMaterial).gravity.y > 0.0,
				"Bleeding droplets fall rather than rising like poison bubbles")
			bleeding.free()
			var collapse: SkillData = DR.skills["mage_collapse"]
			var implosion: ParticleEffect = collapse.hit_scene.instantiate() as ParticleEffect
			var fragments: GPUParticles2D = implosion.get_node("%Emitter") as GPUParticles2D
			tests.check((fragments.process_material as ParticleProcessMaterial).radial_accel_max < 0.0
				and collapse.effect_type != Constants.SkillEffectType.POISON,
				"Gravity fragments accelerate inward and do not select poison audio")
			implosion.free()
			tests.check(DR.skills["summoner_first_helper"].effect_type == Constants.SkillEffectType.RENEWAL
				and DR.skills["common_shield"].effect_type == Constants.SkillEffectType.SHIELD
				and DR.skills["common_frozen_time"].effect_type == Constants.SkillEffectType.ICE
				and DR.skills["mage_fireball"].effect_type == Constants.SkillEffectType.FIREBALL,
				"Summoning shield freeze and fire retain their authored audio categories")
		)

		await tests.it("aligns creature canvases and standing points", func() -> void:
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
					tests.check(errors.is_empty(), "Invalid aura %s for %s: %s" % [actor.aura.resource_path, actor.id, "; ".join(errors)])
					auras[actor.aura] = true
				tests.check(actor.texture != null, "Creature requires artwork: " + actor.id)
				var expected: Vector2i = BattleFighter.source_artwork_size(actor, actors[actor])
				for texture: Texture2D in [actor.texture, actor.defeated_texture]:
					if texture == null:
						continue
					var path: String = texture.resource_path
					tests.check(texture.get_size() == Vector2(expected),
						"Normalize creature PNG %s: expected canvas %s for %s" % [path, expected, actor.id])
					var bounds: Rect2i = texture.get_image().get_used_rect()
					tests.check((actor.role == Constants.EnemyRole.BOSS or bounds.position.y == 0) and bounds.end.y == expected.y
						and absf(float(bounds.position.x + bounds.end.x - expected.x)) <= 1.0,
						"Normalize creature PNG %s: centered art with its bottom on the ground is required; only enemy and pet poses fill the canvas height" % path)
		)

		await tests.it("assigns starters build recommendations and zonal skill rewards", func() -> void:
			var starters: Dictionary[String, bool] = {}
			for slot: SkillSlotData in DR.player_template.skill_slots:
				if slot.id not in ["basic_attack", "ultimate"]:
					tests.check(slot.skill == null, "Attack, support and pet start empty and unlock from levels: " + slot.id)
					continue
				if not tests.check(slot.skill != null, "Player template requires one starter skill in slot: " + slot.id):
					continue
				tests.check(not slot.skill.has_effect(SkillEffectData.Kind.SUMMON),
					"Starter skill %s must not summon a pet; summons unlock only from levels: %s" % [slot.skill.id, slot.skill.resource_path])
				starters[slot.skill.id] = true
			tests.check(starters.size() == 2 and starters.has("warrior_strike") and starters.has("warrior_sweeping_strike"),
				"Player template equips its ordinary strike and one simple free ultimate")
			var ultimate: SkillData = DR.skills["warrior_sweeping_strike"]
			tests.check(ultimate.slot.id == "ultimate" and ultimate.effects.size() == 1
				and ultimate.effects[0].kind == SkillEffectData.Kind.DAMAGE
				and ultimate.effects[0].damage_type == SkillEffectData.DamageType.PHYSICAL
				and ultimate.effects[0].target == SkillEffectData.Target.ALL_OPPONENTS
				and ultimate.effects[0].magnitude == 0.8,
				"The starter ultimate has only a physical x0.8 mass hit, without periodic damage or status effects")
			for skill: SkillData in DR.skills.values():
				if not skill.ordinary_attack and skill.slot == null:
					continue
				var rule: Dictionary = ProgressionUtils.requirement(skill, DR.campaign)
				if skill.legacy_only:
					tests.check(rule.is_empty() and not PD.campaign.is_content_unlocked(skill),
						"Legacy skill must stay out of a new profile's rewards and unlocked catalog: " + skill.id)
					continue
				if rule.is_empty():
					starters[skill.id] = true
				tests.check(not skill.archetypes.is_empty(), "Player skill requires recommended build archetypes: " + skill.resource_path)
				if rule.is_empty():
					tests.check(skill.rarity == Constants.Rarity.COMMON, "Starter skills have common rarity: " + skill.resource_path)
				tests.check(rule.is_empty() == starters.has(skill.id)
					and PD.campaign.owned_skill_ids.has(skill.id) == rule.is_empty(),
					"Skill %s must either be an owned common starter or unlock for purchase from a level: %s" % [skill.id, skill.resource_path])
			var expected_starters: Array[String] = ["warrior_strike", "warrior_sweeping_strike"]
			var actual_starters: Array[String] = []
			actual_starters.assign(starters.keys())
			actual_starters.sort()
			tests.check(actual_starters == expected_starters and PD.campaign.owned_skill_ids == expected_starters,
				"A fresh profile owns its strike and simple ultimate, but no charged attack, support or pet")
			for zone: ZoneData in DR.campaign.zones:
				var counts: Dictionary[String, int] = {"ordinary": 0, "attack": 0, "ultimate": 0, "tactic": 0, "support": 0}
				for level: CampaignLevelData in zone.levels:
					for content: BaseGameData in level.all_unlocks():
						if content is SkillData:
							var skill: SkillData = content as SkillData
							if not tests.check(skill.ordinary_attack or skill.slot != null,
								"Level %s must reward an equippable player skill: %s" % [level.id, skill.id]):
								continue
							var role: String = "ordinary" if skill.ordinary_attack else skill.slot.id
							counts[role] = counts.get(role, 0) + 1
				var total: int = 0
				for count: int in counts.values():
					total += count
				var expected: int = 4 if DR.campaign.zones.find(zone) % 3 == 0 else 3
				tests.check(total == expected and counts.values().all(func(count: int) -> bool: return count <= 1),
					"Zone %s must offer %d different skill categories: %s" % [zone.id, expected, counts])
		)

		await tests.it("balances twenty-one rewards across each three-zone tier", func() -> void:
			for start: int in range(0, DR.campaign.zones.size(), 3):
				var counts: Dictionary[String, int] = {"ordinary": 0, "attack": 0, "support": 0, "tactic": 0, "ultimate": 0}
				var equipment: int = 0
				var end: int = mini(start + 3, DR.campaign.zones.size())
				for index: int in range(start, end):
					for level: CampaignLevelData in DR.campaign.zones[index].levels:
						if level.gold_reward is ItemData:
							equipment += 1
						else:
							var skill: SkillData = level.gold_reward as SkillData
							counts["ordinary" if skill.ordinary_attack else skill.slot.id] += 1
				if end - start == 3:
					tests.check(equipment == 11 and counts.values().all(func(count: int) -> bool: return count == 2),
						"Zones %d–%d must give eleven items and exactly two rewards per skill category: %s" % [start + 1, end, counts])
				else:
					tests.check(equipment == 3 and counts == {"ordinary": 0, "attack": 1, "support": 1, "tactic": 1, "ultimate": 1},
						"The final laboratory starts the next tier with three items and all four charged skill categories")
			var forest: ZoneData = DR.campaign.zones[0]
			tests.check(forest.levels[2].gold_reward == DR.skills["warrior_blade_whirlwind"]
				and DR.skills["warrior_blade_whirlwind"].price == 392,
				"The third forest lesson opens the affordable 392-coin mass ultimate, not a second-zone boss")
			var categories: Array[String] = []
			for index: int in range(6):
				if forest.levels[index].gold_reward is SkillData:
					categories.append((forest.levels[index].gold_reward as SkillData).slot.id)
			categories.sort()
			tests.check(categories == ["attack", "support", "tactic", "ultimate"],
				"All four charged slots have their own purchase unlock before the first boss")
		)

		await tests.it("advances skill rarity once per three zones and keeps distinct rewards", func() -> void:
			tests.check(Constants.ZONES_PER_RARITY == 3, "Both items and skills advance one rarity after exactly three zones")
			for skill: SkillData in DR.skills.values():
				if skill.ordinary_attack or skill.slot != null or skill.pet_attack:
					tests.check(skill.rarity <= Constants.Rarity.EPIC,
						"The ten-zone catalog cannot contain legendary or mythic player cards or pet attacks: " + skill.resource_path)
			var counts: Dictionary[String, int] = {"ordinary": 0, "attack": 0, "support": 0, "tactic": 0, "ultimate": 0}
			var previous_prices: Dictionary[String, int] = {}
			var previous_rarities: Dictionary[String, int] = {}
			var mechanics: Dictionary[String, String] = {}
			for zone: ZoneData in DR.campaign.zones:
				var expected_rarity: int = floori(float(DR.campaign.zones.find(zone)) / 3.0)
				for level: CampaignLevelData in zone.levels:
					if level.gold_reward is not SkillData:
						continue
					var skill: SkillData = level.gold_reward as SkillData
					var category: String = "ordinary" if skill.ordinary_attack else skill.slot.id
					tests.check(skill.rarity == expected_rarity,
						"Skill rarity follows the same three-zone tier as equipment, not its category's reward count: %s (%s)" % [skill.resource_path, zone.id])
					if skill.rarity > previous_rarities.get(category, -1):
						tests.check(skill.price > previous_prices.get(category, 0),
							"A new rarity tier pays for stronger %s effects rather than another label: %s" % [category, skill.resource_path])
					var key: String = category + ":" + _mechanics_key(skill)
					tests.check(not mechanics.has(key),
						"Reward cards must not repeat the same gameplay effects: %s / %s" % [mechanics.get(key, ""), skill.id])
					mechanics[key] = skill.id
					previous_prices[category] = skill.price
					previous_rarities[category] = skill.rarity
					counts[category] += 1
					if skill.pet != null:
						var forms: Array[EnemyData] = [skill.pet.actor]
						forms.append_array(skill.pet.upgrades)
						for form: EnemyData in forms:
							tests.check(form.skills[0].rarity == skill.rarity,
								"A pet attack uses its summon rarity's separate attack budget: " + skill.id + "/" + form.id)
			for category: String in counts:
				tests.check(counts[category] == (6 if category == "ordinary" else 7),
					"The campaign has six rewards per category in complete tiers plus four charged laboratory rewards: " + category)
		)

		await tests.it("alternates three and four equipment choices without dropping old purchases", func() -> void:
			tests.check(DR.campaign.zones.size() == 10, "The campaign keeps its ten authored islands")
			var counts: Dictionary[String, Vector2i] = {}
			var archived: int = 0
			for item: ItemData in DR.items.values():
				var rule: Dictionary = ProgressionUtils.requirement(item, DR.campaign)
				if item.legacy_only:
					archived += 1
					tests.check(rule.is_empty() and not PD.campaign.is_content_unlocked(item),
						"An archived item retains its ID but cannot be earned or bought by a fresh profile: " + item.id)
					continue
				if not tests.check(not rule.is_empty() and rule.rating == Constants.LevelState.GOLD,
					"Catalog item requires a gold trophy unlock: %s (%s)" % [item.id, item.resource_path]):
					continue
				var zone: ZoneData = rule.zone
				tests.check(not item.archetypes.is_empty(), "Catalog item requires recommended build archetypes: " + item.resource_path)
				tests.check(item.rarity == floori(float(DR.campaign.zones.find(zone)) / Constants.ZONES_PER_RARITY),
					"Item rarity must follow three zones per tier: " + item.resource_path)
				var count: Vector2i = counts.get(zone.id, Vector2i.ZERO)
				if item.slot == Constants.EquipmentSlotKind.HAND:
					count.x += 1
				else:
					count.y += 1
				counts[zone.id] = count
			tests.check(DR.items.size() == 40 and archived == 4,
				"The registry preserves forty item IDs: thirty-six rewards and four archived items")
			for old_id: String in SaveMigration.LEGACY_ITEM_IDS:
				tests.check(not DR.items.has(old_id) and DR.items.has(SaveMigration.LEGACY_ITEM_IDS[old_id]),
					"Retired item ID must map directly to a registered replacement: " + old_id)
			for zone: ZoneData in DR.campaign.zones:
				var count: Vector2i = counts.get(zone.id, Vector2i.ZERO)
				tests.check(zone.levels.size() == 7, "Each authored island keeps seven levels: " + zone.id)
				var expected: int = 3 if DR.campaign.zones.find(zone) % 3 == 0 else 4
				tests.check(count.x + count.y == expected and count.x > 0 and count.y > 0,
					"Zone %s must offer %d items with both equipment slots represented." % [zone.id, expected])
				var signatures: Dictionary[String, bool] = {}
				for level: CampaignLevelData in zone.levels:
					if not level.gold_reward is ItemData:
						continue
					var item: ItemData = level.gold_reward as ItemData
					var signature: String = "%d:%d:%d:%d:%d:%d" % [item.slot, item.health_bonus,
						item.strength_bonus, item.magic_bonus, item.physical_defense_bonus, item.magic_defense_bonus]
					tests.check(not signatures.has(signature), "An island cannot offer identical stat allocations: " + item.id)
					signatures[signature] = true
				var roles: Dictionary[int, bool] = {}
				for enemy: EnemyData in DR.enemies.values():
					if enemy.zone_id != zone.id or enemy.role == Constants.EnemyRole.BOSS:
						continue
					roles[enemy.role] = true
					if enemy.role == Constants.EnemyRole.SUPPORT:
						tests.check(not enemy.skills[0].effects.any(func(effect: SkillEffectData) -> bool: return effect.deals_damage()),
							"Support enemies must protect or restore allies without damage: " + enemy.resource_path)
				tests.check(roles.size() == 3, "Zone needs a damage dealer, tank and support: " + zone.id)
		)

		await tests.it("provides boss waves and defeated creature poses", func() -> void:
			var player: PlayerData = DR.player_template.create_state()
			var simulation: BattleSimulation = BattleSimulation.create(player, player.skill_slots, DR.levels["forest_nouns"].waves)
			for mistake: int in 3:
				simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(simulation.snapshot().player.health > 0 and not simulation.can_use_skill(player.skill_slots.find(player.skill_slot("support"))),
				"The strike-only starter survives three entry-level mistakes without an unearned support skill")
			for level: CampaignLevelData in DR.campaign.all_levels():
				tests.check(level.all_unlocks().size() == 1 and (level.gold_reward is ItemData or level.gold_reward is SkillData),
					"Every level, including quizzes and bosses, must open exactly one item or skill for a trophy: " + level.id)
				if level.gold_reward is SkillData:
					tests.check(not (level.gold_reward as SkillData).legacy_only, "A reward cannot point to a legacy skill: " + level.id)
				else:
					tests.check(not (level.gold_reward as ItemData).legacy_only, "A reward cannot point to a legacy item: " + level.id)
				tests.check(not level.is_boss or level.waves.size() == 3,
					"Boss level requires three real waves: %s (%s)" % [level.id, level.resource_path])
				for wave: BattleWaveData in level.waves:
					if level.is_boss:
						var index: int = level.waves.find(wave)
						tests.check(index == 0 or wave.boss().max_health > level.waves[index - 1].boss().max_health,
							"Boss forms must gain HP: " + level.id)
					tests.check((wave.boss() != null) == level.is_boss,
						"Each boss wave needs one boss; ordinary waves cannot contain one: %s (%s)" % [level.id, wave.resource_path])
					for enemy: EnemyData in wave.enemies:
						tests.check(enemy.defeated_texture != null,
							"Campaign enemy must have a defeated pose: %s (%s)" % [enemy.id, enemy.resource_path])
		)

		await tests.it("funds alternative purchases without buying the whole catalog", func() -> void:
			var previous_mob_reward: int = 0
			var previous_boss_reward: int = 0
			var previous_zone_income: int = 0
			for zone: ZoneData in DR.campaign.zones:
				var mob_rewards: Dictionary[int, bool] = {}
				var intermediate_money: int = 0
				var final_boss_reward: int = 0
				var zone_income: int = 0
				var ordinary_income: int = 0
				var boss_income: int = 0
				var catalog_cost: int = 0
				var largest_purchase: int = 0
				for level: CampaignLevelData in zone.levels:
					zone_income += _victory_income(level, 5, 4)
					if level.is_boss:
						boss_income = _victory_income(level, 0, 4)
					else:
						ordinary_income = maxi(ordinary_income, _victory_income(level, 0, 4))
					for content: BaseGameData in level.all_unlocks():
						var price: int = (content as ItemData).price if content is ItemData else (content as SkillData).price
						catalog_cost += price
						largest_purchase = maxi(largest_purchase, price)
					for index: int in level.waves.size():
						for enemy: EnemyData in level.waves[index].enemies:
							if enemy.role != Constants.EnemyRole.BOSS:
								mob_rewards[enemy.money_reward] = true
							elif index == level.waves.size() - 1:
								final_boss_reward += enemy.money_reward
							else:
								intermediate_money += enemy.money_reward
				tests.check(mob_rewards.size() == 1 and mob_rewards.keys()[0] >= previous_mob_reward,
					"Zone %s must pay ordinary species equally without lowering their bounty: %s" % [zone.id, mob_rewards.keys()])
				tests.check(intermediate_money == 0 and final_boss_reward > previous_boss_reward,
					"Zone %s must reserve the growing boss bounty for its final form: %d / %d" % [zone.id, intermediate_money, final_boss_reward])
				tests.check(boss_income * 2 >= ordinary_income * 3,
					"Zone %s boss victory must pay at least 1.5 ordinary victories at maximum clean skill bonus: %d / %d" % [zone.id, boss_income, ordinary_income])
				tests.check(ordinary_income * 2 >= largest_purchase,
					"Two clean ordinary victories must afford any single zone %s purchase: %d / %d" % [zone.id, ordinary_income * 2, largest_purchase])
				tests.check(zone_income > previous_zone_income and zone_income * 10 >= catalog_cost * 4
					and zone_income * 10 <= catalog_cost * 6,
					"Zone %s reference income must grow and cover 40–60%% of its item-and-skill catalog: %d / %d" % [zone.id, zone_income, catalog_cost])
				previous_mob_reward = int(mob_rewards.keys()[0])
				previous_boss_reward = final_boss_reward
				previous_zone_income = zone_income
		)

	)
	await tests.finish()


func _check_particle_art(texture: Texture2D, filename: String, resource_path: String) -> void:
	tests.check(texture != null and texture.resource_path == "res://assets/battle/effects/particles/" + filename,
		"Expected particle artwork %s in %s" % [filename, resource_path])


func _mechanics_key(skill: SkillData) -> String:
	var effects: Array[String] = []
	for effect: SkillEffectData in skill.effects:
		effects.append("%d:%d:%s:%d:%d:%d:%d" % [effect.kind, effect.target, str(effect.magnitude),
			effect.duration, effect.damage_type, effect.modified_stat, effect.modifier_sign])
	var parts: Array[String] = [str(skill.target_rule), str(skill.preferred_unafflicted), ";".join(effects)]
	if skill.pet != null:
		parts.append(_mechanics_key(skill.pet.actor.skills[0]))
	return "|".join(parts)


func _victory_income(level: CampaignLevelData, mistakes: int, offensive_skills: int) -> int:
	var enemy_money: int = 0
	for wave: BattleWaveData in level.waves:
		for enemy: EnemyData in wave.enemies:
			enemy_money += enemy.money_reward
	var reward: BattleReward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 20, 20 - mistakes,
		level.reward_money, enemy_money, offensive_skills, 0, 0)
	return reward.money + reward.enemy_money
