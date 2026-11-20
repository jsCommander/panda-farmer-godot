extends BaseSignalBus

# --- Signals ---

signal answer_selected(slot: int)
signal skill_use_requested(slot: int)
signal skill_preview_requested(slot: int)
signal restart_requested
signal battle_started
signal battle_changed(session: BattleSession)
signal question_changed(session: BattleSession)
signal turn_started(turn: BattleTurn)
signal turn_presented(battle_id: int, action_id: int)
signal battle_transition_presented(battle_id: int, transition_id: int, presentation_state: Constants.BattleState)
signal battle_finished(session: BattleSession)
signal audio_toggle_requested
signal audio_mute_changed(muted: bool)
signal map_requested
signal level_requested(id: String)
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
signal skill_presented(activation: SkillActivation)
signal coin_pickup_presented(origin: Vector2, amount: int)
signal player_health_presented(health: int)
signal player_stats_presented(defense: int)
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
		battle_changed,
		question_changed,
		turn_started,
		turn_presented,
		battle_transition_presented,
		battle_finished,
		audio_toggle_requested,
		audio_mute_changed,
		map_requested,
		level_requested,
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
		player_stats_presented,
		save_failed,
		save_export_requested,
		save_export_completed,
		save_import_preview_requested,
		save_import_previewed,
		save_import_requested,
		save_import_completed,
	]
