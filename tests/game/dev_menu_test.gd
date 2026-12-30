extends Node

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _output: String
var _requests: int = 0
var _commands: Array[int] = []
var _results: Array[Dictionary] = []
var _profile_changes: int = 0


# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile to protect real saves.")
		get_tree().quit(1)
		return
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	if not _output.is_empty():
		DirAccess.make_dir_recursive_absolute(_output)
	SB.dev_console_requested.connect(func() -> void: _requests += 1)
	SB.execute_dev_console_command.connect(func(command: Constants.DevConsoleCommand) -> void: _commands.append(command))
	SB.dev_console_command_executed.connect(func(command: Constants.DevConsoleCommand, error: Error) -> void:
		_results.append({"command": command, "error": error}))
	SB.player_changed.connect(func() -> void: _profile_changes += 1)
	_run.call_deferred()


# --- Private ---

func _run() -> void:
	var expected_available: bool = OS.has_feature("editor_runtime") and not OS.has_feature("template") and not Engine.is_editor_hint()
	_check(Constants.is_dev_console_enabled() == expected_available, "Developer tools require editor runtime, never a debug/release export template")
	_check(not ProjectSettings.has_setting("autoload/DEV") and not get_tree().root.has_node("DEV"),
		"The dev console adds no autoload or independent overlay manager")
	var fresh: StateFixture = StateFixture.new()
	fresh.restore({}, DR.data.campaign, DR.data.skills, DR.data.items)
	_prepare_landed_profile(fresh)
	SB.dev_console_requested.emit()
	_check(not get_tree().paused and get_tree().get_nodes_in_group("level").is_empty(), "The request does not create an orphan console without a level")
	var map: BaseLevel = BaseLevel.map_scene.instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await _layout()
	var initial: Dictionary = PD.serialize()
	await _check_pause_menu(map)
	if not expected_available:
		SB.dev_console_requested.emit()
		await _key(KEY_QUOTELEFT, KEY_QUOTELEFT)
		_check(not map.dialog_manager.is_open and not get_tree().paused, "Export rejects both the request signal and the tilde shortcut")
		for command: Constants.DevConsoleCommand in Constants.DevConsoleCommand.values():
			_check(_execute(command) == ERR_UNAUTHORIZED and PD.serialize() == initial,
				"Export also rejects command signals, not only the UI")
		await _cleanup()
		return
	_check(not map.dialog_manager.is_open and map.dialog_manager.dialog_root.get_child_count() == 0,
		"Editor runs do not instantiate the console until requested")
	await _test_closed_dialogs(map)
	var requests_before: int = _requests
	await _key(KEY_F1)
	await _key(KEY_QUOTELEFT, KEY_QUOTELEFT, true)
	await _key(KEY_QUOTELEFT, KEY_QUOTELEFT, false, true)
	_check(_requests == requests_before and not map.dialog_manager.is_open and PD.serialize() == initial,
		"Other keys, Ctrl shortcuts and key echoes do not request the console or change progress")
	map.menu_button.grab_focus()
	await _key(KEY_QUOTELEFT, KEY_QUOTELEFT)
	_check(_requests == requests_before + 1 and _console() != null and get_tree().paused,
		"The BaseLevel tilde shortcut emits a request and opens the console through DialogManager")
	if _console() == null:
		await _cleanup()
		return
	var menu: DevConsoleDialog = _console()
	_check(menu.get_parent() == map.dialog_manager.dialog_root and menu is BaseDialog,
		"The dev console is an ordinary BaseDialog owned by the existing DialogManager")
	SB.dev_console_requested.emit()
	_check(_console() == menu and map.dialog_manager.dialog_root.get_child_count() == 1,
		"Repeated requests cannot create a second modal")
	_check(PD.serialize() == initial and _commands.is_empty(), "Opening the console never emits a command or changes the profile")
	_check_menu_copy()
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		await _layout()
		_check_layout()
		if resolution == Vector2i(960, 540):
			_capture("01-dev-menu-960x540")
	get_window().size = Vector2i(1280, 720)
	await _layout()
	_capture("00-dev-menu")
	await _key(KEY_NONE, KEY_QUOTELEFT, false, false, 0x451)
	_check(not map.dialog_manager.is_open and not get_tree().paused and map.menu_button.has_focus(),
		"The physical Ё key closes the console; DialogManager restores pause and keyboard focus")
	SB.shop_requested.emit()
	await _layout()
	var shop: BaseDialog = map.dialog_manager.current_dialog
	_check(shop != null and get_tree().paused, "A normal shop modal is open before checking the single-dialog guard")
	await _key(KEY_QUOTELEFT)
	SB.dev_console_requested.emit()
	_check(map.dialog_manager.current_dialog == shop and map.dialog_manager.dialog_root.get_child_count() == 1,
		"Tilde and request signals do not replace an existing shop or stack another modal")
	await _key(KEY_ESCAPE)
	_check(not map.dialog_manager.is_open and not get_tree().paused, "Normal modal Escape behavior remains unchanged")
	SB.dev_console_requested.emit()
	await _layout()
	_check(_console() != null, "The request signal can open the console without a keyboard event")
	var changes_before: int = _profile_changes
	var ratings: Dictionary = PD.campaign.level_ratings.duplicate()
	var visits: Array[String] = PD.campaign.visited_zone_ids.duplicate()
	await _click(_console().get_node("%ResourcesButton"))
	_check(_commands.back() == Constants.DevConsoleCommand.GRANT_RESOURCES and _results.back().error == OK
		and _profile_changes == changes_before + 1, "Activation communicates with PD through the command and completion signals")
	_check(_console().feedback.visible and _console().feedback.text == "Готово",
		"Success is acknowledged without an unrelated profile-statistics footer")
	_check(PD.player.money == Constants.DEV_MONEY and PD.campaign.stock.wood == 100 and PD.campaign.level_ratings == ratings,
		"Resources never clear encounters")
	_check(PD.player.unlocks.ship_level == CampaignData.MAX_SHIP_LEVEL and PD.campaign.aboard(false)
		and PD.campaign.aboard(true) and PD.campaign.trainer_rescued and PD.campaign.visited_zone_ids == visits
		and "robots_chain_discharge" in PD.available_recipes() and "library_crown" in PD.available_recipes(),
		"The crew and remote recipes are available without visiting or clearing islands")
	await _click(_console().open_islands)
	_check(PD.campaign.level_ratings == ratings and PD.campaign.is_library_available()
		and PD.campaign.can_start_battle("robots_nouns") and not PD.campaign.is_level_unlocked("robots_boss"),
		"The chart opens distant shores but their guards still hold the keys")
	_check(PD.campaign.owned_item_ids == fresh.campaign.owned_item_ids and CampaignData.FIRST_PET in PD.campaign.owned_skill_ids
		and PD.campaign.recipes.is_empty() and PD.campaign.encountered_enemy_ids.is_empty(),
		"The trainer brings the first pet; the shop's recipes remain for sale")
	PD.player.money += 123
	var rich: Dictionary = PD.serialize()
	await _click(_console().get_node("%ResourcesButton"))
	_check(PD.serialize() == rich, "Repeated grants are idempotent and never remove an already larger wallet")
	await _click(_console().get_node("%RevealCodexButton"))
	var enemy_ids: Array[String] = DR.enemy_ids()
	_check(PD.campaign.encountered_enemy_ids.size() == enemy_ids.size(), "Reveal opens every species including bosses")
	for id: String in enemy_ids:
		_check(PD.campaign.encountered_enemy_ids.has(id), "The revealed codex uses the real species id: " + id)
	var revealed: Dictionary = PD.serialize()
	await _click(_console().get_node("%RevealCodexButton"))
	_check(PD.serialize() == revealed, "Repeated codex reveal is idempotent")
	await _key(KEY_QUOTELEFT)
	await _click(map.ui.get_node("%CodexButton"))
	var codex: BaseDialog = map.dialog_manager.current_dialog
	_check(codex.get_node("%EnemyName").text != "???", "The real codex UI immediately shows the revealed species")
	SB.dev_console_requested.emit()
	_check(map.dialog_manager.current_dialog == codex and get_tree().paused, "The same modal guard protects an open codex")
	await _click(codex.get_node("%CloseButton"))
	await _key(KEY_ASCIITILDE)
	_check(_console() != null, "Shift-tilde also opens the ordinary console dialog")
	var commands_before: int = _commands.size()
	await _click(_console().get_node("%ResetCodexButton"))
	_check(PD.serialize() == revealed and _commands.size() == commands_before
		and _console().get_node("%ConfirmActions").visible, "A destructive action emits no command before explicit confirmation")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720)]:
		get_window().size = resolution
		await _layout()
		_check_layout()
	_capture("02-dev-menu-confirmation")
	await _key(KEY_ESCAPE)
	_check(_console() != null and not _console().get_node("%ConfirmActions").visible
		and PD.serialize() == revealed and _commands.size() == commands_before,
		"Escape cancels a pending reset before closing the dialog")
	_check(not _console().feedback.visible and _console().feedback.text.is_empty(),
		"Cancelling confirmation leaves no service notice or empty footer")
	await _click(_console().get_node("%ResetCodexButton"))
	await _click(_console().get_node("%CancelButton"))
	_check(PD.serialize() == revealed and _commands.size() == commands_before, "The Cancel button emits no command and preserves discovery")
	await _click(_console().get_node("%ResetCodexButton"))
	await _click(_console().get_node("%ConfirmButton"))
	_check(_commands.size() == commands_before + 1 and _commands.back() == Constants.DevConsoleCommand.RESET_CODEX,
		"Confirmation emits exactly one reset command")
	_check(PD.campaign.encountered_enemy_ids.is_empty() and PD.player.money == revealed.player.money
		and PD.campaign.level_ratings == revealed.campaign.level_ratings and _console() != null, "Confirmed codex reset affects discovery only and keeps the console open")
	await _key(KEY_ESCAPE)
	_check(not map.dialog_manager.is_open and not get_tree().paused, "Escape closes the console without opening the pause dialog underneath")
	await _click(map.ui.get_node("%CodexButton"))
	codex = map.dialog_manager.current_dialog
	_check(codex.get_node("%EnemyName").text == "???" and codex.get_node("%UnknownSkills").is_visible_in_tree(),
		"The real codex re-conceals names and skills after reset")
	_check(_execute(Constants.DevConsoleCommand.REVEAL_CODEX) == OK and codex.get_node("%EnemyName").text != "???",
		"A command signal works independently of the console and refreshes the open codex")
	_check(_execute(Constants.DevConsoleCommand.RESET_CODEX) == OK and codex.get_node("%EnemyName").text == "???",
		"External reset commands also refresh the existing UI through player_changed")
	await _click(codex.get_node("%CloseButton"))
	var before_invalid: Dictionary = PD.serialize()
	var results_before_invalid: int = _results.size()
	# Simulate an untyped external caller, not a valid member of the command enum.
	SB.emit_signal(&"execute_dev_console_command", -1)
	_check(_results.size() == results_before_invalid + 1 and _results.back().command == -1
		and _results.back().error == ERR_INVALID_PARAMETER and PD.serialize() == before_invalid,
		"Unknown command ids are rejected without mutation")
	_seed_purchases()
	_check(PD.select_level("forest_nouns"), "The first encounter is still playable")
	var bought: Dictionary = PD.serialize()
	await _key(KEY_QUOTELEFT)
	await _click(_console().get_node("%ResetPurchasesButton"))
	_check(PD.serialize() == bought, "Resetting purchases does nothing before confirmation")
	var map_instance: int = map.get_instance_id()
	await _click(_console().get_node("%ConfirmButton"))
	await _wait_for_new_map(map_instance)
	var restored_map: BaseLevel = get_tree().current_scene as BaseLevel
	_check(restored_map != null and not is_instance_valid(map) and not restored_map.dialog_manager.is_open and not get_tree().paused,
		"Purchase reset closes through DialogManager and returns to a playable map without stale modal state")
	_check(PD.campaign.owned_item_ids.is_empty() and PD.player.equipped_items().is_empty()
		and PD.campaign.owned_skill_ids == fresh.campaign.owned_skill_ids + [CampaignData.FIRST_PET] and StateFixture.skill_ids(PD.player) == StateFixture.skill_ids(fresh.player),
		"Purchase reset removes gear and bought skills and restores a valid starter loadout")
	_check(PD.player.money == bought.player.money and PD.campaign.level_ratings == bought.campaign.level_ratings
		and PD.campaign.encountered_enemy_ids == bought.campaign.encountered_enemy_ids and PD.campaign.last_level_id == bought.campaign.last_level_id,
		"Purchase reset preserves money, stars, level progress and codex without refunds")
	requests_before = _requests
	await _key(KEY_QUOTELEFT)
	_check(_requests == requests_before + 1 and _console() != null and restored_map.dialog_manager.dialog_root.get_child_count() == 1,
		"The new BaseLevel receives requests once; the freed level has no surviving subscriptions")
	await _click(_console().get_node("%CloseButton"))
	_check(not get_tree().paused and not restored_map.dialog_manager.is_open, "The shared close button resumes the new map")
	_seed_purchases()
	_execute(Constants.DevConsoleCommand.REVEAL_CODEX)
	PD.select_level(DR.data.campaign.all_levels()[0].id)
	SD.save_audio(0.31, 0.63, SD.voice_volume)
	get_tree().change_scene_to_packed(BaseLevel.battle_scene)
	await _layout()
	var battle: BaseLevel = get_tree().current_scene as BaseLevel
	_check(battle != null and battle.in_battle, "The inherited BaseLevel shortcut is tested in a real battle too")
	var controller: BattleLevel = battle
	var turns: int = controller.turns
	await _check_pause_menu(battle)
	_check(controller.turns == turns, "Opening and resuming the battle menu never advances a turn")
	await _key(KEY_QUOTELEFT)
	SB.answer_selected.emit(0)
	_check(_console() != null and get_tree().paused and controller.turns == turns, "The shared modal contract pauses battle and blocks answers")
	_capture("03-dev-menu-over-battle")
	await _key(KEY_QUOTELEFT)
	_check(not get_tree().paused and not battle.dialog_manager.is_open, "Closing the console resumes a previously running battle")
	await _click(battle.menu_button)
	var pause: BaseDialog = battle.dialog_manager.current_dialog
	SB.dev_console_requested.emit()
	await _key(KEY_QUOTELEFT)
	_check(battle.dialog_manager.current_dialog == pause and get_tree().paused, "The console cannot replace or stack over an existing battle pause dialog")
	await _key(KEY_ESCAPE)
	await _key(KEY_QUOTELEFT)
	var before_reset: Dictionary = PD.serialize()
	await _click(_console().get_node("%ResetSaveButton"))
	await _click(_console().get_node("%CancelButton"))
	_check(PD.serialize() == before_reset and get_tree().current_scene == battle, "Cancelling full reset preserves the battle and its complete profile")
	await _click(_console().get_node("%ResetSaveButton"))
	var battle_instance: int = battle.get_instance_id()
	var startup: Array[int] = []
	var watch_start: Callable = func(node: Node) -> void:
		if node is GameAppShell:
			startup.append(node.get_instance_id())
	get_tree().node_added.connect(watch_start)
	await _click(_console().get_node("%ConfirmButton"))
	await _wait_for_new_map(battle_instance)
	get_tree().node_added.disconnect(watch_start)
	await _layout()
	_check(startup.size() == 1, "The full reset runs the startup scene once")
	_check(PD.serialize() == fresh.serialize() and PD.selected_level_id.is_empty(),
		"Full reset restores the entire initial profile and clears pending campaign selection")
	var fresh_map: BaseLevel = get_tree().current_scene as BaseLevel
	var ship: ShopDialog = fresh_map.dialog_manager.current_dialog as ShopDialog
	_check(not is_instance_valid(battle) and fresh_map != null and not fresh_map.in_battle
		and ship != null and ship.captain.is_visible_in_tree() and ship.camp.area.is_visible_in_tree()
		and PD.campaign.first_landing and PD.campaign.ship_level == 0 and not PD.ready_to_land(),
		"Full reset leaves combat and starts the captain's lesson aboard the damaged ship")
	await get_tree().create_timer(0.4, true, false, true).timeout
	_capture("reset-captain")
	await _click(ship.accept)
	_check(ship.camp.area.is_visible_in_tree() and not ship.loadout.is_visible_in_tree()
		and ship.close_button.disabled and not PD.player.is_skill_equipped("mage_fireball")
		and not PD.player.is_skill_equipped("common_heal"), "The player must install the two starter gems again")
	_check(is_equal_approx(SD.music_volume, 0.31) and is_equal_approx(SD.sfx_volume, 0.63), "Full reset preserves audio settings")
	fresh_map.queue_free()
	await _layout()
	await _check_persistence(fresh)
	_check(not SD.enabled and SD.save_path == SD.SAVE_PATH, "All tests restore the disabled real-save boundary")
	await _cleanup()


func _check_pause_menu(level: BaseLevel) -> void:
	level.menu_button.grab_focus()
	await _click(level.menu_button)
	var pause: BaseDialog = level.dialog_manager.current_dialog
	_check(pause != null and get_tree().paused, "The menu button opens the ordinary pause dialog")
	if pause == null:
		return
	var buttons: Array[Node] = pause.find_children("*", "Button", true, false)
	var captions: Array[String] = []
	for button: Button in buttons:
		if button.is_visible_in_tree():
			captions.append(button.text)
	var expected: Array[String] = ["Продолжить", "Изучаемый язык", "Сохранения", "Логи", "Выйти из игры"]
	if level.in_battle:
		expected = ["Продолжить", "Начать заново", "На карту", "Выйти из игры"]
	_check(captions == expected, "The pause menu offers saves only on the map and battle navigation only in combat")
	_check(get_viewport().get_visible_rect().encloses((pause.get_node("Panel") as Control).get_global_rect()),
		"All pause controls fit the viewport")
	_capture("pause-battle" if level.in_battle else "pause-map")
	await _click(pause.get_node("%ResumeButton") as Button)
	_check(not level.dialog_manager.is_open and not get_tree().paused and level.menu_button.has_focus(),
		"Resume restores the running level and focus to its menu button")


func _console() -> DevConsoleDialog:
	var level: BaseLevel = get_tree().current_scene as BaseLevel
	return level.dialog_manager.current_dialog as DevConsoleDialog if level != null else null


func _execute(command: Constants.DevConsoleCommand) -> Error:
	var count: int = _results.size()
	SB.execute_dev_console_command.emit(command)
	_check(_results.size() == count + 1 and _results.back().command == command, "PD reports exactly one result for each command signal")
	return _results.back().error


func _seed_purchases() -> void:
	PD.campaign.owned_item_ids.assign(["rootbreaker", "shepherd_hood"])
	PD.player.equipment_slot("hand").item_id = "rootbreaker"
	PD.player.equipment_slot("head").item_id = "shepherd_hood"
	for id: String in ["mage_fireball", "common_heal", "common_frozen_time"]:
		if not PD.campaign.owned_skill_ids.has(id):
			PD.campaign.owned_skill_ids.append(id)
	StateFixture.set_skills(PD.player, ["mage_fireball", "common_heal", "common_frozen_time"])
	StateFixture.refresh_live()


func _check_menu_copy() -> void:
	var menu: DevConsoleDialog = _console()
	_check(not menu.feedback.visible and menu.feedback.text.is_empty(),
		"Opening the menu shows no editor instructions, profile notice or idle feedback")
	var visible_labels: Array[Node] = menu.find_children("*", "Label", true, false).filter(
		func(label: Label) -> bool: return label.is_visible_in_tree())
	_check(visible_labels.size() == 9,
		"The idle menu contains its title and eight effect descriptions")
	var captions: Dictionary[String, String] = {
		"OpenIslands": "Открыть все острова",
		"ResetIsland": "Переиграть остров",
		"ResetIslands": "Сбросить все острова",
		"ResetSaveButton": "Сбросить прогресс",
		"ResourcesButton": "Выдать ресурсы",
		"ResetPurchasesButton": "Сбросить покупки",
		"RevealCodexButton": "Открыть весь кодекс",
		"ResetCodexButton": "Сбросить кодекс",
	}
	for node_name: String in captions:
		var button: Button = menu.get_node("%" + node_name)
		_check(button.text == captions[node_name], "Every activation button names its own action: " + node_name)
	_check(menu.get_node("%ResetSaveDescription").text.contains("Звук останется")
		and menu.resource_description.text.contains(str(Constants.DEV_MONEY))
		and menu.resource_description.text.contains("материала")
		and menu.get_node("%ResetPurchasesDescription").text.contains("Без возврата монет")
		and menu.get_node("%ResetCodexDescription").text.contains("Новые встречи"),
		"Short descriptions retain important effects, limits and reset consequences")
	_check(menu.confirm_button.text == "Сбросить", "The destructive confirmation button names the action instead of generic confirmation")


func _check_layout() -> void:
	var menu: DevConsoleDialog = _console()
	var panel: Control = menu.get_node("%Panel")
	var scroll: ScrollContainer = menu.get_node("%Scroll")
	var grid: GridContainer = menu.get_node("%Features")
	_check(menu.can_process() and get_viewport().get_visible_rect().encloses(panel.get_global_rect()),
		"The readable developer dialog fits the viewport and processes under DialogManager while paused")
	_check(grid.get_child_count() == 16 and grid.columns == 2 and grid.size.x <= scroll.size.x,
		"All eight feature rows fit the width of the scroll area")
	for index: int in 8:
		var description: Label = grid.get_child(index * 2)
		var button: Button = grid.get_child(index * 2 + 1)
		_check(not description.text.is_empty() and not button.text.is_empty()
			and button.is_visible_in_tree() and button.size.y >= 80
			and description.get_global_rect().end.x < button.get_global_rect().position.x
			and grid.get_global_rect().encloses(description.get_global_rect()) and grid.get_global_rect().encloses(button.get_global_rect()),
			"Each feature has an explanation beside a visible, large activation button")
	_check(menu.feedback.visible == not menu.feedback.text.is_empty(), "Feedback takes space only when there is a result, error or pending confirmation")
	if menu.feedback.visible:
		_check(panel.get_global_rect().encloses(menu.feedback.get_global_rect()), "Feedback and confirmation text stay inside the menu")
	if menu.get_node("%ConfirmActions").visible:
		_check(panel.get_global_rect().encloses(menu.get_node("%ConfirmActions").get_global_rect()), "Confirmation buttons fit the menu too")


func _prepare_landed_profile(fresh: StateFixture) -> void:
	PD.restore(fresh.serialize())
	PD.campaign.first_landing = false
	PD.campaign.ship_level = 2
	PD.campaign.visited_zone_ids.append("forest")
	StateFixture.set_skills(PD.player, Crafting.STARTERS)


func _check_persistence(fresh: StateFixture) -> void:
	var directory: String = ProjectSettings.globalize_path("res://temp/ui-review/dev-menu-v2/save-fixtures")
	DirAccess.make_dir_recursive_absolute(directory)
	var path: String = directory.path_join("progress-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	_check(not SD.enabled and not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"),
		"Developer-command persistence selects a new isolated fixture before enabling save writes")
	SD.save_path = path
	SD.enabled = true
	_prepare_landed_profile(fresh)
	PD.player.money = 424242
	PD.campaign.encountered_enemy_ids.append(DR.enemy_ids()[0])
	var old: Dictionary = PD.serialize()
	_check(SD.save_data(old) == OK and SD.save_data(old) == OK, "Persistence checks use only a new isolated fixture, never user saves")
	get_tree().change_scene_to_packed(BaseLevel.map_scene)
	await _layout()
	var map_instance: int = get_tree().current_scene.get_instance_id()
	await _key(KEY_QUOTELEFT)
	await _click(_console().reset_save_button)
	await _click(_console().confirm_button)
	await _wait_for_new_map(map_instance)
	await _layout()
	var map: WorldMap = get_tree().current_scene as WorldMap
	var ship: ShopDialog = map.dialog_manager.current_dialog as ShopDialog
	_check(_results.back().command == Constants.DevConsoleCommand.RESET_PROGRESS and _results.back().error == OK
		and ship != null and ship.captain.is_visible_in_tree() and PD.serialize() == fresh.serialize(),
		"Reset from the map also opens the first lesson and persists through the atomic writer")
	for candidate: String in [path, path + ".bak"]:
		var loaded: StateFixture = StateFixture.new()
		loaded.restore(SD.read_progress_file(candidate), DR.data.campaign, DR.data.skills, DR.data.items)
		_check(loaded.serialize() == fresh.serialize(), "Both main save and backup contain the reset state")
	if OS.get_cmdline_user_args().has("--failure-paths"):
		await _check_persistence_failure_paths(path, directory, fresh)
	SD.enabled = false
	SD.save_path = SD.SAVE_PATH
	for candidate: String in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)


func _check_persistence_failure_paths(path: String, directory: String, fresh: StateFixture) -> void:
	var broken: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	broken.store_string("broken fixture")
	broken.close()
	var fallback: StateFixture = StateFixture.new()
	fallback.restore(SD.load_data(), DR.data.campaign, DR.data.skills, DR.data.items)
	_check(fallback.serialize() == fresh.serialize(), "Backup recovery cannot resurrect old progress after a deliberate reset")
	_prepare_landed_profile(fresh)
	get_tree().change_scene_to_packed(BaseLevel.map_scene)
	await _layout()
	var before: Dictionary = PD.serialize()
	SD.save_path = directory.path_join("missing-%d/progress.json" % Time.get_ticks_usec())
	SB.dev_console_requested.emit()
	await _layout()
	await _click(_console().get_node("%ResourcesButton"))
	_check(_results.back().error != OK and PD.serialize() == before and _console() != null
		and get_tree().paused and _console().get_node("%Feedback").text.begins_with("Не удалось сохранить"),
		"A failed write reports through the result signal, keeps the dialog open and does not mutate the live profile")
	_check_layout()
	_capture("04-dev-menu-save-error")
	await _key(KEY_ESCAPE)


func _test_closed_dialogs(map: BaseLevel) -> void:
	for request: StringName in [&"shop_requested", &"loadout_requested"]:
		SB.emit_signal(request)
		var dialog: ShopDialog = map.dialog_manager.current_dialog as ShopDialog
		dialog.select_tab(1)
		await _layout()
		var loadout: SkillLoadout = dialog.get_node("%LoadoutPanel")
		var parameters: SkillParameters = loadout.skill_stats
		var rows: Array[Node] = parameters.get_children()
		_check(not rows.is_empty(), "The modal owns configured parameter components before closing")
		dialog.close_dialog({})
		StateFixture.refresh_live()
		_check(not dialog.is_visible_in_tree() and parameters.get_children() == rows,
			"A closed modal stays hidden without rebuilding the skill details: " + request)
		_check(not map.dialog_manager.is_open and not get_tree().paused,
			"Same-frame profile notifications cannot reopen or re-pause the closed modal")
		await _layout()


func _key(keycode: Key, physical: Key = KEY_NONE, ctrl: bool = false, echo: bool = false, unicode: int = 0) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = physical
	event.ctrl_pressed = ctrl
	event.shift_pressed = keycode == KEY_ASCIITILDE
	event.unicode = unicode
	event.pressed = true
	event.echo = echo
	get_viewport().push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	event.echo = false
	get_viewport().push_input(event, true)
	await _layout()


func _click(control: Control) -> void:
	if _console() != null:
		var scroll: ScrollContainer = _console().get_node("%Scroll")
		if scroll.is_ancestor_of(control):
			scroll.ensure_control_visible(control)
			await _layout()
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	get_viewport().push_input(motion, true)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	get_viewport().push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	get_viewport().push_input(event, true)
	await _layout()


func _layout() -> void:
	for frame: int in 6:
		await get_tree().process_frame


func _wait_for_new_map(previous_id: int) -> void:
	var deadline: int = Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline:
		if not is_instance_id_valid(previous_id) and get_tree().current_scene is WorldMap \
				and (not PD.campaign.first_landing or get_tree().current_scene.dialog_manager.current_dialog is ShopDialog):
			return
		await get_tree().process_frame


func _capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK, "Capture " + label)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)


func _cleanup() -> void:
	get_tree().current_scene.queue_free()
	await _layout()
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Dev menu: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)
