extends Node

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
	_check(SaveMigration.SAVE_VERSION == 8, "All supported save formats converge on V8")
	SD.music_volume = 0.35
	SD.sfx_volume = 0.65
	_test_v5_migration()
	await _test_map_after_migration()
	_test_backup_boundary()
	_test_new_install()
	_test_current_profile()
	_test_disabled_saves()
	if OS.get_cmdline_user_args().has("--failure-paths"):
		_test_invalid_saves()
	_cleanup()
	_check(not SD.enabled and SD.save_path == _original_path,
		"Persistence checks restore the disabled real-save boundary")
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Save reset: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_v5_migration() -> void:
	var path: String = _fixture()
	var legacy: Dictionary = _progress(5)
	_write(path, legacy)
	_write(path + ".bak", legacy)
	var original: String = FileAccess.get_file_as_string(path)
	PD._restore_saved_state()
	var expected: StateFixture = StateFixture.new()
	expected.restore(legacy)
	_check(PD.serialize() == expected.serialize() and PD.player.money == 424242
		and PD.player.equipment_slot("hand").item_id == "sword"
		and PD.player.skill_slot("attack").skill.id == "lightning"
		and PD.player.skill_slot("basic_attack").skill.id == "magic_projectile"
		and PD.campaign.level_ratings["forest_nouns"] == 3
		and PD.campaign.last_level_id == "forest_math" and PD.campaign.encountered_enemy_ids.size() == 1,
		"V5 migrates money, ratings, gear, skills, ordinary attack, location and codex without resetting")
	_check(SaveMigration.is_current_save(SD.read_progress_file(path)), "Migration immediately writes V8")
	_check(FileAccess.get_file_as_string(path + ".bak") == original,
		"Migration retains the exact pre-migration V5 file as a backup")
	_check(not FileAccess.file_exists(path + ".tmp"), "Successful migration leaves no temporary file")
	_check_audio()
	var current: Dictionary = PD.serialize()
	var migrated_file: String = FileAccess.get_file_as_string(path)
	PD._restore_saved_state()
	_check(PD.serialize() == current and FileAccess.get_file_as_string(path) == migrated_file
		and FileAccess.get_file_as_string(path + ".bak") == original,
		"The next launch reads V8 without repeating migration or replacing its source backup")


func _test_backup_boundary() -> void:
	var path: String = _fixture()
	var legacy: Dictionary = _progress(5)
	_write(path + ".bak", legacy)
	var original_backup: String = FileAccess.get_file_as_string(path + ".bak")
	PD._restore_saved_state()
	_check(PD.player.money == 424242 and PD.player.skill_slot("attack").skill.id == "lightning"
		and SaveMigration.is_current_save(SD.read_progress_file(path))
		and FileAccess.get_file_as_string(path + ".bak") == original_backup,
		"A legacy backup recovers and migrates a missing primary without losing its original file")
	path = _fixture()
	var current: Dictionary = _progress(SaveMigration.SAVE_VERSION)
	_write(path + ".bak", current)
	PD._restore_saved_state()
	_check(PD.serialize() == current, "A compatible V8 backup still recovers a missing primary")
	path = _fixture()
	legacy.coins = 1717
	_write(path, legacy)
	_write(path + ".bak", current)
	PD._restore_saved_state()
	_check(PD.player.money == 1717 and SaveMigration.is_current_save(SD.read_progress_file(path))
		and SD.read_progress_file(path + ".bak").coins == 1717,
		"A readable legacy primary takes priority over the backup and migrates without a reset")


func _test_map_after_migration() -> void:
	var path: String = _fixture()
	_write(path, _progress(5))
	_write(path + ".bak", _progress(5))
	PD._restore_saved_state()
	var map: BaseLevel = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await get_tree().process_frame
	await get_tree().process_frame
	var status: PandaStatus = map.map_ui.panda_status
	_check(status.money_value.text == "424242"
		and not status.has_node("WalletPanel/Wallet/Stars"),
		"The actual map renders the migrated wallet without an accumulated-star counter")
	var unlocked: int = 0
	for level: CampaignLevelData in DR.campaign.all_levels():
		unlocked += int(PD.campaign.is_level_unlocked(level.id))
	_check(unlocked == 2 and PD.campaign.is_level_unlocked(DR.campaign.zones[0].levels[1].id)
		and PD.campaign.level_ratings["forest_nouns"] == 3,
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
	_write(path + ".bak", _progress(5))
	var primary_before: String = FileAccess.get_file_as_string(path)
	var backup_before: String = FileAccess.get_file_as_string(path + ".bak")
	PD._restore_saved_state()
	_check(PD.serialize() == current, "A V8 primary retains money, ratings, purchases, slots, attack, codex and location")
	_check(FileAccess.get_file_as_string(path) == primary_before
		and FileAccess.get_file_as_string(path + ".bak") == backup_before,
		"Loading an existing V8 save does not overwrite either save file")
	_check_audio()


func _test_disabled_saves() -> void:
	var path: String = _fixture()
	_write(path, _progress(5))
	_write(path + ".bak", _progress(5))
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
	var invalid: Array[String] = ["{\n\"version\": 7,\n\"player\":", "[]", "{}", "{\"version\":8}",
		"{\"version\":7,\"player\":[],\"campaign\":{}}", " ".repeat(SD.MAX_SAVE_BYTES + 1)]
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
			and loaded.campaign.owned_item_ids.has("sword"),
			"Invalid JSON, sections, versions and oversized files recover the compatible backup")
		_check(FileAccess.get_file_as_string(path) == text and FileAccess.get_file_as_string(path + ".bak") == backup,
			"Rejecting an invalid primary does not rewrite either save file")


func _fixture() -> String:
	SD.enabled = false
	var path: String = "user://save_reset_test_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	_check(not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"),
		"Each persistence case selects a new isolated fixture before enabling writes")
	_fixtures.append(path)
	SD.save_path = path
	SD.enabled = true
	return path


func _progress(version: int) -> Dictionary:
	var profile: StateFixture = StateFixture.new()
	profile.player.money = 424242
	profile.campaign.level_ratings["forest_nouns"] = 3
	profile.campaign.owned_item_ids.append("sword")
	profile.player.equipment_slot("hand").item_id = "sword"
	profile.campaign.owned_skill_ids.append("lightning")
	profile.player.skill_slot("attack").skill = DR.skills["lightning"]
	profile.player.skill_slot("basic_attack").skill = DR.skills["magic_projectile"]
	profile.campaign.last_level_id = "forest_math"
	profile.campaign.visited_zone_ids = ["forest"]
	profile.campaign.encountered_enemy_ids.append(DR.enemies.keys()[0])
	profile.campaign.refresh_unlocks(DR.items, DR.skills)
	if version == 5:
		return {"version": version, "coins": profile.player.money,
			"stars": {"meadow": 3}, "owned_cosmetics": ["sword"],
			"equipped_cosmetics": {"1": "sword"}, "owned_skills": ["lightning"],
			"skill_slots": ["lightning", "heal", "meteor"], "ordinary_attack": "magic_projectile",
			"last_zone": "forest", "last_level": "forest_math",
			"encountered_enemies": {DR.enemies.keys()[0]: 1}}
	var data: Dictionary = profile.serialize()
	data.version = version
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
	for suffix: String in ["", ".bak"]:
		_check(SD.read_progress_file(SD.save_path + suffix) == expected_json,
			description + " immediately creates both files with fresh V8 state")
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
		for suffix: String in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(path + suffix):
				_check(DirAccess.remove_absolute(path + suffix) == OK, "Only the explicitly selected fixture is removed")


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + description)
