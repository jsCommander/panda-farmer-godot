extends Node

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- State ---

var _external_paths: Array[String] = []

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await tests.describe("Save transfer", func() -> void:
		await tests.it("exports and imports progress through the map controls", func() -> void:
			PD.player.money = 135
			PD.campaign.owned_item_ids.append("rootbreaker")
			PD.player.equipment_slot("hand").item_id = "rootbreaker"
			PD.campaign.owned_item_ids.append("robots_grounded_helmet")
			PD.player.equipment_slot("head").item_id = "robots_grounded_helmet"
			PD.campaign.owned_skill_ids.append("mage_fireball")
			PD.player.skill_slot("attack").skill = DR.skill_by_id("mage_fireball")
			PD.campaign.level_ratings["forest_nouns"] = Constants.LevelState.GOLD
			PD.campaign.unlocked_item_ids.assign(["rootbreaker", "robots_grounded_helmet"])
			PD.campaign.unlocked_skill_ids.append("mage_fireball")
			PD.campaign.encountered_enemy_ids.append("forest_goblin")
			PD.campaign.last_level_id = "forest_adjectives"
			var progress: QuestionProgress = QuestionProgress.new()
			progress.restore({"shown_count": 5, "correct_count": 3, "last_checked_at": 123})
			PD.player.question_progress["forest_nouns.apple"] = progress
			PD.player.topic_last_practiced_at["forest_nouns"] = 123
			var other: StateFixture = StateFixture.new()
			other.player.money = 21
			var profiles: Dictionary = PD.serialize()
			profiles.language_profiles["ka"] = {"player": other.player.serialize(), "campaign": other.campaign.serialize()}
			PD.restore(profiles)
			SD.music_volume = 0.31
			SD.sfx_volume = 0.63
			story.refresh_player()
			await story.open_map()
			var dialog: SaveTransferDialog = await _open_section()
			tests.check(not dialog.backup_choices.is_visible_in_tree() and dialog.description.is_visible_in_tree()
					and dialog.import_button.is_visible_in_tree() and dialog.export_button.is_visible_in_tree(),
				"Without backups the screen explains the empty state and still offers import and export")
			var path: String = story.save_fixture()
			if path.is_empty():
				return
			tests.check(SD.save_data(PD.serialize()) == OK, "Write the source profile only to its isolated fixture")
			var original: Dictionary = PD.serialize()
			var original_file: String = FileAccess.get_file_as_string(path)
			await story.capture("save-transfer-section")
			_check_layout(dialog)
			var exported: String = path.trim_suffix(".json") + "_export.json"
			_write_fixture(exported, "{}")
			await _select_file(dialog, exported, true)
			var result: Dictionary = SD.read_import(exported)
			var exported_file: String = FileAccess.get_file_as_string(exported)
			tests.check(result.error.is_empty() and result.data == JSON.parse_string(JSON.stringify(original)), "Export includes wallet, purchases, assignments, ratings, codex and learning history in parsed JSON types")
			tests.check(dialog.feedback.is_visible_in_tree() and dialog.feedback.kind == UIAlert.Kind.SUCCESS
				and dialog.feedback.title == "Прогресс сохранён в файл" and PD.serialize() == original
				and FileAccess.get_file_as_string(path) == original_file, "Successful export reports completion without changing live or saved progress")
			await story.capture("save-export-complete")
			SB.save_export_requested.emit(path)
			tests.check(dialog.feedback.kind == UIAlert.Kind.ERROR and dialog.feedback.message.contains("основное сохранение")
				and FileAccess.get_file_as_string(path) == original_file, "Export cannot overwrite the active internal save and explains the rejection")
			await story.capture("save-export-rejected")
			# Simulate a clean installation before importing the exported progress.
			PD.restore({})
			story.refresh_player()
			tests.check(SD.save_data(PD.serialize()) == OK, "A fresh target installation writes only the same isolated fixture")
			var fresh: Dictionary = PD.serialize()
			var fresh_file: String = FileAccess.get_file_as_string(path)
			var imported: String = path.trim_suffix(".json") + "_import.json"
			_write_fixture(imported, JSON.stringify({"version": SaveMigration.SAVE_VERSION + 1}))
			await _select_file(dialog, imported, false)
			tests.check(dialog.feedback.visible and dialog.feedback.kind == UIAlert.Kind.ERROR
				and dialog.feedback.message.contains("не поддерживается") and not dialog.preview.visible
				and PD.serialize() == fresh and FileAccess.get_file_as_string(path) == fresh_file,
				"An unsupported import shows a recoverable error without offering replacement or changing progress")
			await story.capture("save-import-rejected")
			var imported_profile: Dictionary = original.duplicate(true)
			for field: String in ["owned_item_ids", "unlocked_item_ids"]:
				var collection: Array = imported_profile.campaign[field]
				collection[collection.find("robots_grounded_helmet")] = "robots_operator_helmet"
			for slot: Dictionary in imported_profile.player.equipment_slots:
				if slot.slot_id == "head":
					slot.item_id = "robots_operator_helmet"
			imported_profile.campaign.owned_item_ids.append_array(["grove_call", "lava_ember_lantern"])
			imported_profile.campaign.unlocked_item_ids.append_array(["space_orbital_beacon", "lab_field_analyzer"])
			var retired_skills: Array[String] = [
				"library_clockwork_fox", "library_moth", "library_binding_pet", "common_shield",
			]
			imported_profile.campaign.owned_skill_ids.append_array(retired_skills)
			imported_profile.campaign.unlocked_skill_ids.append_array(retired_skills)
			for slot: Dictionary in imported_profile.player.skill_slots:
				if slot.slot_id == "tactic":
					slot.skill_id = "library_clockwork_fox"
				elif slot.slot_id == "support":
					slot.skill_id = "common_shield"
			var imported_text: String = JSON.stringify(imported_profile)
			_write_fixture(imported, imported_text)
			var expected: Dictionary = original.duplicate(true)
			for slot: Dictionary in expected.player.skill_slots:
				if slot.slot_id == "support":
					slot.skill_id = ""
			await _select_file(dialog, imported, false)
			tests.check(dialog.preview.visible and dialog.import_warning.kind == UIAlert.Kind.WARNING
				and dialog.import_warning.is_visible_in_tree() and not dialog.has_node("%Summary")
				and dialog.preview.get_child_count() == 2 and not dialog.footer.visible
				and PD.serialize() == fresh and FileAccess.get_file_as_string(path) == fresh_file,
				"Import confirmation shows only a replacement warning and actions, without source-profile data or changing current progress")
			var replace_style: StyleBoxFlat = dialog.confirm_button.get_theme_stylebox("normal") as StyleBoxFlat
			tests.check(dialog.confirm_button.text == "Заменить прогресс"
				and replace_style.bg_color.r > replace_style.bg_color.g * 2.0
				and dialog.confirm_button.get_theme_color("font_color") == Color.WHITE
				and dialog.cancel_button.has_focus(),
				"Replacement is a red destructive action while keyboard focus safely starts on Cancel")
			_check_layout(dialog)
			await story.capture("save-import-confirmation")
			await story.click(dialog.cancel_button)
			tests.check(not dialog.preview.visible and dialog.import_button.is_visible_in_tree() and PD.serialize() == fresh,
				"Cancelling import returns to the saves screen without changing the target profile")
			await story.click(dialog.back_button)
			tests.check(story.map.dialog_manager.current_dialog != null and get_tree().paused, "Back returns to the pause menu through DialogManager")
			await story.click(story.map.dialog_manager.current_dialog.get_node("%ResumeButton") as Button)
			tests.check(not get_tree().paused and story.map.menu_button.has_focus(), "Resume restores map input and focus")
			dialog = await _open_section()
			var selected_before_import: int = dialog.backup_choices.selected
			var details_before_import: String = dialog.backup_details.text
			await _select_file(dialog, imported, false)
			tests.check(dialog.preview.visible and not dialog.backups.visible,
				"Importing a file asks for confirmation even with a backup already selected")
			await story.click(dialog.cancel_button)
			tests.check(dialog.backup_choices.selected == selected_before_import
				and dialog.backup_details.text == details_before_import and dialog.backups.visible,
				"Cancelling a file import preserves the selected backup and its summary")
			await _select_file(dialog, imported, false)
			if OS.get_cmdline_user_args().has("--failure-paths"):
				SD.save_path = path + ".missing/progress.json"
				await story.click(dialog.confirm_button)
				tests.check(PD.serialize() == fresh and FileAccess.get_file_as_string(path) == fresh_file
					and dialog.feedback.kind == UIAlert.Kind.ERROR and dialog.feedback.message.contains("Не удалось применить сохранение"),
					"A failed write preserves the live profile and the target's existing save")
				_check_layout(dialog)
				await story.capture("save-import-write-failed")
				SD.save_path = path
			await story.click(dialog.confirm_button)
			tests.check(dialog.feedback.is_visible_in_tree() and dialog.feedback.kind == UIAlert.Kind.SUCCESS
				and dialog.feedback.title == "Прогресс загружен" and not dialog.preview.visible
				and not dialog.import_button.visible and not dialog.export_button.visible and dialog.back_button.has_focus()
				and get_tree().current_scene == story.map and PD.serialize() == expected,
				"Import success is visible until the player chooses to return to the map")
			_check_layout(dialog)
			await story.capture("save-import-complete")
			await story.click(dialog.back_button)
			await story.until(func() -> bool: return get_tree().current_scene != story.map, "Confirmed import rebuilds the map for the imported profile")
			story.map = get_tree().current_scene as WorldMap
			await story.frames()
			tests.check(story.map != null and not story.map.dialog_manager.is_open and not get_tree().paused
				and PD.selected_level_id.is_empty(), "Imported progress opens a playable map without stale modal or level selection")
			var expected_stats: CharacterData = CampaignBalance.effective_stats(PD.player, PD.player.equipped_resources(DR.item_paths()))
			tests.check(PD.serialize() == expected and PD.effective_stats.strength == expected_stats.strength
				and PD.effective_stats.max_health == expected_stats.max_health and PD.effective_stats.magic == expected_stats.magic,
				"Confirmed transfer clears retired skill assignments and preserves current purchases, money, learning history and equipment stats")
			tests.check(SD.read_progress_file(path) == JSON.parse_string(JSON.stringify(expected))
				and FileAccess.get_file_as_string(path + ".bak") == fresh_file, "Import persists all language slots while retaining the target's previous progress as backup")
			tests.check(FileAccess.get_file_as_string(imported) == imported_text and FileAccess.get_file_as_string(exported) == exported_file,
				"Import leaves its source file and exported backup unchanged")
			tests.check(is_equal_approx(SD.music_volume, 0.31) and is_equal_approx(SD.sfx_volume, 0.63), "Transfer keeps device-local audio settings")
			await story.capture("save-imported-map")
		)

		await tests.it("restores a dated backup without losing the current progress", func() -> void:
			var path: String = story.save_fixture()
			if path.is_empty():
				return
			PD.campaign.level_ratings["forest_nouns"] = Constants.LevelState.COMPLETED
			PD.campaign.unlocked_item_ids.append("rootbreaker")
			PD.campaign.unlocked_skill_ids.append("mage_starfall")
			PD.player.money = 154
			PD.restore(PD.serialize())
			var archived: Dictionary = PD.serialize()
			tests.check(not archived.campaign.owned_item_ids.has("rootbreaker")
				and not archived.campaign.owned_skill_ids.has("mage_starfall") and SD.save_data(archived) == OK,
				"Save earlier progress with a skill and equipment unlocked but not bought")
			PD.player.money = 391
			tests.check(SD.save_data(PD.serialize()) == OK, "Save a later wallet balance")
			PD.player.money = 640
			tests.check(SD.import_progress(PD.serialize()) == OK, "Arrange a second dated checkpoint")
			await story.open_map()
			var dialog: SaveTransferDialog = await _open_section()
			_check_layout(dialog)
			await story.capture("latest-backup-selected")
			var panel: Control = dialog.get_node("Margin/Panel") as Control
			var panel_before: Rect2 = panel.get_global_rect()
			var back_before: Rect2 = dialog.back_button.get_global_rect()
			if not tests.check(dialog.backup_choices.visible and dialog.backup_choices.item_count == 2
					and dialog.backup_choices.selected == 0 and dialog.backup_details.text.contains("391 монета")
					and dialog.restore_button.visible and dialog.import_button.is_visible_in_tree()
					and dialog.export_button.is_visible_in_tree() and PD.player.money == 640,
					"Opening saves shows the latest backup and both file actions without changing live progress"):
				return
			await story.click(dialog.backup_choices)
			var popup: PopupMenu = dialog.backup_choices.get_popup()
			if not tests.check(popup.visible and popup.get_item_text(0).contains("Последняя копия"),
					"The dropdown opens and lists the latest copy first"):
				return
			await story.capture("backup-dropdown")
			for key: Key in [KEY_DOWN, KEY_DOWN, KEY_ENTER]:
				if key == KEY_DOWN and popup.get_focused_item() == 1:
					continue
				for pressed: bool in [true, false]:
					var event: InputEventKey = InputEventKey.new()
					event.keycode = key
					event.pressed = pressed
					get_viewport().push_input(event, true)
				await story.frames()
			var summary: String = dialog.backup_details.text
			if not tests.check(dialog.backup_choices.selected == 1 and dialog.backup_details.visible
					and summary.begins_with("1 уровень, 154 монеты, открыто: ")
					and summary.contains("%d навык" % archived.campaign.unlocked_skill_ids.size())
					and summary.contains(", %d вещ" % archived.campaign.unlocked_item_ids.size())
					and dialog.restore_button.visible,
					"An older copy shows completed levels, coins and all unlocks, including unbought content"):
				return
			tests.check(panel.get_global_rect() == panel_before and dialog.back_button.get_global_rect() == back_before,
				"Revealing the details keeps the modal and bottom action row in place")
			await story.capture("dated-save-backup")
			await story.click(dialog.restore_button)
			if not tests.check(dialog.preview.visible and PD.player.money == 640 and dialog.cancel_button.has_focus()
					and dialog.import_warning.message.contains("всех языков") and dialog.confirm_button.text == "Восстановить",
					"Restoring a copy warns that all languages will be replaced and focuses Cancel"):
				return
			await story.capture("backup-confirmation")
			await story.click(dialog.cancel_button)
			tests.check(dialog.backups.visible and not dialog.preview.visible and PD.player.money == 640,
				"Cancelling returns to the backup list without replacing progress")
			await story.click(dialog.restore_button)
			await story.click(dialog.confirm_button)
			tests.check(PD.player.money == 154 and SD.read_progress_file(path).player.money == 154,
				"Confirming restores the archived profile on disk and in the game")
			var previous_saved: bool = false
			for candidate: String in SD.backup_paths():
				if SD.read_progress_file(candidate).player.money == 640:
					previous_saved = true
			tests.check(previous_saved, "The profile replaced by the rollback is also kept in the archive")
		)

		await tests.it("does not offer profile transfer during combat", func() -> void:
			await story.start_battle(StoryBattle.training())
			var turns: int = story.battle.turns
			await story.click(story.battle.menu_button)
			var pause: BaseDialog = story.battle.dialog_manager.current_dialog
			tests.check(pause != null and get_tree().paused
				and not (pause.get_node("%SavesButton") as Button).is_visible_in_tree(),
				"The battle pause menu offers neither import nor export")
			await story.capture("save-battle-menu")
			await story.click(pause.get_node("%ResumeButton") as Button)
			await story.battle_idle()
			tests.check(story.battle.turns == turns and not story.battle.dialog_manager.is_open and not get_tree().paused,
				"Browsing the battle menu leaves the active attempt intact and resume returns control to battle")
		)

	)
	for path: String in _external_paths:
		if FileAccess.file_exists(path):
			tests.check(DirAccess.remove_absolute(path) == OK, "Remove only this scenario's external transfer fixture")
	await tests.finish()


func _open_section() -> SaveTransferDialog:
	await story.click(story.map.menu_button)
	await story.click(story.map.dialog_manager.current_dialog.get_node("%SavesButton") as Button)
	var dialog: SaveTransferDialog = story.map.dialog_manager.current_dialog as SaveTransferDialog
	if tests.check(dialog != null, "The pause menu opens save transfer through the existing DialogManager"):
		dialog.file_dialog.use_native_dialog = false
	return dialog


func _select_file(dialog: SaveTransferDialog, path: String, exporting: bool) -> void:
	dialog.file_dialog.current_dir = path.get_base_dir()
	if not tests.check(dialog.file_dialog.current_dir == path.get_base_dir(), "The picker uses only this scenario's isolated fixture directory"):
		return
	await story.click(dialog.export_button if exporting else dialog.import_button)
	var picker: FileDialog = dialog.file_dialog
	if not tests.check(picker.visible, "The real file picker opens"):
		return
	var input: LineEdit = picker.get_line_edit()
	input.clear()
	input.grab_focus()
	for index: int in path.get_file().length():
		var event: InputEventKey = InputEventKey.new()
		event.unicode = path.get_file().unicode_at(index)
		event.pressed = true
		picker.push_input(event)
	if exporting:
		_accept_picker(picker)
	else:
		for pressed: bool in [true, false]:
			var event: InputEventKey = InputEventKey.new()
			event.keycode = KEY_ENTER
			event.pressed = pressed
			picker.push_input(event)
	await story.frames()
	for child: Node in picker.get_children(true):
		if child is ConfirmationDialog and (child as ConfirmationDialog).visible:
			tests.check(true, "Overwriting the exported fixture requires file-picker confirmation")
			_accept_picker(child as ConfirmationDialog)
			await story.frames()
	await story.until(func() -> bool: return not picker.visible, "Selecting the JSON file closes the file picker")


func _accept_picker(window: AcceptDialog) -> void:
	window.get_ok_button().grab_focus()
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = KEY_SPACE
		event.pressed = pressed
		window.push_input(event)


func _write_fixture(path: String, text: String) -> void:
	if not _external_paths.has(path):
		if not tests.check(not FileAccess.file_exists(path), "External transfer fixtures never overwrite an existing user file"):
			return
		_external_paths.append(path)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if tests.check(file != null, "Open only this scenario's external JSON fixture"):
		file.store_string(text)
		file.close()


func _check_layout(dialog: SaveTransferDialog) -> void:
	var viewport: Rect2 = get_viewport().get_visible_rect()
	tests.check(viewport.encloses((dialog.get_node("Margin/Panel") as Control).get_global_rect()), "Transfer content fits the visible viewport")
	for button: BaseButton in [dialog.export_button, dialog.import_button, dialog.restore_button,
			dialog.back_button, dialog.confirm_button, dialog.cancel_button]:
		if button.is_visible_in_tree():
			tests.check(viewport.encloses(button.get_global_rect()), "Transfer action remains on screen: " + button.text)
