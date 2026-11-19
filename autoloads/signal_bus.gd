extends BaseSignalBus

# --- Signals ---

signal answer_selected(slot: int)
signal skill_use_requested(slot: int)
signal skill_preview_requested(slot: int)
signal challenge_selected(accepted: bool)
signal restart_requested
signal battle_started(config: BattleData)
signal battle_changed(session: BattleSession)
signal question_changed(session: BattleSession)
signal turn_started(turn: BattleTurn)
signal turn_presented(battle_id: int, action_id: int)
signal boss_phase_presented(battle_id: int, phase_index: int, presentation_state: Constants.BattleState)
signal battle_finished(session: BattleSession)
signal audio_toggle_requested
signal audio_mute_changed(muted: bool)
signal map_requested
signal zone_requested(id: String)
signal level_requested(id: String)
signal shop_requested
signal loadout_requested
signal dev_console_requested
signal execute_dev_console_command(command: Constants.DevConsoleCommand)
signal dev_console_command_executed(command: Constants.DevConsoleCommand, error: Error)
signal profile_changed
signal cosmetic_purchase_requested(id: String)
signal cosmetic_equip_requested(id: String)
signal cosmetic_unequip_requested(slot: int)
signal skill_equip_requested(slot: int, id: String)
signal skill_purchase_requested(id: String)
signal skill_presented(activation: SkillActivation)
signal coin_pickup_presented(origin: Vector2, amount: int)
signal player_health_presented(health: int)
signal player_stats_presented(armor: int)
signal save_failed(reason: String)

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
		challenge_selected,
		restart_requested,
		battle_started,
		battle_changed,
		question_changed,
		turn_started,
		turn_presented,
		boss_phase_presented,
		battle_finished,
		audio_toggle_requested,
		audio_mute_changed,
		map_requested,
		zone_requested,
		level_requested,
		shop_requested,
		loadout_requested,
		dev_console_requested,
		execute_dev_console_command,
		dev_console_command_executed,
		profile_changed,
		cosmetic_purchase_requested,
		cosmetic_equip_requested,
		cosmetic_unequip_requested,
		skill_equip_requested,
		skill_purchase_requested,
		skill_presented,
		coin_pickup_presented,
		player_health_presented,
		player_stats_presented,
		save_failed,
	]
