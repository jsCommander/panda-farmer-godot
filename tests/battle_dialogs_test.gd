extends Node

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _output: String = ""

# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile to protect real saves.")
		get_tree().quit(1)
		return
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	if not _output.is_empty():
		DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()

# --- Private ---

func _run() -> void:
	PD.visit_level(DR.campaign.zones[0].levels[0].id)
	var profile_before: Dictionary = PD.serialize()
	var level: BattleLevel = _level()
	var manager: DialogManager = level.dialog_manager
	var hud: BattleUI = level.ui
	_check(not level.has_node("BattleController") and level.session != null,
		"The independent level owns and starts its session without a controller scene")
	_check(not level.has_node("BattleClock") and hud.get_node_or_null("%LevelTimePanel") == null,
		"The rejected whole-level clock and its HUD panel are removed, not just hidden")
	_check(hud.get_node("BattleOverlays").get_child_count() == 2,
		"BattleUI contains only progress and the skill hand, not embedded modal scenes")
	level.menu_button.grab_focus()
	await _finish_pack(level, 2)
	_check(not manager.is_open and not get_tree().paused and level.session.packs_completed == 3,
		"The third pack continues directly, without an upgrade/challenge modal")
	level.open_pause()
	var pause: BaseDialog = manager.current_dialog
	var turns: int = level.session.turns
	level.session.charges[0] = 4
	for repeat: int in 3:
		SB.battle_changed.emit(level.session)
	_check(manager.current_dialog == pause and manager.dialog_root.get_child_count() == 1,
		"Repeated battle updates cannot replace or stack the ordinary pause dialog")
	SB.answer_selected.emit(0)
	SB.skill_use_requested.emit(0)
	SB.challenge_selected.emit(true)
	_check(level.session.turns == turns and level.session.charges[0] == 4 and level.session.choices_made == 0,
		"Modal pause rejects answers, skills and obsolete challenge requests")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768)]:
		get_window().size = resolution
		await _layout()
		_check(get_viewport().get_visible_rect().encloses(pause.get_node("Panel").get_global_rect()),
			"The ordinary pause stays on-screen at " + str(resolution))
	get_window().size = Vector2i(1280, 720)
	await _layout()
	await _capture("01-managed-pause")
	await _click(pause.get_node("%ResumeButton"))
	_check(not manager.is_open and not get_tree().paused and level.session.choices_made == 0 and level.session.hit_damage() == 5,
		"Resume restores play without a hidden attack or shield bonus")
	_check(level.menu_button.has_focus(), "Closing pause restores the previous HUD focus")
	await _finish_pack(level, 5)
	_check(not manager.is_open and level.session.packs_completed == 6, "The sixth pack also continues without a decision")
	_escape()
	await _layout()
	_check(manager.is_open and not manager.current_dialog is BattleChallengeDialog and manager.dialog_root.get_child_count() == 1,
		"Escape opens only the existing pause dialog")
	await _click(manager.current_dialog.get_node("%ResumeButton"))
	_check(not manager.is_open and level.session.choices_made == 0 and not get_tree().paused,
		"Resume cannot reopen an obsolete inter-wave decision")
	await _finish_pack(level, 8)
	_check(manager.current_dialog is BattleResultDialog and get_tree().paused,
		"Final victory opens a result dialog through the same manager")
	var result: BattleResultDialog = manager.current_dialog
	_check(result.title_label.text == "Победа!" and result.stars.value == 3
		and result.reward_label.text == str(level.session.reward.coins + level.session.reward.enemy_coins),
		"The result preserves the real victory, stars and reward values")
	SB.battle_finished.emit(level.session)
	_check(manager.current_dialog == result and manager.dialog_root.get_child_count() == 1,
		"Duplicate completion cannot create another result dialog")
	await _capture("02-managed-victory")
	await _click(result.pause_button)
	await _click(manager.current_dialog.get_node("%ResumeButton"))
	_check(manager.current_dialog is BattleResultDialog and get_tree().paused,
		"The result's touch menu uses the ordinary pause and returns to the result")
	await _click(manager.current_dialog.get_node("%PauseButton"))
	await _click(manager.current_dialog.get_node("%RestartButton"))
	_check(not manager.is_open and not get_tree().paused and level.session.turns == 0,
		"Restart from the result's pause removes both old dialogs and resets the level session")
	await _finish_pack(level, 2)
	level.open_pause()
	pause = manager.current_dialog
	SB.restart_requested.emit()
	pause.close_dialog({"accepted": true})
	_check(level.session.choices_made == 0 and not manager.is_open and not get_tree().paused,
		"Restart invalidates the old pause result, including late callbacks")
	# A completion arriving while another modal owns the manager must wait, not replace it.
	level.session.packs_completed = 8
	level.session.enemy_health.assign([1, 0, 0, 0, 0, 0])
	SB.answer_selected.emit(level.session.options.find(level.session.entry))
	level.open_pause()
	pause = manager.current_dialog
	SB.turn_presented.emit(level.session.battle_id, level.session.action_id)
	_check(manager.current_dialog == pause and level.session.state == Constants.BattleState.VICTORY,
		"A pending result cannot replace an already-open pause dialog")
	await _layout()
	await _click(pause.get_node("%ResumeButton"))
	_check(manager.current_dialog is BattleResultDialog and get_tree().paused,
		"The waiting result opens only after the previous modal closes")
	level.queue_free()
	await _layout()
	_check(not get_tree().paused, "Deleting a level during a result restores the manager's previous pause state")
	level = _level()
	manager = level.dialog_manager
	level.session.player_health = 1
	SB.answer_selected.emit((level.session.options.find(level.session.entry) + 1) % 3)
	_check(await _wait_for(func() -> bool: return level.session.is_finished()), "A real lethal answer reaches defeat")
	result = manager.current_dialog
	_check(result.title_label.text == "Попробуем ещё?" and result.stars.value == 0,
		"Defeat uses the same result view with the ordinary defeat data")
	await _capture("03-managed-defeat")
	await _click(result.retry_button)
	_check(not manager.is_open and not get_tree().paused and level.session.turns == 0
		and level.session.state == Constants.BattleState.AWAITING_ANSWER,
		"The visible retry action restarts through the level, without reopening a stale result")
	level.session.player_health = 1
	SB.answer_selected.emit((level.session.options.find(level.session.entry) + 1) % 3)
	_check(await _wait_for(func() -> bool: return level.session.is_finished()), "The retried battle can finish normally")
	result = manager.current_dialog
	await _click(result.continue_button)
	_check(await _wait_for(func() -> bool: return get_tree().current_scene != null and get_tree().current_scene.name == "WorldMap"),
		"Continue closes the managed result and returns to the map")
	_check(not get_tree().paused and PD.serialize() == profile_before,
		"Dialogs never mutate the profile, and the next scene starts unpaused")
	get_tree().current_scene.queue_free()
	await _layout()
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Battle dialogs: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _level() -> BattleLevel:
	var level: BattleLevel = load(Constants.BATTLE_SCENE).instantiate()
	level.use_campaign_selection = false
	level.use_profile_skills = false
	level.use_profile_equipment = false
	level.record_rewards = false
	level.battle = DR.campaign.zones[0].levels[0].create_encounter()
	level.battle.approach_duration = 0.01
	level.battle.impact_duration = 0.01
	level.battle.return_duration = 0.01
	level.battle.feedback_duration = 0.01
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	level.start(level.battle, StateFixture.default_skills(), DR.player_template.skill_slots)
	return level


func _finish_pack(level: BattleLevel, completed: int) -> void:
	level.session.packs_completed = completed
	level.session.enemy_health.assign([1, 0, 0, 0, 0, 0])
	SB.battle_changed.emit(level.session)
	SB.answer_selected.emit(level.session.options.find(level.session.entry))
	_check(await _wait_for(func() -> bool: return level.session.state != Constants.BattleState.RESOLVING),
		"The real presentation completes the prepared pack")
	await _layout()


func _click(control: Control) -> void:
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		get_viewport().push_input(event, true)
	await _layout()


func _escape() -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	get_viewport().push_input(event, true)


func _layout() -> void:
	for frame: int in 3:
		await get_tree().process_frame


func _wait_for(predicate: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + 3000
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return predicate.call()


func _capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK, "Capture " + label)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
