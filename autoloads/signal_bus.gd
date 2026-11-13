extends BaseSignalBus

# --- Signals ---

signal answer_selected(slot: int)
signal restart_requested
signal battle_started(config: BattleData)
signal battle_changed(session: BattleSession)
signal question_changed(session: BattleSession)
signal turn_started(turn: BattleTurn)
signal turn_presented(battle_id: int, turn_id: int)
signal battle_finished(session: BattleSession)
signal audio_toggle_requested
signal audio_mute_changed(muted: bool)

# --- Lifecycle ---

func _ready() -> void:
	Log.show_debug = false
	is_debug_mode = false
	super._ready()
