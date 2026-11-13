class_name BattleController extends Node

# --- State ---

var session: BattleSession
var _config: BattleData
var _battle_id: int = 0

# --- Lifecycle ---

func _ready() -> void:
	SB.answer_selected.connect(_on_answer_selected)
	SB.restart_requested.connect(_on_restart_requested)
	SB.turn_presented.connect(_on_turn_presented)

# --- Handlers ---

func _on_answer_selected(slot: int) -> void:
	if session == null:
		return
	var turn: BattleTurn = session.answer(slot)
	if turn == null:
		return
	Log.log_info(name, "Turn %d: %s → %s (%s)" % [turn.turn_id, turn.prompt,
		turn.selected_answer, "hit" if turn.is_correct else "blocked"])
	SB.turn_started.emit(turn)


func _on_restart_requested() -> void:
	if _config != null:
		start(_config)


func _on_turn_presented(battle_id: int, turn_id: int) -> void:
	if session == null or session.battle_id != battle_id or session.turns != turn_id:
		return
	if session.state != Constants.BattleState.RESOLVING:
		return
	session.finish_turn()
	SB.battle_changed.emit(session)
	if session.is_finished():
		Log.log_info(name, "Battle finished: %s" % Constants.BattleState.find_key(session.state))
		SB.battle_finished.emit(session)
	else:
		SB.question_changed.emit(session)

# --- Public ---

func start(config: BattleData) -> void:
	if config == null:
		Log.log_error(name, "Assign a BattleData .tres to this level.")
		return
	var errors: PackedStringArray = config.validate()
	if not errors.is_empty():
		Log.log_error(name, "Invalid battle: %s" % "; ".join(errors))
		return
	_config = config
	_battle_id += 1
	session = BattleSession.new()
	session.start(config, _battle_id)
	Log.log_info(name, "Starting battle: %s" % config.id)
	SB.battle_started.emit(config)
	SB.battle_changed.emit(session)
	SB.question_changed.emit(session)
