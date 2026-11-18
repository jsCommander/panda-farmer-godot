extends BaseSignalBus

# --- Signals ---

signal answer_selected(slot: int)
signal challenge_selected(accepted: bool)
signal restart_requested
signal battle_started(config: BattleData)
signal battle_changed(session: BattleSession)
signal question_changed(session: BattleSession)
signal turn_started(turn: BattleTurn)
signal turn_presented(battle_id: int, turn_id: int)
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
	Log.show_debug = false
	is_debug_mode = false
	super._ready()
