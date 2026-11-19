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
	_original_profile = PD.profile.serialize()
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
	_check(ProfileUtils.SAVE_VERSION == 5 and ProfileUtils.MIN_SAVE_VERSION == 5,
		"The pre-release reset has an explicit V5 compatibility boundary")
	SD.music_volume = 0.35
	SD.sfx_volume = 0.65
	_test_old_profiles()
	await _test_map_after_reset()
	_test_backup_boundary()
	_test_new_install()
	_test_current_profile()
	_test_disabled_saves()
	_cleanup()
	_check(not SD.enabled and SD.save_path == _original_path,
		"Persistence checks restore the disabled real-save boundary")
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Save reset: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_old_profiles() -> void:
	for version: int in range(1, ProfileUtils.MIN_SAVE_VERSION):
		var path: String = _fixture()
		_write(path, _progress(version))
		_write(path + ".bak", _progress(version))
		PD._restore_profile()
		_check_fresh("V%d primary and backup" % version)
		_check_audio()
		# The second launch must load V5, not repeatedly reset the profile.
		var current: Dictionary = _progress(ProfileUtils.SAVE_VERSION)
		_check(SD.save_data(current) == OK, "New progress can be saved after the one-time reset")
		PD._restore_profile()
		_check(PD.profile.serialize() == current, "The next launch retains all new V5 progress")


func _test_backup_boundary() -> void:
	var path: String = _fixture()
	_write(path + ".bak", _progress(4))
	PD._restore_profile()
	_check_fresh("Missing primary and an old V4 backup")
	path = _fixture()
	var current: Dictionary = _progress(ProfileUtils.SAVE_VERSION)
	_write(path + ".bak", current)
	PD._restore_profile()
	_check(PD.profile.serialize() == current, "A compatible V5 backup still recovers a missing primary")
	path = _fixture()
	_write(path, _progress(4))
	_write(path + ".bak", current)
	PD._restore_profile()
	_check(PD.profile.serialize() == current, "A compatible backup takes priority over discarded legacy data")


func _test_map_after_reset() -> void:
	var path: String = _fixture()
	_write(path, _progress(4))
	_write(path + ".bak", _progress(4))
	PD._restore_profile()
	var map: BaseLevel = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await get_tree().process_frame
	await get_tree().process_frame
	var status: PandaStatus = map.map_ui.panda_status
	_check(status.coins_value.text == str(DR.player.starting_coins)
		and not status.has_node("WalletPanel/Wallet/Stars"),
		"The actual map wallet renders fresh coins without an accumulated-star counter")
	var unlocked: int = 0
	for level: CampaignLevelData in DR.campaign.all_levels():
		unlocked += int(PD.profile.is_level_unlocked(level.id, DR.campaign))
	_check(unlocked == 1 and PD.profile.is_level_unlocked(DR.campaign.zones[0].levels[0].id, DR.campaign),
		"Only the first lesson is playable after dropping the old profile")
	_check(not map.map_ui.save_error_plate.visible and not map.dialog_manager.is_open,
		"The deliberate reset opens the normal map, without a save error or modal")
	if not _output.is_empty():
		RenderingServer.force_draw(false)
		_check(get_viewport().get_texture().get_image().save_png(_output.path_join("fresh-map-after-v4-reset.png")) == OK,
			"Capture the real map after loading and replacing a V4 fixture")
	map.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _test_new_install() -> void:
	_fixture()
	PD._restore_profile()
	_check_fresh("First install without either save file")


func _test_current_profile() -> void:
	var path: String = _fixture()
	var current: Dictionary = _progress(ProfileUtils.SAVE_VERSION)
	_write(path, current)
	_write(path + ".bak", _progress(4))
	var primary_before: String = FileAccess.get_file_as_string(path)
	var backup_before: String = FileAccess.get_file_as_string(path + ".bak")
	PD._restore_profile()
	_check(PD.profile.serialize() == current, "A V5 primary retains coins, stars, purchases, slots, attack, codex and location")
	_check(FileAccess.get_file_as_string(path) == primary_before
		and FileAccess.get_file_as_string(path + ".bak") == backup_before,
		"Loading an existing V5 profile does not overwrite either save file")
	_check_audio()


func _test_disabled_saves() -> void:
	var path: String = _fixture()
	_write(path, _progress(4))
	_write(path + ".bak", _progress(4))
	var primary_before: String = FileAccess.get_file_as_string(path)
	var backup_before: String = FileAccess.get_file_as_string(path + ".bak")
	SD.enabled = false
	PD._restore_profile()
	_check(FileAccess.get_file_as_string(path) == primary_before
		and FileAccess.get_file_as_string(path + ".bak") == backup_before,
		"A disabled save boundary never reads, replaces or drops legacy files")
	_fixture()
	SD.enabled = false
	PD._restore_profile()
	_check(not FileAccess.file_exists(SD.save_path) and not FileAccess.file_exists(SD.save_path + ".bak"),
		"Test-profile startup does not create new save files")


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
	var profile: CampaignProfile = CampaignProfile.new()
	profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	profile.coins = 424242
	profile.stars["meadow"] = 3
	profile.owned_cosmetics.append("sword")
	profile.equipped_cosmetics[Constants.CosmeticSlot.HAND] = "sword"
	profile.owned_skills.append("lightning")
	profile.skill_slots[0] = "lightning"
	profile.ordinary_attack = "magic_projectile"
	profile.last_zone = "forest"
	profile.last_level = "forest_math"
	profile.encountered_enemies[DR.enemies.keys()[0]] = 1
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
	var fresh: CampaignProfile = CampaignProfile.new()
	fresh.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	_check(PD.profile.serialize() == fresh.serialize(), description + " starts with a completely fresh profile")
	# Compare disk JSON with JSON: parsed numbers/empty arrays have different
	# Variant types from the typed runtime profile, even when the values match.
	var expected_json: Dictionary = JSON.parse_string(JSON.stringify(fresh.serialize()))
	for suffix: String in ["", ".bak"]:
		_check(ProfileUtils.read_json(SD.save_path + suffix) == expected_json,
			description + " immediately replaces both files with fresh V5 state")
	_check(not FileAccess.file_exists(SD.save_path + ".tmp"), "The reset leaves no temporary save behind")


func _check_audio() -> void:
	_check(is_equal_approx(SD.music_volume, 0.35) and is_equal_approx(SD.sfx_volume, 0.65),
		"Progress reset does not change the separate audio settings")


func _cleanup() -> void:
	SD.enabled = false
	SD.save_path = _original_path
	PD.profile.restore(_original_profile, DR.campaign, DR.skills, DR.cosmetics)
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
