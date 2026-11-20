extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	if OS.get_cmdline_user_args().has("--battle"):
		await _check_battle_guard()
		return
	PD.player.money = 135
	SD.music_volume = 0.31
	SD.sfx_volume = 0.63
	PD.campaign.owned_item_ids.append("sword")
	PD.player.equipment_slot("hand").item_id = "sword"
	PD.campaign.level_ratings["forest_nouns"] = 3
	PD.campaign.encountered_enemy_ids.append("forest_acorn")
	story.refresh_player()
	var path: String = story.save_fixture()
	if path.is_empty():
		await story.finish()
		return
	await story.open_map()
	SD.save_data(PD.serialize())
	var before: Dictionary = PD.serialize()
	var bytes: String = FileAccess.get_file_as_string(path)
	var dialog: SaveTransferDialog = await _open_section()
	await story.capture("export-section")
	var exported: String = path.trim_suffix(".json") + "_export.json"
	_write_fixture(exported, "{}")
	await _select_file(dialog, exported, true)
	var parsed: Dictionary = SD.read_import(exported)
	var prepared: Dictionary = SaveUtils.prepare_import(parsed.data, DR.player_template, DR.campaign, DR.items, DR.skills, DR.enemies)
	story.check(parsed.error.is_empty() and prepared.error.is_empty() and prepared.data == before, "Exported JSON contains exactly the wallet, purchases, slots, results and codex")
	story.check(dialog.feedback.text == "Сохранение экспортировано в JSON.", "The player sees export success")
	story.check(PD.serialize() == before and FileAccess.get_file_as_string(path) == bytes, "Export changes neither the live profile nor its save file")
	await story.capture("export-complete")
	# A rejected file must not replace the backup just exported by the player.
	var imported: String = path.trim_suffix(".json") + "_import.json"
	_write_fixture(imported, "{\"version\":8}")
	await _select_file(dialog, imported, false)
	story.check(dialog.feedback.visible and dialog.feedback.text.contains("Неизвестная версия") and not dialog.preview.visible,
		"A future save shows an error instead of a replace action")
	story.check(PD.serialize() == before and FileAccess.get_file_as_string(path) == bytes, "Rejected import leaves live and persisted progress intact")
	await story.capture("unsupported-version")
	var legacy: Dictionary = {"version": 5, "coins": 123, "owned_cosmetics": ["sword"],
		"equipped_cosmetics": {"1": "sword"}, "owned_skills": ["lightning", "heal", "meteor", "basic_attack"],
		"skill_slots": ["lightning", "heal", "meteor"], "ordinary_attack": "basic_attack",
		"stars": {"meadow": 3}, "last_level": "forest_adjectives", "encountered_enemies": {"forest_acorn": 1}}
	_write_fixture(imported, JSON.stringify(legacy))
	await _select_file(dialog, imported, false)
	story.check(dialog.preview.visible and dialog.summary.text.contains("V5 → V7"), "Import previews the detected version and required migration")
	story.check(PD.serialize() == before and FileAccess.get_file_as_string(path) == bytes, "Preview does not replace progress")
	await story.capture("legacy-import-confirmation")
	await story.click(dialog.cancel_button)
	story.check(not dialog.preview.visible and PD.serialize() == before, "Cancel preserves the original progress")
	await story.click(dialog.back_button)
	story.check(story.map.dialog_manager.current_dialog != null and get_tree().paused, "Back returns to the menu without losing modal pause")
	await story.click(story.map.dialog_manager.current_dialog.get_node("%ResumeButton") as Button)
	story.check(not get_tree().paused and story.map.menu_button.has_focus(), "Resume restores map input and focus")
	dialog = await _open_section()
	await _select_file(dialog, imported, false)
	if OS.get_cmdline_user_args().has("--failure-paths"):
		SD.save_path = path + ".missing/progress.json"
		await story.click(dialog.confirm_button)
		story.check(PD.serialize() == before and FileAccess.get_file_as_string(path) == bytes
			and dialog.feedback.text.contains("Не удалось сохранить импорт"), "A failed import write leaves both the live profile and original file intact")
		SD.save_path = path
	await story.click(dialog.confirm_button)
	await story.until(func() -> bool: return get_tree().current_scene != story.map, "Confirmed import rebuilds the map for the imported profile")
	story.map = get_tree().current_scene as BaseLevel
	story.check(story.map != null and not story.map.dialog_manager.is_open and not get_tree().paused, "Imported profile opens a playable map without a stale modal")
	story.check(PD.player.money == 123 and PD.campaign.owned_item_ids.has("sword")
		and PD.player.equipment_slot("hand").item_id == "sword" and PD.effective_stats.strength == 6, "V5 import restores wallet, purchase and equipped sword")
	story.check(PD.campaign.level_ratings["forest_nouns"] == 3 and PD.campaign.is_level_unlocked("forest_adjectives")
		and PD.player.skill_slot("attack").skill.id == "lightning" and PD.campaign.encountered_enemy_ids.has("forest_acorn"), "Migrated progress restores lesson results, assigned skill and codex")
	story.check(SD.read_progress_file(path).version == 7 and FileAccess.get_file_as_string(path + ".bak") == bytes,
		"Import writes V7 and keeps the previous progress as a backup")
	story.check(FileAccess.get_file_as_string(imported) == JSON.stringify(legacy), "Import never changes the source JSON")
	story.check(SD.music_volume == 0.31 and SD.sfx_volume == 0.63, "Import preserves device-local audio settings")
	await story.capture("imported-map")
	SD.enabled = false
	if FileAccess.file_exists(exported):
		story.check(DirAccess.remove_absolute(exported) == OK, "Remove only the exported fixture")
	story.check(DirAccess.remove_absolute(imported) == OK, "Remove only the imported fixture")
	await story.finish()


func _open_section() -> SaveTransferDialog:
	await story.click(story.map.menu_button)
	await story.click(story.map.dialog_manager.current_dialog.get_node("%SavesButton") as Button)
	var dialog: SaveTransferDialog = story.map.dialog_manager.current_dialog as SaveTransferDialog
	if story.check(dialog != null, "Menu opens the import/export section through DialogManager"):
		dialog.file_dialog.use_native_dialog = false
	return dialog


func _select_file(dialog: SaveTransferDialog, path: String, exporting: bool) -> void:
	dialog.file_dialog.current_dir = path.get_base_dir()
	if not story.check(dialog.file_dialog.current_dir == path.get_base_dir(), "The picker is confined to this story's existing fixture directory"):
		return
	await story.click(dialog.export_button if exporting else dialog.import_button)
	var picker: FileDialog = dialog.file_dialog
	if not story.check(picker.visible, "The real file picker opens"):
		return
	var input: LineEdit = picker.get_line_edit()
	input.clear()
	input.insert_text_at_caret(path.get_file())
	var submit: Button = picker.get_ok_button()
	submit.grab_focus()
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = KEY_SPACE
		event.pressed = pressed
		picker.push_input(event)
	await story.frames()
	for child: Node in picker.get_children(true):
		if child is ConfirmationDialog and (child as ConfirmationDialog).visible:
			var confirmation: ConfirmationDialog = child as ConfirmationDialog
			story.check(confirmation.visible, "Overwriting an existing export requires confirmation")
			confirmation.get_ok_button().grab_focus()
			for pressed: bool in [true, false]:
				var event: InputEventKey = InputEventKey.new()
				event.keycode = KEY_SPACE
				event.pressed = pressed
				confirmation.push_input(event)
			await story.frames()
	await story.until(func() -> bool: return not picker.visible, "Selecting the JSON file closes the file picker")


func _write_fixture(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if story.check(file != null, "Create only this story's external JSON fixture"):
		file.store_string(text)
		file.close()


func _check_battle_guard() -> void:
	await story.start_battle(DR.level_by_id("forest_nouns"))
	story.map = story.battle
	var before: Dictionary = PD.serialize()
	var dialog: SaveTransferDialog = await _open_section()
	story.check(dialog.import_button.disabled and dialog.battle_notice.visible and not dialog.export_button.disabled,
		"Battle menu allows exporting campaign progress but disables import")
	var error: Array[String] = []
	SB.save_import_completed.connect(func(message: String) -> void: error.append(message))
	SB.save_import_requested.emit(before)
	story.check(error.size() == 1 and error[0].contains("во время боя") and PD.serialize() == before,
		"The state owner rejects import during a battle even when the UI is bypassed")
	await story.capture("battle-import-disabled")
	await story.click(dialog.back_button)
	await story.click(story.map.dialog_manager.current_dialog.get_node("%ResumeButton") as Button)
	await story.battle_idle()
	story.check(story.battle.session.turns == 0, "Browsing save tools never advances or replaces the active attempt")
	await story.finish()
