class_name BattleController extends Node

# --- State ---

var session: BattleSession
var _config: BattleData
var _battle_id: int = 0
var _skills: Array[SkillData] = []
var _slots: Array[SkillSlotData] = []

# --- Lifecycle ---

func _ready() -> void:
	SB.answer_selected.connect(_on_answer_selected)
	SB.skill_use_requested.connect(_on_skill_use_requested)
	SB.restart_requested.connect(_on_restart_requested)
	SB.turn_presented.connect(_on_turn_presented)
	SB.challenge_selected.connect(_on_challenge_selected)

# --- Handlers ---

func _on_answer_selected(slot: int) -> void:
	if session == null or get_tree().paused:
		return
	var turn: BattleTurn = session.answer(slot)
	if turn == null:
		return
	Log.log_info(name, "Turn %d: %s → %s (%s)" % [turn.turn_id, turn.prompt,
		turn.selected_answer, "hit" if turn.is_correct else "blocked"])
	SB.turn_started.emit(turn)


func _on_skill_use_requested(slot: int) -> void:
	if session == null or get_tree().paused:
		return
	var action: BattleTurn = session.use_skill(slot)
	if action == null:
		return
	Log.log_info(name, "Applying skill: %s" % action.skills[0].skill.id)
	SB.turn_started.emit(action)


func _on_restart_requested() -> void:
	if _config != null:
		start(_config, _skills, _slots)


func _on_turn_presented(battle_id: int, action_id: int) -> void:
	if session == null or session.battle_id != battle_id or session.action_id != action_id:
		return
	if session.state != Constants.BattleState.RESOLVING:
		return
	session.finish_turn()
	SB.battle_changed.emit(session)
	if session.is_finished():
		Log.log_info(name, "Battle finished: %s" % Constants.BattleState.find_key(session.state))
		SB.battle_finished.emit(session)
	elif session.state == Constants.BattleState.AWAITING_ANSWER:
		SB.question_changed.emit(session)


func _on_challenge_selected(accepted: bool) -> void:
	if session == null or get_tree().paused or not session.choose_challenge(accepted):
		return
	SB.battle_changed.emit(session)
	SB.question_changed.emit(session)

# --- Public ---

func start(config: BattleData, skills: Array[SkillData] = [], slots: Array[SkillSlotData] = []) -> void:
	if config == null:
		Log.log_error(name, "Assign a BattleData .tres to this level.")
		return
	var errors: PackedStringArray = config.validate()
	if skills.size() != slots.size():
		errors.append("Each skill requires a slot rule.")
	for index: int in mini(skills.size(), slots.size()):
		if skills[index] == null or slots[index] == null or skills[index].slot == null:
			errors.append("Missing skill or slot.")
			continue
		errors.append_array(skills[index].validate())
		errors.append_array(slots[index].validate())
		if skills[index].slot.kind != slots[index].kind or slots[index].kind != index:
			errors.append("Skill does not fit this slot.")
	if not errors.is_empty():
		Log.log_error(name, "Invalid battle: %s" % "; ".join(errors))
		return
	_config = config
	_skills = skills.duplicate()
	_slots = slots.duplicate()
	_battle_id += 1
	session = BattleSession.new()
	session.start(config, _battle_id, -1, _skills, _slots)
	Log.log_info(name, "Starting battle: %s" % config.id)
	SB.battle_started.emit(config)
	SB.battle_changed.emit(session)
	SB.question_changed.emit(session)
