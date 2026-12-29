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
	await tests.describe("Save serialization", func() -> void:
		await tests.it("sanitizes malformed fields without mutating their source", func() -> void:
			tests.check(SaveUtils.safe_int(-1, 2, 0, 3) == 0 and SaveUtils.safe_int(10, 2, 0, 3) == 3,
				"Saved integer values stay within their allowed range")
			tests.check(SaveUtils.safe_int(1.9, 2, 0, 3) == 1, "JSON numbers restore as whole values")
			tests.check(SaveUtils.safe_int("3", 2, 0, 3) == 2 and SaveUtils.safe_int(INF, 2, 0, 3) == 2
				and SaveUtils.safe_int(NAN, 2, 0, 3) == 2, "Invalid saved numbers retain their resource default")
			var ids: Array = ["sword", "unknown", "sword", 42, "farmer_hat"]
			tests.check(SaveUtils.known_ids(ids, ["sword", "farmer_hat"]) == ["sword", "farmer_hat"]
				and ids.size() == 5, "Saved IDs are filtered and deduplicated without modifying their source")
			tests.check(SaveUtils.known_ids(null, ["sword"]).is_empty(), "A missing ID list restores as empty")
			var slots: Array = [{"slot_id": "hand", "item_id": "sword"}, {"slot_id": "head", "item_id": ""},
				{"slot_id": "body", "item_id": 42}, "invalid"]
			tests.check(SaveUtils.slot_assignments(slots, "item_id") == {"hand": "sword", "head": ""},
				"Slot restoration retains explicit empty assignments and ignores malformed entries")
			tests.check(SaveUtils.slot_assignments(null, "skill_id").is_empty(), "Missing slot assignments restore as empty")
			tests.check(SaveUtils.dictionary({"money": 123}) == {"money": 123}
				and SaveUtils.dictionary([]).is_empty() and SaveUtils.dictionary(null).is_empty(),
				"Only saved objects can supply dictionary fields")
		)

		await tests.it("loads the current save without changing values or sharing mutable state", func() -> void:
			var player: PlayerData = load("res://game_data/player/player.tres")
			var item: ItemData = preload("res://game_data/item/forest/rootbreaker.tres")
			var skill: SkillData = load("res://game_data/skill/forest/heavy_root.tres")
			var saved: Dictionary = {"version": SaveMigration.SAVE_VERSION, "learning_language": "en", "language_profiles": {},
				"player": {"money": 123, "equipment_slots": [
				{"slot_id": "hand", "item_id": "rootbreaker"}], "skill_slots": [{"slot_id": "card_1", "skill_id": skill.id}]},
				"campaign": {"id": "учёба", "owned_item_ids": ["rootbreaker"], "level_ratings": {"forest_nouns": 2}}}
			var original: Dictionary = saved.duplicate(true)
			var migrated: Dictionary = SaveMigration.migrate_save(saved, player, CampaignData.new(), {skill.id: skill}, {item.id: item}, [])
			tests.check(migrated == original, "Current save does not need migration")
			migrated.player.money = 0
			tests.check(saved == original, "Returned current save owns its nested state independently")
		)

		await tests.it("migrates weapon and card assignments for both V13 courses", func() -> void:
			var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
			var player: PlayerData = DR.data.player
			var profile: Dictionary = {"player": {"skill_slots": [
				{"slot_id": "basic_attack", "skill_id": "library_mage_attack"},
				{"slot_id": "fourth", "skill_id": "mage_fireball"},
				{"slot_id": "tactic", "skill_id": "summoner_first_helper"},
				{"slot_id": "support", "skill_id": ""},
				{"slot_id": "ultimate", "skill_id": "warrior_sweeping_strike"},
				{"slot_id": "attack", "skill_id": "warrior_power_strike"}],
				"skill_experience": {"library_mage_attack": 41}},
				"campaign": {"owned_skill_ids": ["library_mage_attack", "mage_fireball"]}}
			var source: Dictionary = profile.duplicate(true)
			source.merge({"version": 13.0, "learning_language": "en", "language_profiles": {"de": profile}})
			source.player.skill_slots[2].skill_id = ""
			var result: Dictionary = SaveMigration.migrate_save(source, player, CampaignData.new(), DR.data.skills, DR.data.items, [])
			for course: Dictionary in [result, result.language_profiles.de]:
				tests.check(SaveUtils.slot_assignments(course.player.skill_slots, "skill_id") == {
					"card_1": "warrior_power_strike", "card_2": "", "card_3": "warrior_sweeping_strike",
					"card_4": "mage_fireball", "pet": "" if is_same(course, result) else "summoner_first_helper"},
					"Each language keeps its own assignments by ID, including empty slots")
				tests.check(course.campaign.owned_skill_ids == ["mage_fireball"]
					and course.player.skill_experience.library_mage_attack == 41,
					"Weapon experience survives removal of standalone attack ownership")
		)

		await tests.it("removes absent pets and skills from all supported save versions", func() -> void:
			var player: PlayerData = load("res://game_data/player/player.tres")
			var current: SkillData = SkillData.new()
			current.id = "current_pet"
			current.slot = player.skill_slot("pet")
			current.pet = PetData.new()
			var attack: SkillData = SkillData.new()
			attack.id = "current_attack"
			attack.slot = player.skill_slot("card_1")
			var skills: Dictionary[String, SkillData] = {current.id: current, attack.id: attack}
			for version: int in [10, 11, SaveMigration.LANGUAGE_PROFILES_VERSION, 13, SaveMigration.SAVE_VERSION]:
				var source: Dictionary = {"version": version, "player": {"money": 321, "skill_slots": [
					{"slot_id": "tactic", "skill_id": "retired_pet"}, {"slot_id": "attack", "skill_id": attack.id},
					{"slot_id": "basic_attack", "skill_id": "retired_attack"}, {"slot_id": "ultimate", "skill_id": "retired_ultimate"}],
					"question_progress": {"fruit": {"shown_count": 5, "correct_count": 3, "last_checked_at": 123}},
					"topic_last_practiced_at": {"fruit": 123}}, "campaign": {
					"owned_skill_ids": ["retired_pet", "retired_attack", "retired_ultimate", current.id, attack.id],
					"unlocked_skill_ids": ["retired_pet", "retired_unbought_skill", "retired_attack", "retired_ultimate", current.id, attack.id],
					"visited_zone_ids": ["forest"], "last_level_id": "forest_verbs"}}
				var before: Dictionary = source.duplicate(true)
				if version == SaveMigration.SAVE_VERSION:
					source.player.skill_slots = [{"slot_id": "pet", "skill_id": "retired_pet"},
						{"slot_id": "card_1", "skill_id": attack.id}, {"slot_id": "card_3", "skill_id": "retired_ultimate"}]
				if version >= SaveMigration.LANGUAGE_PROFILES_VERSION:
					source.learning_language = "en"
					source.language_profiles = {}
					before = source.duplicate(true)
				var migrated: Dictionary = SaveMigration.migrate_save(source, player, CampaignData.new(), skills, {}, [])
				tests.check(migrated.campaign.owned_skill_ids == [current.id, attack.id]
					and migrated.campaign.unlocked_skill_ids == [current.id, attack.id]
					and SaveUtils.slot_assignments(migrated.player.skill_slots, "skill_id") == {
						"pet": "", "card_1": attack.id, "card_3": ""},
					"V%d drops absent owned, unlocked-only and equipped pets and skills while keeping current content" % version)
				tests.check(migrated.player.money == 321 and migrated.player.question_progress == before.player.question_progress
					and migrated.player.topic_last_practiced_at == before.player.topic_last_practiced_at
					and migrated.campaign.visited_zone_ids == before.campaign.visited_zone_ids
					and migrated.campaign.last_level_id == before.campaign.last_level_id,
					"Content cleanup neither changes money nor resets learning history, visits or map location")
				tests.check(source == before and SaveMigration.migrate_save(migrated, player, CampaignData.new(), skills, {}, []) == migrated,
					"Content cleanup owns its data and does not resurrect removed cards on repeated loading")
		)

		await tests.it("round-trips typed level states through numeric JSON", func() -> void:
			var topic: LearningTopic = LearningTopic.new()
			topic.id = "fixture_topic"
			var zone: ZoneData = ZoneData.new()
			for id: String in ["unlocked", "locked", "completed", "gold"]:
				var level: CampaignLevelData = CampaignLevelData.new()
				level.id = id
				level.topic = topic
				zone.levels.append(level)
			var template: CampaignData = CampaignData.new()
			template.zones = [zone]
			template.learning_course.topics = {topic.id: topic}
			var state: CampaignData = template.create_state()
			state.level_ratings = {"unlocked": Constants.LevelState.UNLOCKED, "locked": Constants.LevelState.UNLOCKED,
				"completed": Constants.LevelState.COMPLETED, "gold": Constants.LevelState.GOLD}
			var saved: Dictionary = JSON.parse_string(JSON.stringify(state.serialize()))
			tests.check(saved.level_ratings == JSON.parse_string('{"unlocked":0,"locked":0,"completed":1,"gold":2}'),
				"Enum results retain the numeric ID-to-result JSON save schema")
			var restored: CampaignData = template.create_state()
			restored.restore(saved, {}, {}, PlayerData.new(), [])
			var gold: Constants.LevelState = restored.level_ratings["gold"]
			tests.check(restored.level_ratings == state.level_ratings and gold == Constants.LevelState.GOLD,
				"JSON numbers restore all three campaign results into the enum-typed dictionary")
			tests.check(restored.level_state("unlocked") == Constants.LevelState.UNLOCKED
				and restored.level_state("locked") == Constants.LevelState.LOCKED
				and restored.level_state("completed") == Constants.LevelState.COMPLETED
				and restored.level_state("gold") == Constants.LevelState.GOLD,
				"The same enum resolves all four level states after loading without a serialized lock flag")
			var copied: CampaignData = restored.create_state()
			copied.level_ratings["gold"] = Constants.LevelState.COMPLETED
			tests.check(restored.level_ratings["gold"] == Constants.LevelState.GOLD
				and template.level_ratings.is_empty(),
				"Copying typed level results keeps runtime progress independent of its template and source")
		)

		await tests.it("restores only pending appearances of unlocked islands", func() -> void:
			var topic: LearningTopic = LearningTopic.new()
			topic.id = "fixture_topic"
			var first_level: CampaignLevelData = CampaignLevelData.new()
			first_level.id = "first_boss"
			var next_level: CampaignLevelData = CampaignLevelData.new()
			next_level.id = "next_lesson"
			next_level.topic = topic
			var first: ZoneData = ZoneData.new()
			first.id = "first"
			first.levels = [first_level]
			var next: ZoneData = ZoneData.new()
			next.id = "next"
			next.levels = [next_level]
			var template: CampaignData = CampaignData.new()
			template.zones = [first, next]
			template.learning_course.topics = {topic.id: topic}
			var source: Dictionary = {"level_ratings": {"first_boss": 1},
				"pending_zone_reveal_ids": ["next", "next", "first", "removed"]}
			var state: CampaignData = template.create_state()
			state.restore(source, {}, {}, PlayerData.new(), [])
			tests.check(state.pending_zone_reveal_ids == ["next"],
				"Restoration keeps only distinct, unlocked, nonstarter islands awaiting their appearance")
			var restored: CampaignData = template.create_state()
			restored.restore(state.serialize(), {}, {}, PlayerData.new(), [])
			tests.check(restored.pending_zone_reveal_ids == ["next"],
				"An unacknowledged island appearance survives a save round trip")
			var copied: CampaignData = state.create_state()
			copied.pending_zone_reveal_ids.clear()
			tests.check(state.pending_zone_reveal_ids == ["next"] and template.pending_zone_reveal_ids.is_empty()
				and source.pending_zone_reveal_ids.size() == 4,
				"Runtime appearance queues do not mutate templates, copies or parsed save data")
			state = template.create_state()
			state.restore({"pending_zone_reveal_ids": ["next"], "level_ratings": {}}, {}, {}, PlayerData.new(), [])
			tests.check(state.pending_zone_reveal_ids.is_empty(), "A locked island cannot acquire an appearance from corrupt saved data")
			state.restore({"level_ratings": {"first_boss": 1}}, {}, {}, PlayerData.new(), [])
			tests.check(state.is_zone_unlocked(1) and state.pending_zone_reveal_ids.is_empty(),
				"Older saves without an appearance queue retain unlocked islands without replaying their discovery")
		)

		await tests.it("opens an appended island without completing it or changing saved purchases", func() -> void:
			var topic: LearningTopic = LearningTopic.new()
			topic.id = "fixture_topic"
			var template: CampaignData = CampaignData.new()
			template.learning_course.topics = {topic.id: topic}
			var previous: ZoneData = ZoneData.new()
			previous.id = "previous"
			var old_level: CampaignLevelData = CampaignLevelData.new()
			old_level.id = "previous_boss"
			old_level.topic = topic
			previous.levels = [old_level]
			var appended: ZoneData = ZoneData.new()
			appended.id = "appended"
			var new_level: CampaignLevelData = CampaignLevelData.new()
			new_level.id = "appended_lesson"
			new_level.topic = topic
			var reward: ItemData = preload("res://game_data/item/forest/rootbreaker.tres")
			new_level.reward = reward
			appended.levels = [new_level]
			template.zones = [previous, appended]
			var item: ItemData = preload("res://game_data/item/lab/sample_tongs.tres")
			var saved: Dictionary = {"last_level_id": "previous_boss", "level_ratings": {"previous_boss": 2},
				"owned_item_ids": [item.id], "unlocked_item_ids": [item.id]}
			var original: Dictionary = saved.duplicate(true)
			var state: CampaignData = template.create_state()
			var player: PlayerData = PlayerData.new()
			player.money = 876
			state.restore(saved, {item.id: item, reward.id: reward}, {}, player, [])
			tests.check(state.level_state("previous_boss") == Constants.LevelState.GOLD
				and state.level_state("appended_lesson") == Constants.LevelState.UNLOCKED
				and state.is_zone_unlocked(1),
				"A completed former final island opens only the appended island's first lesson")
			tests.check(state.owned_item_ids == [item.id] and state.unlocked_item_ids == [item.id]
				and not state.is_content_unlocked(reward) and player.money == 876
				and state.last_level_id == "previous_boss" and state.pending_zone_reveal_ids.is_empty(),
				"Loading preserves the wallet, purchases and map destination without free rewards or replayed appearances")
			tests.check(saved == original and template.level_ratings.is_empty(),
				"Reconciliation neither rewrites the input save nor mutates the content template")
		)

		await tests.it("restores recorded reward access without deriving it from a trophy", func() -> void:
			var trophy: ItemData = ItemData.new()
			trophy.id = "boss_trophy_reward"
			var boss: CampaignLevelData = CampaignLevelData.new()
			boss.id = "boss"
			boss.reward = trophy
			var zone: ZoneData = ZoneData.new()
			zone.id = "island"
			zone.levels = [boss]
			var template: CampaignData = CampaignData.new()
			template.zones = [zone]
			var saved: Dictionary = {"level_ratings": {"boss": 2}, "unlocked_item_ids": []}
			var original: Dictionary = saved.duplicate(true)
			var player: PlayerData = PlayerData.new()
			player.money = 123
			var restored: CampaignData = template.create_state()
			restored.restore(saved, {trophy.id: trophy}, {}, player, [])
			tests.check(not restored.is_content_unlocked(trophy)
				and restored.level_ratings["boss"] == Constants.LevelState.GOLD,
				"A saved trophy survives without unlocking an unrecorded reward")
			var recorded: Dictionary = saved.duplicate(true)
			recorded.level_ratings["boss"] = 1
			recorded.unlocked_item_ids = [trophy.id]
			restored.restore(recorded, {trophy.id: trophy}, {}, player, [])
			tests.check(restored.is_content_unlocked(trophy) and restored.owned_item_ids.is_empty()
				and player.money == 123 and player.equipment_slots.is_empty(),
				"Recorded access survives without a trophy, purchase or change to the wallet")
			tests.check(saved == original and template.unlocked_item_ids.is_empty(),
				"Restoring a gold reward leaves the source save and content template unchanged")
		)

		await tests.it("takes loadout rarity from authored content", func() -> void:
			var template: PlayerData = load("res://game_data/player/player.tres")
			var item: ItemData = preload("res://game_data/item/lab/sample_tongs.tres")
			var skill: SkillData = load("res://game_data/skill/lab/caustic_concentrate.tres")
			var player: PlayerData = template.create_state()
			var campaign: CampaignData = CampaignData.new()
			campaign.owned_item_ids = ["lab_sample_tongs"]
			campaign.owned_skill_ids = ["lab_caustic_splash"]
			var saved: Dictionary = {"money": 456, "equipment_slots": [
				{"slot_id": "head", "item_id": ""}, {"slot_id": "hand", "item_id": "lab_sample_tongs"}], "skill_slots": [
				{"slot_id": "card_1", "skill_id": "lab_caustic_splash"},
				{"slot_id": "card_2", "skill_id": ""}, {"slot_id": "card_3", "skill_id": ""},
				{"slot_id": "card_4", "skill_id": ""},
				{"slot_id": "pet", "skill_id": ""}], "question_progress": {}, "topic_last_practiced_at": {}}
			player.restore(saved, campaign, {item.id: item}, {skill.id: skill})
			tests.check(player.money == 456 and player.equipment_slot("hand").item_id == "lab_sample_tongs"
				and player.skill_slot("card_1").skill == skill and skill.rarity == Constants.Rarity.EPIC
				and item.rarity == Constants.Rarity.EPIC,
				"A save without rarity metadata retains paid equipment and skill assignments with rarity from authored content")
			tests.check(player.serialize() == saved and campaign.owned_item_ids == ["lab_sample_tongs"]
				and campaign.owned_skill_ids == ["lab_caustic_splash"],
				"Saving an epic loadout preserves the ID-only schema and ownership without copying rarity or archetypes into the profile")
		)

		await tests.it("preserves independent learning history and sanitizes invalid counters", func() -> void:
			var history: QuestionProgress = QuestionProgress.new()
			history.restore({"shown_count": 8, "correct_count": 6})
			history.record(true, 122)
			history.record(true, 123)
			var player: PlayerData = PlayerData.new()
			player.question_progress["en.apple"] = history
			player.topic_last_practiced_at["fruit"] = 123
			var saved: Dictionary = player.serialize()
			var restored: PlayerData = PlayerData.new()
			restored.restore(saved, CampaignData.new(), {}, {})
			tests.check(restored.question_progress["en.apple"].serialize() == {
				"shown_count": 10, "correct_count": 8, "last_checked_at": 123, "correct_streak": 2}
				and restored.topic_last_practiced_at == {"fruit": 123}, "Learning counters, streaks and practice times survive a save round trip")
			var independent: PlayerData = player.create_state()
			independent.question_progress["en.apple"].record(false, 456)
			independent.topic_last_practiced_at["fruit"] = 456
			tests.check(player.question_progress["en.apple"].shown_count == 10
				and player.question_progress["en.apple"].correct_streak == 2
				and independent.question_progress["en.apple"].correct_streak == 0
				and player.topic_last_practiced_at["fruit"] == 123,
				"A live player copy owns independent learning counters and dates")
			restored.restore({"question_progress": {"broken": "not an object", "negative": {
				"shown_count": -10, "correct_count": 20, "last_checked_at": -1}, "too_many_correct": {
				"shown_count": 3, "correct_count": 100, "last_checked_at": 17}, "wrong_types": {
				"shown_count": "10", "correct_count": INF, "last_checked_at": NAN}, 42: {}},
				"topic_last_practiced_at": {"fruit": -2, "invalid": "yesterday", 42: 7}}, CampaignData.new(), {}, {})
			tests.check(not restored.question_progress.has("broken") and not restored.question_progress.has("42")
				and restored.question_progress["negative"].serialize() == {
					"shown_count": 0, "correct_count": 0, "last_checked_at": 0, "correct_streak": 0},
				"Malformed history is ignored and negative counts cannot create fictitious answers")
			tests.check(restored.question_progress["too_many_correct"].correct_count == 3
				and restored.question_progress["wrong_types"].shown_count == 0
				and restored.topic_last_practiced_at == {"fruit": 0, "invalid": 0}, "Restoration clamps correct counts and validates timestamps")
		)

	)
	await tests.describe("V10 migration", func() -> void:
		await tests.it("removes missing content without refunds or replacement cards", func() -> void:
			var template: PlayerData = load("res://game_data/player/player.tres")
			var item: ItemData = preload("res://game_data/item/forest/rootbreaker.tres")
			var skill: SkillData = load("res://game_data/skill/forest/heavy_root.tres")
			var monster_action: SkillData = load("res://game_data/skill/monsters/magic_projectile.tres")
			var skills: Dictionary[String, SkillData] = {skill.id: skill, monster_action.id: monster_action}
			var items: Dictionary[String, ItemData] = {item.id: item}
			var enemy_ids: Array[String] = ["forest_goblin"]
			var source: Dictionary = {"version": 10, "player": {"money": 876, "equipment_slots": [
				{"slot_id": "hand", "item_id": "rootbreaker"}, {"slot_id": "head", "item_id": "farmer_hat"}],
				"skill_slots": [{"slot_id": "attack", "skill_id": skill.id},
					{"slot_id": "basic_attack", "skill_id": "mage_magic_bolt"},
					{"slot_id": "tactic", "skill_id": "warrior_battle_cry"}, {"slot_id": "support", "skill_id": ""}],
				"question_progress": {"apple": {"shown_count": 5, "correct_count": 3, "last_checked_at": 123}},
				"topic_last_practiced_at": {"forest_nouns": 123, "food": 100}}, "campaign": {
				"id": "learning_campaign", "owned_item_ids": ["sword", "rootbreaker"],
				"unlocked_item_ids": ["rootbreaker", "farmer_hat"],
				"owned_skill_ids": [skill.id, "mage_magic_bolt", "warrior_battle_cry", "monster_magic_projectile"],
				"unlocked_skill_ids": [skill.id, "poisoner_poison_needle"],
				"encountered_enemy_ids": ["forest_goblin", "numbers_ruler"], "visited_zone_ids": ["forest"],
				"level_ratings": {"forest_nouns": 3}, "last_level_id": "forest_math"}}
			var original: Dictionary = source.duplicate(true)
			var migrated: Dictionary = SaveMigration.migrate_save(source, template, CampaignData.new(), skills, items, enemy_ids)
			tests.check(migrated.version == SaveMigration.SAVE_VERSION and migrated.campaign.owned_item_ids == ["rootbreaker"]
				and migrated.campaign.unlocked_item_ids == ["rootbreaker"]
				and migrated.campaign.owned_skill_ids == [skill.id]
				and migrated.campaign.unlocked_skill_ids == [skill.id]
				and migrated.campaign.encountered_enemy_ids == ["forest_goblin"],
				"V10 cleanup removes absent items, cards and enemies, and never retains a monster action as player ownership")
			var assignments: Dictionary[String, String] = SaveUtils.slot_assignments(migrated.player.skill_slots, "skill_id")
			tests.check(migrated.player.equipment_slots == [{"slot_id": "hand", "item_id": "rootbreaker"},
				{"slot_id": "head", "item_id": ""}] and assignments == {
				"card_1": skill.id, "pet": "", "card_2": ""},
				"Removed equipment and cards leave explicitly empty slots without replacements")
			var campaign: CampaignData = CampaignData.new()
			campaign.owned_skill_ids = [skill.id]
			campaign.owned_item_ids = [item.id]
			var player: PlayerData = template.create_state()
			player.restore(migrated.player, campaign, items, skills)
			tests.check(player.equipment_slot("head").item_id.is_empty() and player.skill_slot("basic_attack") == null
				and player.skill_slot("pet").skill == null and player.skill_slot("card_2").skill == null
				and player.skill_slot("card_1").skill == skill and player.equipment_slot("hand").item_id == item.id,
				"Restoration does not refill removed assignments with starter cards or disturb compatible live equipment")
			tests.check(migrated.player.money == 876 and migrated.player.question_progress == original.player.question_progress
				and migrated.player.topic_last_practiced_at == original.player.topic_last_practiced_at
				and migrated.campaign.visited_zone_ids == original.campaign.visited_zone_ids
				and migrated.campaign.level_ratings == {"forest_nouns": 2}
				and migrated.campaign.last_level_id == original.campaign.last_level_id and source == original,
				"Cleanup keeps the wallet without refunds, progression and all learning history without mutating its source")
			tests.check(SaveMigration.migrate_save(migrated, template, campaign, skills, items, enemy_ids) == migrated,
				"Repeating current-format cleanup is idempotent")
		)

		await tests.it("reconciles paid retired equipment without charging again", func() -> void:
			var player: PlayerData = load("res://game_data/player/player.tres")
			var weapon: ItemData = preload("res://game_data/item/forest/rootbreaker.tres")
			var armor: ItemData = preload("res://game_data/item/forest/shepherd_hood.tres")
			var items: Dictionary[String, ItemData] = {weapon.id: weapon, armor.id: armor}
			var saved: Dictionary = {"version": 10, "player": {"money": 1234, "equipment_slots": [
				{"slot_id": "hand", "item_id": "robots_electro_hammer"}, {"slot_id": "head", "item_id": "bark_guard"}]},
				"campaign": {"owned_item_ids": ["rootbreaker", "robots_electro_hammer", "bark_guard"],
					"unlocked_item_ids": ["robots_electro_hammer", "rootbreaker", "bark_guard"],
					"level_ratings": {"ocean_math": 2}}}
			var before: Dictionary = saved.duplicate(true)
			var migrated: Dictionary = SaveMigration.migrate_save(saved, player, CampaignData.new(), {}, items, [])
			tests.check(migrated.campaign.owned_item_ids == ["rootbreaker", "shepherd_hood"]
				and migrated.campaign.unlocked_item_ids == ["rootbreaker", "shepherd_hood"],
				"Paid duplicates merge into the same rarity/build without charging again or losing ownership")
			tests.check(migrated.player.equipment_slots == [{"slot_id": "hand", "item_id": "rootbreaker"},
				{"slot_id": "head", "item_id": "shepherd_hood"}] and migrated.player.money == 1234
				and migrated.campaign.level_ratings == {"ocean_math": 1},
				"Retired gear retains paid replacements while an old two-star lesson becomes ordinary completion")
			tests.check(saved == before and SaveMigration.migrate_save(migrated, player, CampaignData.new(), {}, items, []) == migrated,
				"Equipment reconciliation owns its data and is stable on the next load")
			var restored: PlayerData = player.create_state()
			var campaign: CampaignData = CampaignData.new()
			campaign.restore(migrated.campaign, items, {}, restored, [])
			restored.restore(migrated.player, campaign, items, {})
			tests.check(restored.equipment_slot("hand").item_id == "rootbreaker"
				and restored.equipment_slot("head").item_id == "shepherd_hood" and restored.money == 1234
				and campaign.owned_item_ids == ["rootbreaker", "shepherd_hood"],
				"Restoring the reconciled profile actually equips paid replacements without another purchase")
		)

		await tests.it("preserves earned unlocks separately from gold and ownership", func() -> void:
			var topic: LearningTopic = LearningTopic.new()
			topic.id = "fixture_topic"
			var player: PlayerData = load("res://game_data/player/player.tres")
			var weapon: ItemData = preload("res://game_data/item/forest/rootbreaker.tres")
			var armor: ItemData = preload("res://game_data/item/forest/shepherd_hood.tres")
			var paid: SkillData = load("res://game_data/skill/forest/nettle_burst.tres")
			var companion: SkillData = load("res://game_data/skill/forest/sprout.tres")
			var nouns: CampaignLevelData = CampaignLevelData.new()
			nouns.id = "forest_nouns"
			nouns.topic = topic
			nouns.reward = weapon
			var verbs: CampaignLevelData = CampaignLevelData.new()
			verbs.id = "forest_verbs"
			verbs.topic = topic
			verbs.reward = companion
			var quiz: CampaignLevelData = CampaignLevelData.new()
			quiz.id = "forest_quiz"
			quiz.topic = topic
			quiz.reward = armor
			var zone: ZoneData = ZoneData.new()
			zone.id = "forest"
			zone.levels = [nouns, verbs, quiz]
			var template: CampaignData = CampaignData.new()
			template.zones = [zone]
			template.learning_course.topics = {topic.id: topic}
			var skills: Dictionary[String, SkillData] = {paid.id: paid, companion.id: companion}
			var items: Dictionary[String, ItemData] = {weapon.id: weapon, armor.id: armor}
			var source: Dictionary = {"version": 10, "player": {"money": 321, "skill_slots": [
				{"slot_id": "attack", "skill_id": paid.id}]}, "campaign": {
				"level_ratings": {nouns.id: 2, verbs.id: 3, quiz.id: 1},
				"owned_skill_ids": [paid.id], "unlocked_skill_ids": [paid.id]}}
			var original: Dictionary = source.duplicate(true)
			var result: Dictionary = SaveMigration.migrate_save(source, player, template, skills, items, [])
			tests.check(result.version == SaveMigration.SAVE_VERSION and result.campaign.level_ratings == {
				"forest_nouns": 1, "forest_verbs": 2, "forest_quiz": 1},
				"Old one/two-star victories stay completed; only the old ninety-percent result earns a trophy")
			tests.check(result.campaign.unlocked_item_ids == ["rootbreaker", "shepherd_hood"]
				and result.campaign.unlocked_skill_ids == [paid.id, companion.id]
				and result.campaign.owned_skill_ids == [paid.id] and result.player.money == 321,
				"V10 earned unlocks survive the stricter trophy gate without free purchases or wallet changes")
			var state: CampaignData = template.create_state()
			state.restore(result.campaign, items, skills, PlayerData.new(), [])
			tests.check(state.is_content_unlocked(weapon) and state.is_content_unlocked(paid)
				and state.level_ratings[nouns.id] == Constants.LevelState.COMPLETED and state.is_level_unlocked(quiz.id),
				"Restoration keeps grandfathered rewards and progression independently of gold")
			tests.check(SaveMigration.migrate_save(result, player, template, skills, items, []) == result and source == original,
				"Gold migration is independent of its source and idempotent")
			var imported: Dictionary = {"version": 11, "player": PlayerData.new().serialize(), "campaign": template.serialize()}
			imported.campaign.id = template.id
			imported.campaign.level_ratings = {"forest_nouns": 3}
			tests.check(not SaveUtils.prepare_import(imported, player, template, items, skills, []).error.is_empty(),
				"Current-format imports reject the removed third rating rather than silently inventing an achievement")
		)

		await tests.it("reconstructs missing unlock lists at their historical lesson and star threshold", func() -> void:
			var player: PlayerData = load("res://game_data/player/player.tres")
			var weapon: ItemData = preload("res://game_data/item/forest/rootbreaker.tres")
			var armor: ItemData = preload("res://game_data/item/forest/shepherd_hood.tres")
			var attack: SkillData = load("res://game_data/skill/forest/heavy_root.tres")
			var zone: ZoneData = ZoneData.new()
			for id: String in ["forest_nouns", "forest_gaps", "forest_adjectives", "forest_quiz"]:
				var level: CampaignLevelData = CampaignLevelData.new()
				level.id = id
				zone.levels.append(level)
			var campaign: CampaignData = CampaignData.new()
			campaign.zones = [zone]
			var skills: Dictionary[String, SkillData] = {attack.id: attack}
			var items: Dictionary[String, ItemData] = {weapon.id: weapon, armor.id: armor}
			var source: Dictionary = {"version": 10, "player": {"money": 321}, "campaign": {
				"level_ratings": {"forest_nouns": 1, "forest_gaps": 2}}}
			var original: Dictionary = source.duplicate(true)
			var result: Dictionary = SaveMigration.migrate_save(source, player, campaign, skills, items, [])
			tests.check(result.campaign.unlocked_item_ids == [armor.id]
				and result.campaign.unlocked_skill_ids.is_empty(),
				"Two-star gaps restores the old wreath as its reconciled item, not an unearned skill; one star grants nothing")
			source.campaign.level_ratings.forest_nouns = 2
			result = SaveMigration.migrate_save(source, player, campaign, skills, items, [])
			tests.check(result.campaign.unlocked_item_ids == [weapon.id, armor.id]
				and result.campaign.unlocked_skill_ids.is_empty(),
				"Two-star nouns restores only the item, never its former three-star attack")
			source.campaign.level_ratings.forest_nouns = 3
			source.campaign.level_ratings["forest_adjectives"] = 3
			source.campaign.level_ratings["forest_quiz"] = 3
			result = SaveMigration.migrate_save(source, player, campaign, skills, items, [])
			tests.check(result.campaign.unlocked_skill_ids == [attack.id]
				and not result.campaign.has("owned_skill_ids") and result.player.money == 321,
				"Three stars restore only surviving rewards, never removed ordinary or quiz cards, without buying anything or changing money: %s" % result)
			tests.check(SaveMigration.migrate_save(original, player, campaign, skills, items, []).campaign.unlocked_item_ids == [armor.id]
				and not original.campaign.has("unlocked_item_ids"),
				"Reconstruction leaves the input and its missing lists untouched")
		)

		await tests.it("adds free starter skills without replacing saved skills or explicit empty slots", func() -> void:
			var template: PlayerData = load("res://game_data/player/player.tres")
			var starter: SkillData = load("res://game_data/skill/common/basic_ultimate.tres")
			var starter_attack: SkillData = load("res://game_data/skill/forest/heavy_root.tres")
			var owned: SkillData = load("res://game_data/skill/ocean/whirlpool.tres")
			var owned_attack: SkillData = load("res://game_data/skill/forest/nettle_burst.tres")
			var ordinary: SkillData = load("res://game_data/skill/basic_attack.tres")
			var skills: Dictionary[String, SkillData] = {starter.id: starter, starter_attack.id: starter_attack,
				owned.id: owned, owned_attack.id: owned_attack, ordinary.id: ordinary}
			var level: CampaignLevelData = CampaignLevelData.new()
			level.id = "upgrade"
			level.reward = owned
			var attack_level: CampaignLevelData = CampaignLevelData.new()
			attack_level.id = "attack_upgrade"
			attack_level.reward = owned_attack
			var zone: ZoneData = ZoneData.new()
			zone.id = "fixture"
			zone.levels = [level, attack_level]
			var campaign: CampaignData = CampaignData.new()
			campaign.zones = [zone]
			var player: PlayerData = template.create_state()
			campaign.restore({"owned_skill_ids": [owned.id, owned_attack.id]}, {}, skills, player, [])
			player.restore({"money": 321, "skill_slots": [{"slot_id": "card_3", "skill_id": owned.id},
				{"slot_id": "card_1", "skill_id": owned_attack.id}]}, campaign, {}, skills)
			tests.check(player.skill_slot("card_3").skill == owned and player.skill_slot("card_1").skill == owned_attack
				and campaign.owned_skill_ids.has(owned.id) and campaign.owned_skill_ids.has(owned_attack.id)
				and campaign.owned_skill_ids.has(starter.id) and campaign.is_content_unlocked(starter)
				and campaign.owned_skill_ids.has(starter_attack.id) and campaign.is_content_unlocked(starter_attack)
				and player.money == 321,
				"Paid attack and ultimate remain equipped and owned; both starters become available without spending or changing the wallet")
			player.restore({"skill_slots": [{"slot_id": "card_3", "skill_id": ""},
				{"slot_id": "card_1", "skill_id": ""}]}, campaign, {}, skills)
			tests.check(player.skill_slot("card_3").skill == null and player.skill_slot("card_1").skill == null
				and campaign.owned_skill_ids.has(starter.id) and campaign.owned_skill_ids.has(starter_attack.id),
				"Explicit saved empty attack and ultimate slots stay empty even though the starters are available")
			var saved: Dictionary = player.serialize()
			var restored: PlayerData = template.create_state()
			restored.restore(saved, campaign, {}, skills)
			tests.check(restored.skill_slot("card_3").skill == null and restored.skill_slot("card_1").skill == null
				and restored.money == 321 and campaign.owned_skill_ids.has(owned.id)
				and campaign.owned_skill_ids.has(owned_attack.id),
				"A save round trip preserves empty assignments, previous purchases and wallet instead of reequipping starters")
		)

		await tests.it("moves a companion only into an unspecified compatible slot", func() -> void:
			var template: PlayerData = load("res://game_data/player/player.tres")
			var original_template: Dictionary = template.serialize()
			var companion: SkillData = load("res://game_data/skill/forest/sprout.tres")
			var fireball: SkillData = load("res://game_data/skill/forest/nettle_burst.tres")
			var shield: SkillData = load("res://game_data/skill/lava/obsidian_barrier.tres")
			var skills: Dictionary[String, SkillData] = {companion.id: companion, fireball.id: fireball, shield.id: shield}
			var campaign: CampaignData = CampaignData.new()
			campaign.owned_skill_ids = [companion.id, fireball.id, shield.id]
			var source: Dictionary = {"version": 10, "player": {"money": 876, "skill_slots": [
				{"slot_id": "attack", "skill_id": "summoner_first_helper"}], "question_progress": {
				"en.apple": {"shown_count": 5, "correct_count": 3, "last_checked_at": 123}},
				"topic_last_practiced_at": {"fruit": 123}}, "campaign": {
				"owned_skill_ids": [companion.id, fireball.id, shield.id],
				"level_ratings": {"forest_math": 3}}}
			var original: Dictionary = source.duplicate(true)
			var saved: Dictionary = SaveMigration.migrate_save(source, template, campaign, skills, {}, [])
			var player: PlayerData = template.create_state()
			player.restore(saved.player, campaign, {}, skills)
			tests.check(player.skill_slot("pet").skill == companion and player.skill_slot("card_1").skill == null
				and campaign.owned_skill_ids.has(fireball.id),
				"A saved companion moves from attack to the unspecified pet slot without auto-equipping another owned attack")
			tests.check(player.money == 876 and player.question_progress["en.apple"].serialize() == {
					"shown_count": 5, "correct_count": 3, "last_checked_at": 123, "correct_streak": 0}
				and player.topic_last_practiced_at == {"fruit": 123}
				and saved.campaign.owned_skill_ids == original.campaign.owned_skill_ids
				and saved.campaign.level_ratings == {"forest_math": 2},
				"Restoring a reclassified companion keeps money, ownership, lesson results and learning history")
			var round_trip: Dictionary = player.serialize()
			var restored: PlayerData = template.create_state()
			restored.restore(round_trip, campaign, {}, skills)
			tests.check(restored.serialize() == round_trip, "A relocated companion stays in the pet slot after another save round trip")
			saved.player.skill_slots.append({"slot_id": "pet", "skill_id": "summoner_first_helper"})
			player = template.create_state()
			player.restore(saved.player, campaign, {}, skills)
			tests.check(player.skill_slot("pet").skill == companion and player.skill_slot("card_1").skill == null
				and campaign.owned_skill_ids.has(companion.id),
				"An explicit compatible pet assignment survives without occupying attack")
			saved.player.skill_slots[1].skill_id = ""
			player = template.create_state()
			player.restore(saved.player, campaign, {}, skills)
			tests.check(player.skill_slot("pet").skill == null and campaign.owned_skill_ids.has(companion.id),
				"An explicitly empty pet slot remains empty without losing the purchased companion")
			saved.player.skill_slots.resize(1)
			campaign.owned_skill_ids = [fireball.id, shield.id]
			player = template.create_state()
			player.restore(saved.player, campaign, {}, skills)
			tests.check(player.skill_slot("pet").skill == null and not player.is_skill_equipped(companion.id),
				"A saved companion cannot be relocated or granted without ownership")
			tests.check(source == original and template.serialize() == original_template,
				"Restoration never rewrites the input save or shared player template")
		)

	)
	await tests.describe("Import boundaries", func() -> void:
		await tests.it("accepts supported save versions with valid root sections", func() -> void:
			tests.check(SaveMigration.is_supported_save({"version": 10.0, "player": {}, "campaign": {}})
				and SaveMigration.is_supported_save({"version": 11.0, "player": {}, "campaign": {}})
				and SaveMigration.is_current_save({"version": float(SaveMigration.SAVE_VERSION), "learning_language": "en",
					"language_profiles": {}, "player": {}, "campaign": {}}),
				"Legacy single-course saves and the current language-slot format remain readable from JSON")
			for version: int in range(5, 10):
				var obsolete: Dictionary = {"version": version, "player": {}, "campaign": {}}
				tests.check(not SaveMigration.is_supported_save(obsolete)
					and SaveMigration.migrate_save(obsolete, PlayerData.new(), CampaignData.new(), {}, {}, []).is_empty(),
					"Obsolete V%d cannot enter the V10 migration path" % version)
			for saved: Dictionary in [{}, {"version": 12}, {"version": "11"}, {"version": 10.5},
				{"version": INF}, {"version": 10, "player": []}, {"version": 11, "player": {}, "campaign": []}]:
				tests.check(not SaveMigration.is_supported_save(saved)
					and SaveMigration.migrate_save(saved, PlayerData.new(), CampaignData.new(), {}, {}, []).is_empty(),
					"Unsupported versions and malformed sections cannot be migrated: " + str(saved))
		)

		await tests.it("rejects corrupt imports without replacing current progress", func() -> void:
			var player: PlayerData = PlayerData.new()
			player.money = 123
			var campaign: CampaignData = CampaignData.new()
			campaign.id = "transfer_fixture"
			var source: Dictionary = {"version": SaveMigration.SAVE_VERSION, "learning_language": "en", "language_profiles": {},
				"player": player.serialize(), "campaign": campaign.serialize()}
			var parsed: Dictionary = SaveUtils.parse_json(SaveUtils.export_json(source))
			tests.check(parsed.error.is_empty() and parsed.data == JSON.parse_string(JSON.stringify(source)), "Transfer JSON retains the complete profile in parsed JSON types")
			for text: String in ["{broken", "[]", " ".repeat(SaveUtils.MAX_FILE_BYTES + 1)]:
				var invalid: Dictionary = SaveUtils.parse_json(text)
				tests.check(not invalid.error.is_empty() and invalid.data.is_empty(), "Invalid JSON, non-object roots and oversized input report recoverable import errors")
			var prepared: Dictionary = SaveUtils.prepare_import(parsed.data, player, campaign, {}, {}, [])
			tests.check(prepared.error.is_empty() and prepared.data == source and prepared.source_version == SaveMigration.SAVE_VERSION,
				"A current transfer normalizes without changing its wallet or format")
			var v10: Dictionary = source.duplicate(true)
			v10.version = 10
			prepared = SaveUtils.prepare_import(v10, player, campaign, {}, {}, [])
			tests.check(prepared.error.is_empty() and prepared.source_version == 10 and prepared.data == source,
				"The external import boundary upgrades V10 without changing the wallet or current assignments")
			var obsolete: Dictionary = source.duplicate(true)
			obsolete.version = 9
			prepared = SaveUtils.prepare_import(obsolete, player, campaign, {}, {}, [])
			tests.check(not prepared.error.is_empty() and prepared.data.is_empty() and obsolete.player.money == 123,
				"Obsolete imports return a recoverable unsupported-version error without replacing progress")
			var invalid: Dictionary = source.duplicate(true)
			invalid.player.money = -1
			tests.check(not SaveUtils.prepare_import(invalid, player, campaign, {}, {}, []).error.is_empty(), "A corrupt wallet cannot replace progress through import")
			invalid = source.duplicate(true)
			invalid.player.skill_slots = [{"slot_id": "card_1", "skill_id": ""}, {"slot_id": "card_1", "skill_id": ""}]
			tests.check(not SaveUtils.prepare_import(invalid, player, campaign, {}, {}, []).error.is_empty(), "Duplicate slot assignments are rejected at the import boundary")
			invalid = source.duplicate(true)
			invalid.campaign.id = "another_campaign"
			tests.check(SaveUtils.prepare_import(invalid, player, campaign, {}, {}, []).error.contains("другой кампании"), "A different campaign requires rejection, not a silent progress reset")
			invalid = source.duplicate(true)
			invalid.player.question_progress = []
			tests.check(not SaveUtils.prepare_import(invalid, player, campaign, {}, {}, []).error.is_empty(), "Import does not silently discard a malformed learning-history section")
			tests.check(source.player.money == 123 and source.player.skill_slots.is_empty(), "Transfer validation leaves its source unchanged")
		)

		await tests.it("migrates the old English slot and transfers all independent language slots", func() -> void:
			var player: PlayerData = PlayerData.new()
			player.money = 123
			var campaign: CampaignData = CampaignData.new()
			campaign.id = "language_transfer"
			var old: Dictionary = {"version": 11, "player": player.serialize(), "campaign": campaign.serialize()}
			var migrated: Dictionary = SaveMigration.migrate_save(old, player, campaign, {}, {}, [])
			tests.check(migrated.learning_language == "en" and migrated.language_profiles.is_empty()
				and migrated.player == old.player and migrated.campaign == old.campaign and not old.has("learning_language"),
				"A pre-language save becomes the English slot without resetting its progress or changing the source")
			var georgian: PlayerData = PlayerData.new()
			georgian.money = 17
			var history: QuestionProgress = QuestionProgress.new()
			history.restore({"shown_count": 4, "correct_count": 3, "last_checked_at": 456})
			georgian.question_progress["shared_question_id"] = history
			migrated.language_profiles = {"ka": {"player": georgian.serialize(), "campaign": campaign.serialize()}}
			var en: LearningCourse = LearningCourse.new()
			en.id = "en"
			var ka: LearningCourse = LearningCourse.new()
			ka.id = "ka"
			var courses: Dictionary[String, LearningCourse] = {"en": en, "ka": ka}
			var parsed: Dictionary = SaveUtils.parse_json(SaveUtils.export_json(migrated))
			var prepared: Dictionary = SaveUtils.prepare_import(parsed.data, PlayerData.new(), campaign, {}, {}, [], courses)
			tests.check(prepared.error.is_empty() and prepared.data == migrated
				and prepared.data.player.money == 123 and prepared.data.language_profiles.ka.player.money == 17,
				"JSON export and import preserve both wallets and independent answer counters in one file")
			var v12: Dictionary = migrated.duplicate(true)
			v12.version = 12
			prepared = SaveUtils.prepare_import(v12, player, campaign, {}, {}, [], courses)
			tests.check(prepared.error.is_empty() and prepared.source_version == 12 and prepared.data == migrated,
				"Import upgrades V12 with both language profiles intact")
			var corrupt: Dictionary = v12.duplicate(true)
			corrupt.language_profiles.ka.player.money = -1
			tests.check(not SaveUtils.prepare_import(corrupt, player, campaign, {}, {}, [], courses).error.is_empty(),
				"A corrupt inactive slot cannot silently replace the player's multi-language save")
			corrupt = migrated.duplicate(true)
			corrupt.language_profiles.ka.player.skill_slots = [{"slot_id": "card_1", "skill_id": ""},
				{"slot_id": "card_1", "skill_id": ""}]
			tests.check(not SaveUtils.prepare_import(corrupt, player, campaign, {}, {}, [], courses).error.is_empty(),
				"An inactive slot is validated before reconciliation can hide duplicate assignments")
			corrupt = migrated.duplicate(true)
			corrupt.language_profiles.en = {"player": player.serialize(), "campaign": campaign.serialize()}
			tests.check(not SaveUtils.prepare_import(corrupt, player, campaign, {}, {}, [], courses).error.is_empty(),
				"Two conflicting copies of the active language are rejected instead of losing one progression")
			corrupt = migrated.duplicate(true)
			corrupt.learning_language = "unsupported_course"
			tests.check(not SaveUtils.prepare_import(corrupt, player, campaign, {}, {}, [], courses).error.is_empty(),
				"An unsupported course is rejected without relabeling its learning history as English")
		)

	)
	await tests.finish()
