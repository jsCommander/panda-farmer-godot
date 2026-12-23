class_name GameSignalBus extends BaseSignalBus

# --- Signals ---

signal answer_selected(slot: int)
signal skill_use_requested(slot: int)
signal skill_preview_requested(slot: int)
signal restart_requested
signal battle_started
signal music_requested(stream: AudioStream)
signal battle_changed(battle: BattleLevel)
signal question_changed(battle: BattleLevel)
signal answer_submitted(slot: int, correct: bool)
signal answer_pronunciation_requested(stream: AudioStream)
signal answer_pronunciation_finished
signal learning_progress_completed(progress: Dictionary)
signal learning_language_requested(language_id: String)
signal learning_language_completed(error: String)
signal combat_started(result: BattleSimulationResult)
signal battle_finished(battle: BattleLevel)
signal audio_toggle_requested
signal audio_mute_changed(muted: bool)
signal map_requested
signal level_requested(id: String)
signal zone_reveal_requested(zone: ZoneData)
signal zone_reveal_completed(id: String)
signal shop_requested
signal loadout_requested
signal dev_console_requested
signal execute_dev_console_command(command: Constants.DevConsoleCommand)
signal dev_console_command_executed(command: Constants.DevConsoleCommand, error: Error)
signal player_changed
signal item_purchase_requested(id: String, slot_id: String)
signal item_equip_requested(id: String, slot_id: String)
signal item_unequip_requested(slot_id: String)
signal skill_equip_requested(slot_id: String, id: String)
signal skill_purchase_requested(id: String, slot_id: String)
signal skill_presented(slot: int)
signal coin_pickup_presented(origin: Vector2, amount: int)
signal player_health_presented(health: int)
signal save_failed(reason: String)
signal save_export_requested(path: String)
signal save_export_completed(error: String)
signal save_import_preview_requested(path: String)
signal save_import_previewed(result: Dictionary)
signal save_import_requested(data: Dictionary)
signal save_import_completed(error: String)

# --- Lifecycle ---

func _ready() -> void:
	is_debug_mode = false
	super._ready()


# --- Private ---

func _get_debug_signals() -> Array[Signal]:
	# Explicit trace catalog: signals are emitted and connected by other systems.
	return [
		answer_selected,
		skill_use_requested,
		skill_preview_requested,
		restart_requested,
		battle_started,
		music_requested,
		battle_changed,
		question_changed,
		answer_submitted,
		answer_pronunciation_requested,
		answer_pronunciation_finished,
		learning_progress_completed,
		learning_language_requested,
		learning_language_completed,
		combat_started,
		battle_finished,
		audio_toggle_requested,
		audio_mute_changed,
		map_requested,
		level_requested,
		zone_reveal_requested,
		zone_reveal_completed,
		shop_requested,
		loadout_requested,
		dev_console_requested,
		execute_dev_console_command,
		dev_console_command_executed,
		player_changed,
		item_purchase_requested,
		item_equip_requested,
		item_unequip_requested,
		skill_equip_requested,
		skill_purchase_requested,
		skill_presented,
		coin_pickup_presented,
		player_health_presented,
		save_failed,
		save_export_requested,
		save_export_completed,
		save_import_preview_requested,
		save_import_previewed,
		save_import_requested,
		save_import_completed,
	]
