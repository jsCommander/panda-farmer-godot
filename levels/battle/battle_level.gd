class_name BattleLevel extends BaseLevel

# --- Constants ---

const CHALLENGE_DIALOG: PackedScene = preload("res://components/ui/dialog_battle_challenge/dialog_battle_challenge.tscn")
const RESULT_DIALOG: PackedScene = preload("res://components/ui/dialog_battle_result/dialog_battle_result.tscn")

# --- Exports ---

@export var battle: BattleData
@export var use_campaign_selection: bool = true
@export var use_profile_skills: bool = true
@export var record_rewards: bool = true
@export var use_profile_equipment: bool = true

# --- @onready ---

@onready var background: Sprite2D = %Background

# --- State ---

var session: BattleSession
var _config: BattleData
var _battle_id: int = 0
var _skills: Array[SkillData] = []
var _slots: Array[SkillSlotData] = []
var _zone_access: Array[bool] = []
var _dialog_session: BattleSession
var _leaving: bool = false

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	SB.answer_selected.connect(_on_answer_selected)
	SB.skill_use_requested.connect(_on_skill_use_requested)
	SB.restart_requested.connect(_on_restart_requested)
	SB.turn_presented.connect(_on_turn_presented)
	SB.boss_phase_presented.connect(_on_boss_phase_presented)
	SB.challenge_selected.connect(_on_challenge_selected)
	SB.map_requested.connect(_on_map_requested)
	SB.battle_finished.connect(_on_battle_finished)
	SB.battle_changed.connect(_on_battle_changed)
	var selected: CampaignLevelData = PD.selected_level() if use_campaign_selection else null
	if selected != null and not PD.profile.is_level_unlocked(selected.id, DR.campaign):
		_on_map_requested()
		return
	if selected != null:
		battle = selected.create_encounter()
	if use_profile_equipment and battle != null:
		battle = EquipmentUtils.apply(battle, PD.profile, DR.cosmetics)
	if battle != null and battle.background_texture != null:
		# Keep the scene's authored coverage, regardless of the source image size.
		var authored_size: Vector2 = background.texture.get_size() * background.scale
		background.texture = battle.background_texture
		background.scale = authored_size / background.texture.get_size()
	var skills: Array[SkillData] = []
	var slots: Array[SkillSlotData] = []
	if use_profile_skills:
		skills = PD.loadout()
		slots = DR.campaign.skill_slots
	start(battle, skills, slots)

# --- Handlers ---

func _on_map_requested() -> void:
	_leaving = true
	dialog_manager.close_dialog()
	AM.stop_battle_sfx()
	get_tree().change_scene_to_file.call_deferred(Constants.MAP_SCENE)


func _on_battle_finished(current: BattleSession) -> void:
	if current != session:
		return
	if record_rewards:
		PD.complete_battle(session, session.config.id)
	_show_battle_dialog()


func _on_battle_changed(current: BattleSession) -> void:
	if current != session:
		return
	if record_rewards:
		PD.record_encounters(session)
		PD.claim_enemy_coins(session, session.config.id)
	if session.state == Constants.BattleState.CHOOSING_CHALLENGE:
		_show_battle_dialog()


func _on_answer_selected(slot: int) -> void:
	if session == null or get_tree().paused or _leaving:
		return
	var turn: BattleTurn = session.answer(slot)
	if turn == null:
		return
	Log.log_info(name, "Turn %d: %s → %s (%s)" % [turn.turn_id, turn.prompt,
		turn.selected_answer, "hit" if turn.is_correct else "blocked"])
	SB.turn_started.emit(turn)


func _on_skill_use_requested(slot: int) -> void:
	if session == null or get_tree().paused or _leaving:
		return
	var action: BattleTurn = session.use_skill(slot)
	if action != null:
		Log.log_info(name, "Applying skill: %s" % action.skills[0].skill.id)
		SB.turn_started.emit(action)


func _on_restart_requested() -> void:
	if _config != null and not _leaving:
		start(_config, _skills, _slots)


func _on_turn_presented(battle_id: int, action_id: int) -> void:
	if session == null or session.battle_id != battle_id or session.action_id != action_id or _leaving:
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
	if session == null or get_tree().paused or _leaving or not session.choose_challenge(accepted):
		return
	SB.battle_changed.emit(session)
	SB.question_changed.emit(session)


func _on_boss_phase_presented(battle_id: int, phase_index: int, presentation_state: Constants.BattleState) -> void:
	if session == null or session.battle_id != battle_id or session.pack_index != phase_index or _leaving:
		return
	if session.state != presentation_state:
		return
	var advanced: bool = session.finish_boss_entry() if session.state == Constants.BattleState.BOSS_SUMMONING else session.advance_boss_phase()
	if not advanced:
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
	# Invalidate awaiting modal results before closing the old dialog.
	session = BattleSession.new()
	dialog_manager.close_dialog()
	_dialog_session = null
	_zone_access.clear()
	for index: int in DR.campaign.zones.size():
		_zone_access.append(PD.profile.is_zone_unlocked(index, DR.campaign))
	session.start(config, _battle_id, -1, _skills, _slots)
	Log.log_info(name, "Starting battle: %s" % config.id)
	SB.battle_started.emit(config)
	SB.battle_changed.emit(session)
	SB.question_changed.emit(session)

# --- Private ---

func _show_battle_dialog() -> void:
	var current: BattleSession = session
	if _dialog_session == current:
		return
	_dialog_session = current
	while is_inside_tree() and not _leaving and not _quitting and current == session:
		var choosing: bool = current.state == Constants.BattleState.CHOOSING_CHALLENGE
		if not choosing and not current.is_finished():
			break
		# An already-open pause/console keeps ownership until it closes.
		if dialog_manager.is_open:
			await dialog_manager.current_dialog.finished
			continue
		var data: Dictionary = BattleText.challenge(current) if choosing else BattleText.result(current, DR.campaign, PD.profile, _zone_access)
		var result: Dictionary = await open_modal(CHALLENGE_DIALOG if choosing else RESULT_DIALOG, data)
		if current != session or _leaving or _quitting:
			return
		if result.get("pause", false):
			await open_pause()
		elif choosing and result.has("accepted"):
			# DialogManager has already restored pause/focus and removed the dialog.
			SB.challenge_selected.emit(bool(result["accepted"]))
		elif result.get("map", false):
			SB.map_requested.emit()
			return
	if _dialog_session == current:
		_dialog_session = null
