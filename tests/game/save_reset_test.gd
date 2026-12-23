extends Node

# --- @onready ---

@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _original_path: String
var _original_profile: Dictionary
var _original_music: float
var _original_sfx: float
var _fixtures: Array[String] = []
var _output: String = ""

# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile to protect real saves.")
		get_tree().quit(1)
		return
	_original_path = SD.save_path
	_original_profile = PD.serialize()
	_original_music = SD.music_volume
	_original_sfx = SD.sfx_volume
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	if not _output.is_empty():
		DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()

# --- Private ---

func _run() -> void:
	SD.music_volume = 0.35
	SD.sfx_volume = 0.65
	_test_v10_migration()
	_test_removed_content_migration()
	_test_library_reward_migration()
	await _test_map_after_migration()
	_test_backup_boundary()
	_test_periodic_archives()
	_test_new_install()
	_test_current_profile()
	_test_reassigned_skill_rewards()
	_test_disabled_saves()
	if OS.get_cmdline_user_args().has("--failure-paths"):
		_test_invalid_saves()
		_test_unreadable_profile_is_never_replaced()
	_cleanup()
	_check(not SD.enabled and SD.save_path == _original_path,
		"Persistence checks restore the disabled real-save boundary")
	var playback: WeakRef = weakref(AM._active_music_player.get_stream_playback())
	AM.shutdown()
	var deadline: int = Time.get_ticks_msec() + 3000
	while not _playback_released(playback) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(_playback_released(playback), "Shutdown releases the map's MP3 playback before exiting")
	print("Save persistence: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _playback_released(playback: WeakRef) -> bool:
	return playback.get_ref() == null


func _test_v10_migration() -> void:
	var path: String = _fixture()
	var legacy: Dictionary = _progress(10)
	legacy.player.question_progress = {"english_basics.apple": {"shown_count": 5, "correct_count": 3, "last_checked_at": 123}}
	legacy.player.topic_last_practiced_at = {"english_basics": 123}
	_write(path, legacy)
	_write(path + ".bak", legacy)
	var original: String = FileAccess.get_file_as_string(path)
	PD._restore_saved_state()
	var expected: StateFixture = StateFixture.new()
	expected.restore(legacy)
	_check(PD.serialize() == expected.serialize() and PD.player.money == 424242
		and PD.player.equipment_slot("hand").item_id == "rootbreaker"
		and PD.player.skill_slot("attack").skill.id == "mage_fireball"
		and PD.player.skill_slot("basic_attack").skill.id == "mage_spark_bolt"
		and PD.campaign.level_ratings["forest_nouns"] == Constants.LevelState.GOLD
		and PD.campaign.last_level_id == "forest_math" and PD.campaign.encountered_enemy_ids.size() == 1,
		"V10 migrates money, ratings, gear, skills, ordinary attack, location and codex without resetting")
	_check(PD.player.skill_slot("tactic").skill == null
		and PD.player.question_progress["english_basics.apple"].correct_count == 3
		and PD.player.topic_last_practiced_at == {"english_basics": 123},
		"V10 retains the empty pet slot, existing answer history and practice timestamps")
	_check(SaveMigration.is_current_save(SD.read_progress_file(path)), "Migration immediately writes the current save format")
	_check(FileAccess.get_file_as_string(path + ".bak") == original,
		"Migration retains the exact pre-migration V10 file as a backup")
	_check(not FileAccess.file_exists(path + ".tmp"), "Successful migration leaves no temporary file")
	_check_audio()
	var current: Dictionary = PD.serialize()
	var migrated_file: String = FileAccess.get_file_as_string(path)
	PD._restore_saved_state()
	_check(PD.serialize() == current and FileAccess.get_file_as_string(path) == migrated_file
		and FileAccess.get_file_as_string(path + ".bak") == original,
		"The next launch reads the current format without repeating migration or replacing its source backup")


func _test_removed_content_migration() -> void:
	var path: String = _fixture()
	var legacy: Dictionary = _progress(10)
	legacy.player.money = 1717
	legacy.campaign.owned_item_ids.append("sword")
	legacy.campaign.unlocked_item_ids.append("farmer_hat")
	legacy.campaign.owned_skill_ids.append_array(["mage_magic_bolt", "warrior_battle_cry"])
	legacy.campaign.unlocked_skill_ids.append("common_hint")
	legacy.campaign.encountered_enemy_ids.append("numbers_ruler")
	legacy.player.equipment_slots = [{"slot_id": "hand", "item_id": "sword"}, {"slot_id": "head", "item_id": ""}]
	legacy.player.skill_slots = [{"slot_id": "basic_attack", "skill_id": "mage_magic_bolt"},
		{"slot_id": "attack", "skill_id": "mage_fireball"}, {"slot_id": "tactic", "skill_id": "warrior_battle_cry"},
		{"slot_id": "support", "skill_id": ""}, {"slot_id": "ultimate", "skill_id": "mage_meteor_shower"}]
	legacy.player.question_progress = {"apple": {"shown_count": 5, "correct_count": 3, "last_checked_at": 123}}
	legacy.player.topic_last_practiced_at = {"food": 123}
	_write(path, legacy)
	var original: String = FileAccess.get_file_as_string(path)
	PD._restore_saved_state()
	_check(PD.player.equipment_slot("hand").item_id.is_empty() and PD.player.equipment_slot("head").item_id.is_empty()
		and PD.player.skill_slot("basic_attack").skill == null and PD.player.skill_slot("tactic").skill == null
		and PD.player.skill_slot("support").skill == null and PD.player.skill_slot("ultimate").skill == null
		and PD.player.skill_slot("attack").skill.id == "mage_fireball",
		"V10 cleanup empties obsolete gear and skill assignments without replacing them or disturbing current cards")
	_check(PD.campaign.owned_item_ids.has("rootbreaker") and not PD.campaign.owned_item_ids.has("sword")
		and not PD.campaign.unlocked_item_ids.has("farmer_hat") and not PD.campaign.owned_skill_ids.has("mage_magic_bolt")
		and not PD.campaign.owned_skill_ids.has("warrior_battle_cry") and not PD.campaign.unlocked_skill_ids.has("common_hint")
		and not PD.campaign.encountered_enemy_ids.has("numbers_ruler"),
		"No removed resource survives in restored ownership, unlocks or encountered enemies")
	_check(PD.player.money == 1717 and PD.campaign.level_ratings["forest_nouns"] == Constants.LevelState.GOLD
		and PD.campaign.last_level_id == "forest_math"
		and PD.player.question_progress["apple"].shown_count == 5
		and PD.player.question_progress["apple"].correct_count == 3
		and PD.player.question_progress["apple"].last_checked_at == 123
		and PD.player.question_progress["apple"].correct_streak == 0
		and PD.player.topic_last_practiced_at == {"food": 123},
		"Content deletion neither refunds purchases nor resets money, progress or learning history")
	var current: Dictionary = PD.serialize()
	_check(SD.read_progress_file(path) == JSON.parse_string(JSON.stringify(current))
		and FileAccess.get_file_as_string(path + ".bak") == original,
		"The cleaned primary is written immediately while the exact V10 source remains its backup")
	PD._restore_saved_state()
	_check(PD.serialize() == current and FileAccess.get_file_as_string(path + ".bak") == original,
		"A second launch does not resurrect removed content or replace the migration backup")


func _test_library_reward_migration() -> void:
	var path: String = _fixture()
	var legacy: Dictionary = _progress(12)
	var item_id: String = "library_crown"
	var skill_id: String = "library_paladin_attack"
	var pet_id: String = "library_owl"
	var refund: int = DR.item_by_id(item_id).price + DR.skill_by_id(skill_id).price
	legacy.campaign.owned_item_ids.append_array([item_id, item_id])
	legacy.campaign.unlocked_item_ids.append(item_id)
	legacy.campaign.owned_skill_ids.append(skill_id)
	legacy.campaign.unlocked_skill_ids.append_array([skill_id, pet_id])
	legacy.player.equipment_slots = [{"slot_id": "head", "item_id": item_id}, {"slot_id": "hand", "item_id": "rootbreaker"}]
	legacy.player.skill_slots = [{"slot_id": "basic_attack", "skill_id": skill_id}, {"slot_id": "attack", "skill_id": "mage_fireball"}]
	legacy.player.equipment_experience = {item_id: 7}
	legacy.player.skill_experience = {skill_id: 25}
	var other_course: Dictionary = {"player": legacy.player.duplicate(true), "campaign": legacy.campaign.duplicate(true)}
	other_course.player.money = 317
	other_course.campaign.owned_skill_ids.append(pet_id)
	other_course.player.skill_slots.append({"slot_id": "tactic", "skill_id": pet_id})
	other_course.campaign.time_library = {"difficulty": 7, "level_ratings": {"time_library_hall_1": Constants.LevelState.COMPLETED}}
	legacy.language_profiles = {"ka": other_course}
	_write(path, legacy)
	var original: String = FileAccess.get_file_as_string(path)
	PD._restore_saved_state()
	var migrated: Dictionary = SD.read_progress_file(path)
	_check(SaveMigration.is_current_save(migrated) and FileAccess.get_file_as_string(path + ".bak") == original,
		"V12 is rewritten as V13 and the original file remains available as a backup")
	_check(not PD.campaign.owned_item_ids.has(item_id) and not PD.campaign.is_content_unlocked(DR.item_by_id(item_id))
		and not PD.campaign.owned_skill_ids.has(skill_id) and not PD.campaign.is_content_unlocked(DR.skill_by_id(skill_id))
		and not PD.campaign.is_content_unlocked(DR.skill_by_id(pet_id))
		and PD.player.equipment_slot("head").item_id.is_empty() and not PD.player.is_skill_equipped(skill_id)
		and not PD.player.equipment_experience.has(item_id) and not PD.player.skill_experience.has(skill_id),
		"V13 closes previously unlocked Library rewards and removes their purchases, assignments and experience")
	_check(PD.player.money == legacy.player.money + refund and PD.player.equipment_slot("hand").item_id == "rootbreaker"
		and PD.player.skill_slot("attack").skill.id == "mage_fireball"
		and PD.campaign.level_ratings["forest_nouns"] == Constants.LevelState.GOLD,
		"V13 refunds the purchased Library gear and skill once, excluding the unbought pet and other purchases")
	var archived: Dictionary = migrated.language_profiles.ka
	_check(archived.player.money == 317 + refund + DR.skill_by_id(pet_id).price and archived.campaign.time_library.difficulty == 7
		and archived.campaign.time_library.level_ratings.time_library_hall_1 == Constants.LevelState.COMPLETED,
		"V13 refunds the purchased pet to the inactive course's wallet and keeps its cleared halls and difficulty")
	_check(not item_id in archived.campaign.owned_item_ids and not pet_id in archived.campaign.unlocked_skill_ids
		and not pet_id in archived.campaign.owned_skill_ids
		and SaveUtils.slot_assignments(archived.player.equipment_slots, "item_id").get("head") == ""
		and SaveUtils.slot_assignments(archived.player.skill_slots, "skill_id").get("basic_attack") == ""
		and SaveUtils.slot_assignments(archived.player.skill_slots, "skill_id").get("tactic") == ""
		and archived.player.equipment_experience.is_empty() and archived.player.skill_experience.is_empty(),
		"V13 also resets Library rewards and their assignments and experience in the inactive course")
	var current_file: String = FileAccess.get_file_as_string(path)
	PD._restore_saved_state()
	_check(FileAccess.get_file_as_string(path) == current_file and PD.player.money == legacy.player.money + refund,
		"Reloading V13 leaves the refunded wallet intact without paying again")


func _test_backup_boundary() -> void:
	var path: String = _fixture()
	var legacy: Dictionary = _progress(10)
	_write(path + ".bak", legacy)
	var original_backup: String = FileAccess.get_file_as_string(path + ".bak")
	PD._restore_saved_state()
	_check(PD.player.money == 424242 and PD.player.skill_slot("attack").skill.id == "mage_fireball"
		and SaveMigration.is_current_save(SD.read_progress_file(path))
		and FileAccess.get_file_as_string(path + ".bak") == original_backup,
		"A legacy backup recovers and migrates a missing primary without losing its original file")
	path = _fixture()
	var current: Dictionary = _progress(SaveMigration.SAVE_VERSION)
	_write(path + ".bak", current)
	PD._restore_saved_state()
	_check(PD.serialize() == current, "A compatible backup still recovers a missing primary")
	path = _fixture()
	legacy.player.money = 1717
	_write(path, legacy)
	_write(path + ".bak", current)
	PD._restore_saved_state()
	_check(PD.player.money == 1717 and SaveMigration.is_current_save(SD.read_progress_file(path))
		and SD.read_progress_file(path + ".bak").player.money == 1717,
		"A readable legacy primary takes priority over the backup and migrates without a reset")


func _test_periodic_archives() -> void:
	var path: String = _fixture()
	var saved: Dictionary = _progress(SaveMigration.SAVE_VERSION)
	_check(SD.save_data(saved) == OK, "Write a progressed profile")
	saved.player.money = 500
	_check(SD.save_data(saved) == OK, "Write more progress and create the first checkpoint")
	var paths: Array[String] = SD.backup_paths()
	_check(paths.size() == 1 and SD.read_progress_file(paths[0]).player.money == 424242,
		"The first checkpoint archives the original progressed save")
	saved.player.money = 600
	_check(SD.save_data(saved) == OK and SD.backup_paths() == paths,
		"Frequent writes use the rolling backup between archived checkpoints")
	SD._checkpoint_at -= SD.BACKUP_INTERVAL_MS
	saved.player.money = 700
	_check(SD.save_data(saved) == OK and SD.backup_paths().size() == 2,
		"The next save after the checkpoint interval adds a second file")
	if SD.backup_paths().size() == 2:
		_check(SD.read_progress_file(SD.backup_paths()[0]).player.money == 600
			and SD.read_progress_file(paths[0]).player.money == 424242,
			"Both old checkpoints remain readable, newest first")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	PD._restore_saved_state()
	_check(PD.player.money == 600, "Startup recovers the newest archive when the main and rolling copies are gone")


func _test_map_after_migration() -> void:
	var path: String = _fixture()
	_write(path, _progress(10))
	_write(path + ".bak", _progress(10))
	PD._restore_saved_state()
	var map: BaseLevel = load(Constants.WORLD_MAP.scene_path).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await get_tree().process_frame
	await get_tree().process_frame
	var status: PandaStatus = map.map_ui.panda_status
	_check(status.money_value.text == "424242"
		and not status.has_node("WalletPanel/Wallet/Stars"),
		"The actual map renders the migrated wallet without an accumulated-star counter")
	var unlocked: int = 0
	for level: CampaignLevelData in DR.campaign_template().all_levels():
		unlocked += int(PD.campaign.is_level_unlocked(level.id))
	_check(unlocked == 2 and PD.campaign.is_level_unlocked(DR.campaign_template().zones[0].levels[1].id)
		and PD.campaign.level_ratings["forest_nouns"] == Constants.LevelState.GOLD,
		"The migrated first-level result still opens the next lesson")
	_check(not map.map_ui.save_error_plate.visible and not map.dialog_manager.is_open,
		"Migration opens the normal map, without a save error or reset modal")
	if not _output.is_empty():
		RenderingServer.force_draw(false)
		_check(get_viewport().get_texture().get_image().save_png(_output.path_join("map-after-migration.png")) == OK,
			"Capture the real map after migrating a legacy fixture")
	map.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _test_new_install() -> void:
	_fixture()
	PD._restore_saved_state()
	_check_fresh("First install without either save file")


func _test_current_profile() -> void:
	var path: String = _fixture()
	var current: Dictionary = _progress(SaveMigration.SAVE_VERSION)
	_write(path, current)
	_write(path + ".bak", _progress(10))
	var primary_before: String = FileAccess.get_file_as_string(path)
	var backup_before: String = FileAccess.get_file_as_string(path + ".bak")
	PD._restore_saved_state()
	_check(PD.serialize() == current, "A current primary retains money, ratings, purchases, slots, attack, codex and location")
	_check(FileAccess.get_file_as_string(path) == primary_before
		and FileAccess.get_file_as_string(path + ".bak") == backup_before,
		"Loading an existing current-format save does not overwrite either save file")
	_check_audio()
	current.campaign.owned_skill_ids.append_array(["district_yard_pigeon", "summoner_first_helper"])
	current.campaign.unlocked_skill_ids.append_array(["district_yard_pigeon", "computer_claude", "summoner_first_helper"])
	current.campaign.owned_skill_ids.append_array(["mage_lightning", "mage_meteor_shower", "warrior_root_tap"])
	current.campaign.unlocked_skill_ids.append_array(["mage_lightning", "common_shield", "mage_meteor_shower", "warrior_root_tap"])
	current.campaign.owned_item_ids.append_array(["grove_call", "lava_ember_lantern"])
	current.campaign.unlocked_item_ids.append_array(["grove_call", "space_orbital_beacon", "lava_ember_lantern", "lab_field_analyzer"])
	for slot: Dictionary in current.player.equipment_slots:
		if slot.slot_id == "hand":
			slot.item_id = "grove_call"
	for slot: Dictionary in current.player.skill_slots:
		if slot.slot_id == "tactic":
			slot.skill_id = "district_yard_pigeon"
		elif slot.slot_id == "attack":
			slot.skill_id = "mage_lightning"
		elif slot.slot_id == "ultimate":
			slot.skill_id = "mage_meteor_shower"
		elif slot.slot_id == "basic_attack":
			slot.skill_id = "warrior_root_tap"
	_write(path, current)
	var retired_source: String = FileAccess.get_file_as_string(path)
	PD._restore_saved_state()
	_check(not PD.campaign.owned_skill_ids.has("district_yard_pigeon")
		and not PD.campaign.unlocked_skill_ids.has("district_yard_pigeon")
		and not PD.campaign.unlocked_skill_ids.has("computer_claude") and PD.player.skill_slot("tactic").skill == null
		and not PD.campaign.owned_skill_ids.has("mage_lightning") and not PD.campaign.unlocked_skill_ids.has("common_shield")
		and not PD.campaign.owned_skill_ids.has("mage_meteor_shower") and not PD.campaign.owned_skill_ids.has("warrior_root_tap")
		and PD.player.skill_slot("attack").skill == null and PD.player.skill_slot("ultimate").skill == null
		and PD.player.skill_slot("basic_attack").skill == null
		and PD.campaign.owned_skill_ids.has("summoner_first_helper") and PD.player.money == current.player.money,
		"Current-format startup removes obsolete pets, ordinary attacks, skills and ultimates, including unlock-only entries, without losing current pets or money")
	_check(PD.campaign.owned_item_ids == ["rootbreaker"] and PD.player.equipment_slot("hand").item_id.is_empty()
		and not PD.campaign.unlocked_item_ids.has("grove_call") and not PD.campaign.unlocked_item_ids.has("space_orbital_beacon")
		and not PD.campaign.unlocked_item_ids.has("lava_ember_lantern") and not PD.campaign.unlocked_item_ids.has("lab_field_analyzer"),
		"Current-format startup removes obsolete owned, unlocked and equipped items without removing the current purchase")
	var cleaned: String = FileAccess.get_file_as_string(path)
	_check(SD.read_progress_file(path) == JSON.parse_string(JSON.stringify(PD.serialize()))
		and FileAccess.get_file_as_string(path + ".bak") == retired_source and not FileAccess.file_exists(path + ".tmp"),
		"Current-format reconciliation immediately persists the clean profile and keeps the original as its backup")
	PD._restore_saved_state()
	_check(FileAccess.get_file_as_string(path) == cleaned and FileAccess.get_file_as_string(path + ".bak") == retired_source,
		"The next startup neither resurrects retired pets nor rewrites the reconciliation backup")


func _test_reassigned_skill_rewards() -> void:
	var path: String = _fixture()
	var profile: StateFixture = StateFixture.new()
	profile.restore(_progress(SaveMigration.SAVE_VERSION))
	profile.campaign.owned_skill_ids.erase("mage_spark_bolt")
	profile.campaign.unlocked_skill_ids.erase("mage_spark_bolt")
	profile.player.skill_slot("basic_attack").skill = DR.skill_by_id("warrior_strike")
	profile.campaign.owned_skill_ids.append_array(["warrior_armor_piercing_strike", "mage_collapse"])
	profile.campaign.unlocked_skill_ids.append_array(["warrior_armor_piercing_strike", "mage_collapse", "mage_starfall"])
	profile.player.skill_slot("attack").skill = DR.skill_by_id("warrior_armor_piercing_strike")
	profile.player.skill_slot("ultimate").skill = DR.skill_by_id("mage_collapse")
	var question: QuestionProgress = QuestionProgress.new()
	question.restore({"shown_count": 5, "correct_count": 3, "last_checked_at": 123})
	profile.player.question_progress["forest_nouns.apple"] = question
	profile.player.topic_last_practiced_at = {"forest_nouns": 123}
	_write(path, profile.serialize())
	PD._restore_saved_state()
	_check(PD.campaign.owned_skill_ids.has("warrior_armor_piercing_strike")
		and PD.campaign.owned_skill_ids.has("mage_collapse")
		and PD.player.skill_slot("attack").skill.id == "warrior_armor_piercing_strike"
		and PD.player.skill_slot("ultimate").skill.id == "mage_collapse"
		and PD.campaign.level_ratings["space_nouns"] == Constants.LevelState.UNLOCKED
		and PD.campaign.level_ratings["ocean_boss"] == Constants.LevelState.UNLOCKED,
		"Existing active skills keep purchases and compatible assignments without requiring gold again")
	_check(PD.campaign.is_content_unlocked(DR.skill_by_id("mage_starfall"))
		and not PD.campaign.owned_skill_ids.has("mage_starfall")
		and PD.campaign.level_ratings["necropolis_nouns"] == Constants.LevelState.UNLOCKED,
		"An already unlocked but unbought skill remains available after moving to another zone")
	_check(not PD.campaign.is_content_unlocked(DR.skill_by_id("mage_spark_bolt"))
		and not PD.campaign.owned_skill_ids.has("mage_spark_bolt")
		and PD.player.money == 424242 and PD.player.equipment_slot("hand").item_id == "rootbreaker"
		and PD.campaign.level_ratings["forest_nouns"] == Constants.LevelState.GOLD
		and PD.player.serialize().question_progress == profile.player.serialize().question_progress
		and PD.player.topic_last_practiced_at == profile.player.topic_last_practiced_at,
		"Gold opens only its own reward; unrelated paid cards, equipment and learning history stay intact")


func _test_disabled_saves() -> void:
	var path: String = _fixture()
	_write(path, _progress(10))
	_write(path + ".bak", _progress(10))
	var primary_before: String = FileAccess.get_file_as_string(path)
	var backup_before: String = FileAccess.get_file_as_string(path + ".bak")
	SD.enabled = false
	PD._restore_saved_state()
	_check(FileAccess.get_file_as_string(path) == primary_before
		and FileAccess.get_file_as_string(path + ".bak") == backup_before,
		"A disabled save boundary never reads, migrates or replaces legacy files")
	_fixture()
	SD.enabled = false
	PD._restore_saved_state()
	_check(not FileAccess.file_exists(SD.save_path) and not FileAccess.file_exists(SD.save_path + ".bak"),
		"Test-profile startup does not create new save files")


func _test_invalid_saves() -> void:
	var obsolete: Dictionary = _progress(SaveMigration.SAVE_VERSION)
	obsolete.version = 9
	var invalid: Array[String] = ["{\n\"version\": 10,\n\"player\":", "[]", "{}", "{\"version\":10}",
		"{\"version\":10,\"player\":[],\"campaign\":{}}", JSON.stringify(obsolete), " ".repeat(SD.MAX_SAVE_BYTES + 1)]
	for text: String in invalid:
		var path: String = _fixture()
		_write(path + ".bak", _progress(SaveMigration.SAVE_VERSION))
		var backup: String = FileAccess.get_file_as_string(path + ".bak")
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		_check(file != null, "An invalid save uses only its isolated primary fixture")
		if file == null:
			continue
		file.store_string(text)
		file.close()
		var loaded: Dictionary = SD.load_data()
		_check(SaveMigration.is_current_save(loaded) and loaded.player.money == 424242
			and loaded.campaign.owned_item_ids.has("rootbreaker"),
			"Invalid JSON, sections, versions and oversized files recover the compatible backup")
		_check(FileAccess.get_file_as_string(path) == text and FileAccess.get_file_as_string(path + ".bak") == backup,
			"Rejecting an invalid primary does not rewrite either save file")


func _test_unreadable_profile_is_never_replaced() -> void:
	var path: String = _fixture()
	_write(path, _progress(8))
	_write(path + ".bak", _progress(9))
	var primary: String = FileAccess.get_file_as_string(path)
	var backup: String = FileAccess.get_file_as_string(path + ".bak")
	PD._restore_saved_state()
	_check(SD.is_write_blocked() and SD.save_data(PD.serialize()) == ERR_FILE_CORRUPT
		and FileAccess.get_file_as_string(path) == primary
		and FileAccess.get_file_as_string(path + ".bak") == backup,
		"An unrecognized save blocks new game writes and leaves both files intact")
	_check(SD.import_progress(_progress(SaveMigration.SAVE_VERSION)) == OK
		and not SD.is_write_blocked(), "A confirmed import can resume writes")
	var preserved: Array[String] = []
	for archived: String in SD._archive_paths():
		preserved.append(FileAccess.get_file_as_string(archived))
	_check(preserved.has(primary) and preserved.has(backup),
		"Confirmed recovery leaves exact copies of both original files in the archive")


func _fixture() -> String:
	SD.enabled = false
	var directory: String = ProjectSettings.globalize_path("res://temp/ui-review/save-reset-fixtures")
	DirAccess.make_dir_recursive_absolute(directory)
	var path: String = directory.path_join("save_reset_test_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	_check(not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"),
		"Each persistence case selects a new isolated fixture before enabling writes")
	_fixtures.append(path)
	SD.save_path = path
	SD.enabled = true
	return path


func _progress(version: int) -> Dictionary:
	var profile: StateFixture = StateFixture.new()
	profile.player.money = 424242
	profile.campaign.level_ratings["forest_nouns"] = Constants.LevelState.GOLD
	profile.campaign.owned_item_ids.append("rootbreaker")
	profile.player.equipment_slot("hand").item_id = "rootbreaker"
	profile.campaign.owned_skill_ids.append_array(["mage_fireball", "mage_spark_bolt"])
	profile.player.skill_slot("attack").skill = DR.skill_by_id("mage_fireball")
	profile.player.skill_slot("basic_attack").skill = DR.skill_by_id("mage_spark_bolt")
	profile.campaign.last_level_id = "forest_math"
	profile.campaign.visited_zone_ids = ["forest"]
	profile.campaign.encountered_enemy_ids.append(DR.enemy_ids()[0])
	profile.campaign.unlock_reward(DR.item_by_id("rootbreaker"))
	var data: Dictionary = profile.serialize()
	data.version = version
	if version == 10:
		data.campaign.level_ratings = {"forest_nouns": 3}
	return data


func _write(path: String, data: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "An isolated save fixture can be opened")
	if file == null:
		return
	file.store_string(JSON.stringify(data))
	file.close()


func _check_fresh(description: String) -> void:
	var fresh: StateFixture = StateFixture.new()
	_check(PD.serialize() == fresh.serialize(), description + " starts with fresh player and campaign state")
	# Compare disk JSON with JSON: parsed numbers/empty arrays have different
	# Variant types from the typed runtime profile, even when the values match.
	var expected_json: Dictionary = JSON.parse_string(JSON.stringify(fresh.serialize()))
	_check(SD.read_progress_file(SD.save_path) == expected_json
		and not FileAccess.file_exists(SD.save_path + ".bak"),
		description + " creates the first save with no previous file to back up")
	_check(not FileAccess.file_exists(SD.save_path + ".tmp"), "Creating fresh state leaves no temporary save behind")


func _check_audio() -> void:
	_check(is_equal_approx(SD.music_volume, 0.35) and is_equal_approx(SD.sfx_volume, 0.65),
		"Progress migration does not change the separate audio settings")


func _cleanup() -> void:
	SD.enabled = false
	SD.save_path = _original_path
	PD.restore(_original_profile)
	SD.music_volume = _original_music
	SD.sfx_volume = _original_sfx
	for path: String in _fixtures:
		for suffix: String in ["", ".bak", ".bak.copy", ".tmp"]:
			if FileAccess.file_exists(path + suffix):
				_check(DirAccess.remove_absolute(path + suffix) == OK, "Only the explicitly selected fixture is removed")
		var directory: String = path.get_base_dir().path_join(SD.BACKUP_DIRECTORY)
		if DirAccess.dir_exists_absolute(directory):
			for file: String in DirAccess.get_files_at(directory):
				if file.begins_with(path.get_file() + "_"):
					_check(DirAccess.remove_absolute(directory.path_join(file)) == OK, "Only this fixture's archive is removed")


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + description)
