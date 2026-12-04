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
		await tests.it("fits every complete answer at the same large font without splitting words", func() -> void:
			var ui: BattleUI = preload("res://components/ui/ui_battle.tscn").instantiate() as BattleUI
			add_child(ui)
			await story.frames()
			var button: Button = ui.answers.buttons[0]
			var font: Font = button.get_theme_font("font")
			var font_size: int = button.get_theme_font_size("font_size")
			var style: StyleBox = button.get_theme_stylebox("normal")
			var available: Vector2 = button.size - style.get_minimum_size()
			tests.check(font_size == 34 and not button.has_theme_font_size_override("font_size"),
				"Answer text uses the shared 34-point theme, never a length-dependent font override")
			for topic: LearningTopic in DR.learning_topics.values():
				for question: LearningQuestion in topic.questions:
					var paragraph: TextParagraph = TextParagraph.new()
					paragraph.width = available.x
					paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
					paragraph.add_string(question.correct_answer, font, font_size)
					var fits: bool = paragraph.get_size().y <= available.y
					for line: int in paragraph.get_line_count():
						fits = fits and paragraph.get_line_size(line).x <= available.x
					tests.check(fits, "Answer %s (%s) must fit whole at size %d in %s without shrinking or clipping: %s (%s)" % [
						question.id, topic.resource_path, font_size, available, question.correct_answer, paragraph.get_size()])
			ui.queue_free()
			await story.frames()
		)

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
				"summoner_skeleton": 300, "district_yard_pigeon": 300, "lava_coal_helper": 382, "ice_snow_fox": 390,
				"demon_zoo_cthulhu": 500}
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
			var whisper: SkillData = DR.skills["demon_zoo_cthulhu"].pet.actor.skills[0]
			tests.check(whisper == DR.skills["demon_zoo_cthulhu_whisper"] and whisper.ranged and whisper.effects.size() == 2
				and whisper.effects[0].kind == SkillEffectData.Kind.DAMAGE and whisper.effects[0].target == SkillEffectData.Target.OPPONENT
				and whisper.effects[0].damage_type == SkillEffectData.DamageType.MAGICAL and whisper.effects[0].magnitude == 2.0
				and whisper.effects[1].modified_stat == Constants.CombatStat.MAGIC_DEFENSE and whisper.effects[1].modifier_sign == -1
				and whisper.effects[1].target == SkillEffectData.Target.OPPONENT and whisper.effects[1].magnitude == 0.5
				and whisper.effects[1].duration == 4,
				"Little Cthulhu supplies a paid single-target magical action with four-hit magical exposure, not a reskinned physical pet")
		)

		await tests.it("gives enemy supports group recovery and a useful action at full health", func() -> void:
			var supports: int = 0
			for enemy: EnemyData in DR.enemies.values():
				if enemy.role != Constants.EnemyRole.SUPPORT:
					continue
				supports += 1
				var skill: SkillData = enemy.skills[0]
				tests.check(skill.slot == null and skill.ranged,
					"Enemy support must use its own unequippable, ranged action: " + enemy.resource_path)
				var healing: float = 0.0
				var proactive: bool = false
				for effect: SkillEffectData in skill.effects:
					tests.check(effect.target == SkillEffectData.Target.ALL_ALLIES and not effect.deals_damage(),
						"Support effects must help the whole living squad without attacking: " + skill.resource_path)
					if effect.kind == SkillEffectData.Kind.HEAL:
						healing += effect.magnitude
					proactive = proactive or effect.kind == SkillEffectData.Kind.SHIELD \
						or effect.changes_stat() and effect.modifier_sign > 0
				tests.check(healing >= 0.2 and proactive,
					"Support needs at least twenty-percent group healing plus protection or an attack buff at full HP: " + skill.resource_path)
			tests.check(supports == DR.campaign.zones.size(), "Every authored island has a support with useful group effects")
			var spores: SkillData = DR.skills["forest_spores"]
			tests.check(spores.effects[0].magnitude == 0.3 and spores.effects[1].kind == SkillEffectData.Kind.ADD_STAT
				and spores.effects[1].modified_stat == Constants.CombatStat.PHYSICAL_DEFENSE
				and spores.effects[1].magnitude == 1.0 and spores.effects[1].duration == 2,
				"Forest spores heal even a six-HP mushroom for two and protect zero-defense allies with a flat bonus")
			tests.check(DR.enemies["lava_flame"].skills[0] != DR.skills["lava_obsidian_barrier"]
				and DR.enemies["ice_frost_owl"].skills[0] != DR.skills["ice_whiteout"],
				"Enemy support tuning must not change the player's purchased or archived cards")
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

		await tests.it("fits all equipment inside shared zones with real forehead and paw contact", func() -> void:
			var fixture: EquipmentFitFixture = preload("res://tests/game/content/fixtures/equipment_fit.tscn").instantiate() as EquipmentFitFixture
			add_child(fixture)
			var review_all: bool = OS.get_cmdline_user_args().has("--equipment-fit-review")
			var report_dir: String = "res://temp/ui-review/equipment-fit/%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), OS.get_process_id()]
			var reports: Array[Dictionary] = []
			var ids: Array[String] = []
			ids.assign(DR.items.keys())
			ids.sort()
			for id: String in ids:
				var item: ItemData = DR.items[id]
				fixture.rig.apply_items({item.slot: item.id})
				var fit: EquipmentFitFixture.Measurement = fixture.measure(item.slot)
				var passed: bool = tests.check(fit.issues.is_empty(), "Equipment fit %s: %s" % [item.resource_path, "; ".join(fit.issues)])
				if not passed or review_all:
					if reports.is_empty():
						tests.check(DirAccess.make_dir_recursive_absolute(report_dir) == OK, "Equipment review directory is writable: " + report_dir)
					tests.check(fixture.report(fit).save_png(report_dir.path_join(item.id + ".png")) == OK,
						"Equipment fit overlay is saved: " + item.id)
					reports.append({"id": item.id, "name": item.display_name, "slot": item.slot, "resource": item.resource_path,
						"contact_pixels": fit.contact_pixels, "contact_area": fit.contact_area,
						"outside": fit.outside.size(), "face_overlap": fit.face_overlap.size(), "below_ground": fit.below_ground.size(),
						"issues": Array(fit.issues)})
			if not reports.is_empty():
				var manifest: FileAccess = FileAccess.open(report_dir.path_join("manifest.json"), FileAccess.WRITE)
				if tests.check(manifest != null, "Equipment fit manifest is writable"):
					manifest.store_string(JSON.stringify(reports, "  ") + "\n")
					manifest.close()
				print("Equipment fit reports: " + report_dir)
			fixture.queue_free()
			await story.frames()
		)

		await tests.it("rejects floating oversized face-covering and grounded equipment", func() -> void:
			var fixture: EquipmentFitFixture = preload("res://tests/game/content/fixtures/equipment_fit.tscn").instantiate() as EquipmentFitFixture
			add_child(fixture)
			fixture.rig.apply_items({Constants.EquipmentSlotKind.HEAD: "district_flat_cap"})
			var head_position: Vector2 = fixture.rig.head_item.position
			fixture.rig.head_item.position.y -= 60.0
			var floating: EquipmentFitFixture.Measurement = fixture.measure(Constants.EquipmentSlotKind.HEAD)
			tests.check(floating.outside.is_empty() and floating.coverage() < EquipmentFitFixture.MIN_HEAD_COVERAGE
				and not floating.issues.is_empty(), "A hat can fit the outer frame and still fail its forehead coverage")
			fixture.rig.head_item.position = head_position + Vector2(0, 80)
			var covered: EquipmentFitFixture.Measurement = fixture.measure(Constants.EquipmentSlotKind.HEAD)
			tests.check(not covered.face_overlap.is_empty() and not covered.issues.is_empty(), "A low hat must fail for covering actual face pixels")
			fixture.rig.head_item.position = head_position
			fixture.rig.head_item.scale *= 3.0
			var oversized: EquipmentFitFixture.Measurement = fixture.measure(Constants.EquipmentSlotKind.HEAD)
			tests.check(not oversized.outside.is_empty() and not oversized.issues.is_empty(), "Oversized headwear must fail the common outer frame")
			fixture.rig.apply_items({Constants.EquipmentSlotKind.HAND: "robots_tesla_coil"})
			var hand_position: Vector2 = fixture.rig.hand_item.global_position
			fixture.rig.hand_item.global_position += Vector2(100, 0)
			var detached: EquipmentFitFixture.Measurement = fixture.measure(Constants.EquipmentSlotKind.HAND)
			tests.check(detached.outside.is_empty() and detached.coverage() < EquipmentFitFixture.MIN_HAND_COVERAGE
				and not detached.issues.is_empty(), "A weapon inside its frame still fails when it leaves the paw")
			fixture.rig.hand_item.global_position = hand_position + Vector2(0, 150)
			var grounded: EquipmentFitFixture.Measurement = fixture.measure(Constants.EquipmentSlotKind.HAND)
			tests.check(not grounded.below_ground.is_empty() and not grounded.issues.is_empty(), "A held item below the soles cannot pass")
			fixture.rig.hand_item.global_position = hand_position
			fixture.rig.apply_items({Constants.EquipmentSlotKind.HEAD: "district_flat_cap", Constants.EquipmentSlotKind.HAND: "robots_tesla_coil"})
			fixture.position = Vector2(91, 57)
			fixture.scale = Vector2(0.45, 0.45)
			tests.check(fixture.measure(Constants.EquipmentSlotKind.HEAD).issues.is_empty()
				and fixture.measure(Constants.EquipmentSlotKind.HAND).issues.is_empty(),
				"The fit contract uses panda-local units, independent of screen placement and scale")
			fixture.queue_free()
			await story.frames()
		)

		await tests.it("grows every pet form in visible height footprint and opaque area", func() -> void:
			tests.check(Constants.PET_FORM_HEIGHTS == [120.0, 160.0, 200.0], "All pets use the authored 120 / 160 / 200 local-unit form heights")
			var fixture: PetGrowthFixture = preload("res://tests/game/content/fixtures/pet_growth.tscn").instantiate() as PetGrowthFixture
			add_child(fixture)
			var pets: Dictionary[PetData, bool] = {}
			for skill: SkillData in DR.skills.values():
				if skill.pet != null:
					pets[skill.pet] = true
			var review_all: bool = OS.get_cmdline_user_args().has("--pet-growth-review")
			var report_dir: String = "res://temp/ui-review/pet-growth/%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), OS.get_process_id()]
			var reports: Array[Dictionary] = []
			for pet: PetData in pets:
				fixture.configure(pet)
				var measurements: Array[PetGrowthFixture.Measurement] = fixture.measure()
				var passed: bool = true
				var forms: Array[Dictionary] = []
				for index: int in measurements.size():
					var fit: PetGrowthFixture.Measurement = measurements[index]
					var valid: bool = tests.check(fit.issues.is_empty(), "Pet growth %s form %d: %s" % [pet.resource_path, index + 1, "; ".join(fit.issues)])
					passed = passed and valid
					forms.append({"form": index + 1, "width": fit.bounds.size.x, "height": fit.bounds.size.y,
						"bottom": fit.bounds.end.y, "opaque_area": fit.area, "issues": Array(fit.issues)})
				if not passed or review_all:
					if reports.is_empty():
						tests.check(DirAccess.make_dir_recursive_absolute(report_dir) == OK, "Pet growth review directory is writable")
					tests.check(fixture.report(measurements).save_png(report_dir.path_join(pet.id + ".png")) == OK, "Pet growth overlay is saved: " + pet.id)
					reports.append({"id": pet.id, "name": pet.display_name, "resource": pet.resource_path, "forms": forms})
			if not reports.is_empty():
				var manifest: FileAccess = FileAccess.open(report_dir.path_join("manifest.json"), FileAccess.WRITE)
				if tests.check(manifest != null, "Pet growth manifest is writable"):
					manifest.store_string(JSON.stringify(reports, "  ") + "\n")
					manifest.close()
				print("Pet growth reports: " + report_dir)
			fixture.queue_free()
			await story.frames()
		)

		await tests.it("rejects equal shrinking padded and floating pet forms", func() -> void:
			var fixture: PetGrowthFixture = preload("res://tests/game/content/fixtures/pet_growth.tscn").instantiate() as PetGrowthFixture
			add_child(fixture)
			var pet: PetData = DR.skills["summoner_first_helper"].pet
			fixture.configure(pet)
			fixture.rigs[1].artwork.scale *= 120.0 / 160.0
			tests.check(not fixture.measure()[1].issues.is_empty(), "An upgrade with the old form's height must fail")
			fixture.configure(pet)
			fixture.rigs[1].artwork.scale *= 0.5
			var shrinking: PetGrowthFixture.Measurement = fixture.measure()[1]
			tests.check(shrinking.bounds.size.y < 120.0 and shrinking.issues.size() >= 3,
				"A shrunken next form fails height footprint and opaque-area growth")
			fixture.configure(pet)
			var content: Image = fixture.rigs[1].artwork.texture.get_image().duplicate() as Image
			content.resize(270, 210, Image.INTERPOLATE_LANCZOS)
			var padded: Image = Image.create(540, 420, false, Image.FORMAT_RGBA8)
			padded.blit_rect(content, Rect2i(0, 0, 270, 210), Vector2i(135, 210))
			fixture.rigs[1].artwork.texture = ImageTexture.create_from_image(padded)
			tests.check(not fixture.measure()[1].issues.is_empty(), "A correct PNG canvas cannot hide a smaller visible character in transparent padding")
			fixture.configure(pet)
			var thin: Image = Image.create(540, 420, false, Image.FORMAT_RGBA8)
			thin.fill_rect(Rect2i(250, 0, 40, 420), Color.WHITE)
			fixture.rigs[1].artwork.texture = ImageTexture.create_from_image(thin)
			var narrow: PetGrowthFixture.Measurement = fixture.measure()[1]
			tests.check(is_equal_approx(narrow.bounds.size.y, 160.0)
				and "; ".join(narrow.issues).contains("footprint did not grow") and "; ".join(narrow.issues).contains("opaque area"),
				"Correct height alone cannot disguise a narrower and less substantial next form")
			fixture.configure(pet)
			fixture.rigs[2].artwork.position.y -= 12.0
			tests.check(not fixture.measure()[2].issues.is_empty(), "A larger form must still stand on the same ground")
			fixture.configure(pet)
			fixture.position = Vector2(47, 91)
			fixture.scale = Vector2(0.6, 0.6)
			fixture.rotation = 0.2
			for fit: PetGrowthFixture.Measurement in fixture.measure():
				tests.check(fit.issues.is_empty(), "Screen translation rotation and scale do not change the local pet growth contract")
			fixture.queue_free()
			await story.frames()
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
				and DR.skills["common_frozen_time"].effect_type == Constants.SkillEffectType.SHIELD
				and DR.skills["mage_fireball"].effect_type == Constants.SkillEffectType.THORNS,
				"Summoning, mechanical shields, gravity and nettles retain their authored audio categories")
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
				if slot.id not in ["basic_attack", "attack", "ultimate"]:
					tests.check(slot.skill == null, "Support and pet start empty and unlock from levels: " + slot.id)
					continue
				if not tests.check(slot.skill != null, "Player template requires one starter skill in slot: " + slot.id):
					continue
				tests.check(not slot.skill.has_effect(SkillEffectData.Kind.SUMMON),
					"Starter skill %s must not summon a pet; summons unlock only from levels: %s" % [slot.skill.id, slot.skill.resource_path])
				starters[slot.skill.id] = true
			tests.check(starters.size() == 3 and starters.has("warrior_strike")
				and starters.has("warrior_power_strike") and starters.has("warrior_sweeping_strike"),
				"Player template equips its ordinary strike, one free charged attack and one simple free ultimate")
			var attack: SkillData = DR.skills["warrior_power_strike"]
			tests.check(attack.slot.id == "attack" and attack.slot.threshold == 3 and attack.effects.size() == 1
				and attack.effects[0].kind == SkillEffectData.Kind.DAMAGE
				and attack.effects[0].damage_type == SkillEffectData.DamageType.PHYSICAL
				and attack.effects[0].target == SkillEffectData.Target.OPPONENT
				and attack.effects[0].magnitude == 2.0,
				"The starter attack charges after three correct answers and deals one physical x2 hit without extra effects")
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
			var expected_starters: Array[String] = ["warrior_power_strike", "warrior_strike", "warrior_sweeping_strike"]
			var actual_starters: Array[String] = []
			actual_starters.assign(starters.keys())
			actual_starters.sort()
			var owned_starters: Array[String] = PD.campaign.owned_skill_ids.duplicate()
			owned_starters.sort()
			tests.check(actual_starters == expected_starters and owned_starters == expected_starters,
				"A fresh profile owns its ordinary strike, charged attack and simple ultimate, but no support or pet")
			for zone: ZoneData in DR.campaign.zones:
				for level: CampaignLevelData in zone.levels:
					for content: BaseGameData in level.all_unlocks():
						if content is SkillData:
							var skill: SkillData = content as SkillData
							tests.check(skill.ordinary_attack or skill.slot != null,
								"Level %s must reward an equippable player skill: %s" % [level.id, skill.id])
		)

		await tests.it("opens every charged slot before the first boss", func() -> void:
			var forest: ZoneData = DR.campaign.zones[0]
			tests.check(forest.levels[2].gold_reward == DR.skills["warrior_blade_whirlwind"]
				and DR.skills["warrior_blade_whirlwind"].price == 392,
				"The third forest lesson opens the affordable 392-coin mass ultimate, not a second-zone boss")
			var categories: Array[String] = []
			for level: CampaignLevelData in forest.levels:
				if level.is_boss:
					break
				for content: BaseGameData in level.all_unlocks():
					if content is SkillData and (content as SkillData).slot != null:
						var slot_id: String = (content as SkillData).slot.id
						if not categories.has(slot_id):
							categories.append(slot_id)
			categories.sort()
			tests.check(categories == ["attack", "support", "tactic", "ultimate"],
				"All four charged slots have their own purchase unlock before the first boss")
		)

		await tests.it("advances skill rarity once per three zones and keeps distinct rewards", func() -> void:
			var previous_prices: Dictionary[String, int] = {}
			var previous_rarities: Dictionary[String, int] = {}
			var mechanics: Dictionary[String, String] = {}
			for zone: ZoneData in DR.campaign.zones:
				var expected_rarity: int = floori(float(DR.campaign.zones.find(zone)) / Constants.ZONES_PER_RARITY)
				for level: CampaignLevelData in zone.levels:
					for content: BaseGameData in level.all_unlocks():
						if content is not SkillData:
							continue
						var skill: SkillData = content as SkillData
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
						if skill.pet != null:
							var forms: Array[EnemyData] = [skill.pet.actor]
							forms.append_array(skill.pet.upgrades)
							for form: EnemyData in forms:
								tests.check(form.skills[0].rarity == skill.rarity,
									"A pet attack uses its summon rarity's separate attack budget: " + skill.id + "/" + form.id)
		)

		await tests.it("keeps equipment rewards valid without dropping old purchases", func() -> void:
			var counts: Dictionary[String, Vector2i] = {}
			for item: ItemData in DR.items.values():
				var rule: Dictionary = ProgressionUtils.requirement(item, DR.campaign)
				if item.legacy_only:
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
			for old_id: String in SaveMigration.LEGACY_ITEM_IDS:
				tests.check(not DR.items.has(old_id) and DR.items.has(SaveMigration.LEGACY_ITEM_IDS[old_id]),
					"Retired item ID must map directly to a registered replacement: " + old_id)
			for zone: ZoneData in DR.campaign.zones:
				var count: Vector2i = counts.get(zone.id, Vector2i.ZERO)
				tests.check(count.x > 0 and count.y > 0,
					"Zone %s must offer equipment for both slots." % zone.id)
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
				tests.check(roles.has(Constants.EnemyRole.DAMAGE) and roles.has(Constants.EnemyRole.TANK)
					and roles.has(Constants.EnemyRole.SUPPORT), "Zone needs a damage dealer, tank and support: " + zone.id)
		)

		await tests.it("requires two non-support companions in an authored support wave", func() -> void:
			var support: EnemyData = DR.enemies["forest_mushroom_round"]
			var damage: EnemyData = DR.enemies["forest_goblin"]
			var tank: EnemyData = DR.enemies["forest_stump"]
			var boss: EnemyData = DR.enemies["forest_boss"]
			var wave: BattleWaveData = BattleWaveData.new()
			wave.enemies = [support]
			var errors: PackedStringArray = wave.validate()
			tests.check(errors.size() == 1 and errors[0].contains(support.id)
				and errors[0].contains("requires at least two non-support allies; found 0"),
				"A lone non-attacking support is rejected with its resource identity and missing companions")
			wave.enemies = [support, damage]
			tests.check(not wave.validate().is_empty(), "One attacking companion is not enough for a support")
			wave.enemies = [support, support, support]
			tests.check(not wave.validate().is_empty(), "Supports cannot count each other as attacking companions")
			wave.enemies = [support, support, damage]
			tests.check(not wave.validate().is_empty(), "A three-member party with two supports still lacks two attackers")
			wave.enemies = [support, damage, null]
			tests.check("; ".join(wave.validate()).contains("requires at least two non-support allies; found 1"),
				"A missing enemy cannot count as a support's second companion")
			wave.enemies = [support, damage, tank]
			tests.check(wave.validate().is_empty(), "A support can join a damage dealer and a tank")
			wave.enemies = [support, damage, damage]
			tests.check(wave.validate().is_empty(), "Two concrete attackers can be instances of the same species")
			wave.enemies = [support, support, damage, tank]
			tests.check(wave.validate().is_empty(), "A larger party can carry two supports when two non-support companions remain")
			wave.enemies = [support, boss]
			tests.check(not wave.validate().is_empty(), "A boss alone is still only one companion")
			wave.enemies = [support, boss, damage]
			tests.check(wave.validate().is_empty(), "A boss and one attacking guard supply the two required companions")
			wave.enemies = [damage]
			tests.check(wave.validate().is_empty(), "A single attacking enemy remains a valid small wave")
			wave.enemies = [damage, tank]
			tests.check(wave.validate().is_empty(), "A two-enemy wave remains valid without a support")
		)

		await tests.it("provides boss waves and defeated creature poses", func() -> void:
			var player: PlayerData = DR.player_template.create_state()
			var simulation: BattleSimulation = BattleSimulation.create(player, player.skill_slots, DR.levels["forest_nouns"].waves)
			for mistake: int in 3:
				simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(simulation.snapshot().player.health > 0 and not simulation.can_use_skill(player.skill_slots.find(player.skill_slot("support"))),
				"The starter survives three entry-level mistakes without an unearned support skill")
			for level: CampaignLevelData in DR.campaign.all_levels():
				for content: BaseGameData in level.all_unlocks():
					var archived: bool = (content as SkillData).legacy_only if content is SkillData else (content as ItemData).legacy_only
					tests.check(not archived, "A reward cannot point to archived content: " + level.id + "/" + content.id)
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
			for skill: SkillData in DR.skills.values():
				if skill.enemy_summon == null:
					continue
				for summoned: EnemyData in skill.enemy_summon.variants:
					tests.check(DR.enemies.get(summoned.id) == summoned and summoned.defeated_texture != null,
						"Summoned ally must be registered content with an intact defeated pose: " + summoned.resource_path)
			for wave: BattleWaveData in DR.level_by_id("computer_boss").waves:
				tests.check(wave.enemies.size() == 5 and wave.boss().skills[0] == DR.skills["computer_claude_subagents"],
					"Every Claude form starts with four subagents and uses the ordinary shared summon skill: " + wave.resource_path)
				var expected: Array[String] = ["computer_mini_claude_2", "computer_mini_claude_2", "computer_mini_claude_2", "computer_mini_claude_2"]
				var guards: Array[String] = []
				for enemy: EnemyData in wave.enemies:
					if enemy.role != Constants.EnemyRole.BOSS:
						guards.append(enemy.id)
				tests.check(guards == expected, "Claude's initial guards all use its single subagent species: " + wave.resource_path)
			var summon: EnemySummonData = DR.skills["computer_claude_subagents"].enemy_summon
			tests.check(summon.variants == [DR.enemies["computer_mini_claude_2"]] and summon.count == 4,
				"Claude's summon requests four helpers of the same single species as its opening formations")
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
