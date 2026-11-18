extends Node

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _output: String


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
	for lesson: CampaignLevelData in DR.campaign.all_levels():
		var config: BattleData = lesson.create_encounter()
		_check(config.validate().is_empty(), "Wave encounter validates: " + lesson.id)
		for tier: int in 3:
			var deck: LearningDeck = config.deck.difficulty(tier)
			_check(deck.validate(3).is_empty(), "Complete, unambiguous difficulty tier: %s/%d" % [lesson.id, tier])
			for entry: LearningEntry in deck.question_entries():
				var expression: Expression = Expression.new()
				var arithmetic: RegEx = RegEx.new()
				arithmetic.compile("^[0-9 +×−()]+$")
				if entry.answer.is_valid_int() and arithmetic.search(entry.prompt) != null and expression.parse(entry.prompt.replace("×", "*").replace("−", "-")) == OK:
					_check(str(expression.execute()) == entry.answer, "Authored arithmetic is correct: " + entry.prompt)
		for choices: int in 4:
			_test_battle(config, choices)
	_test_defeat_and_reset()
	await _test_ui()
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Pack tests: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_battle(config: BattleData, choices: int) -> void:
	var session: BattleSession = BattleSession.new()
	session.start(config, 1, 42, DR.campaign.default_skills, DR.campaign.skill_slots)
	_check(session.alive_count() == 1 and session.options.size() == 3 and session.hit_damage() == 5, "One enemy, three independent answers, five damage")
	var safety: int = 0
	var decisions: int = 0
	while not session.is_finished() and safety < 400:
		safety += 1
		if session.state == Constants.BattleState.CHOOSING_CHALLENGE:
			_check(session.packs_completed in [3, 6] and session.alive_count() == 0 and session.reward == null, "Choice happens only between completed groups of three")
			_check(session.answer(0) == null, "Questions cannot be answered during a challenge choice")
			var accepted: bool = (choices & (1 << decisions)) != 0
			var old_damage: int = session.hit_damage()
			var old_shield: int = session.shield
			var old_deck: LearningDeck = session.question_deck
			_check(session.choose_challenge(accepted), "Challenge choice succeeds once")
			_check(not session.choose_challenge(true), "Duplicate challenge choice cannot stack boosts or skip a pack")
			if accepted:
				_check(session.hit_damage() > old_damage and session.question_deck != old_deck
					and session.shield == mini(config.max_shield, old_shield + 1), "Accepting changes real questions, damage and shield")
			else:
				_check(session.hit_damage() == old_damage and session.question_deck == old_deck and session.shield == old_shield, "Declining preserves all existing power and difficulty")
			decisions += 1
			continue
		var pack: int = session.pack_index
		var old: Array[int] = session.enemy_health.duplicate()
		var target: int = session.target_slot()
		var turn: BattleTurn = session.answer(session.options.find(session.entry))
		var expected_damage: int = maxi(1, session.hit_damage() - session.enemy_data(target).defense)
		_check(turn.target_slot == target and turn.base_enemy_health[target] == maxi(0, old[target] - expected_damage), "Correct answer attacks first surviving enemy and respects its armor")
		_check(session.answer(0) == null, "Input locks during all combat presentation")
		_check(session.pack_index == pack, "No new pack spawns before presentation is complete")
		session.finish_turn()
		if session.pack_index != pack:
			_check(session.alive_count() == config.waves.sizes[session.pack_index], "Whole next pack arrives together")
		_check(session.options.size() == 3, "Always three unique answers, including with one or six enemies")
	_check(session.state == Constants.BattleState.VICTORY and session.packs_completed == 9 and decisions == 2, "All nine packs and both choices complete")
	_check(session.defeated_count == 33 and session.kill_coins_earned == 33 * config.coins_per_enemy, "Each of the 33 enemies pays exactly once")
	var stars: int = 1 + int((choices & 1) != 0) + int((choices & 2) != 0)
	_check(session.reward != null and session.reward.stars == stars, "Victory stars depend on accepted challenges, not perfect accuracy")
	_check(config.hit_damage == 5 and config.deck.difficulty(0) == config.deck, "No shared power or content resource is mutated")


func _test_defeat_and_reset() -> void:
	var config: BattleData = DR.campaign.zones[0].levels[0].create_encounter()
	var session: BattleSession = BattleSession.new()
	session.start(config, 1, 42)
	var health: Array[int] = session.enemy_health.duplicate()
	var turn: BattleTurn = session.answer((session.options.find(session.entry) + 1) % 3)
	_check(not turn.is_correct and session.enemy_health == health and session.player_health == 4, "Wrong answer hurts panda, not enemies")
	session.finish_turn()
	while not session.is_finished():
		session.answer((session.options.find(session.entry) + 1) % 3)
		session.finish_turn()
	_check(session.reward.stars == 0 and session.packs_completed == 0, "A defeat never awards challenge stars")
	session.start(config, 2, 42)
	_check(session.pack_index == 0 and session.challenges_taken == 0 and session.choices_made == 0
		and session.hit_damage() == 5 and session.shield == 0 and session.player_health == 5, "Restart resets every wave, challenge and boost")


func _test_ui() -> void:
	var level: Node = load(Constants.BATTLE_SCENE).instantiate()
	level.record_rewards = false
	level.use_campaign_selection = false
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var controller: BattleLevel = level
	var quick: BattleData = level.battle.duplicate()
	quick.approach_duration = 0.10
	quick.impact_duration = 0.10
	quick.return_duration = 0.10
	quick.feedback_duration = 0.10
	quick.skill_duration = 0.20
	quick.ultimate_duration = 0.30
	quick.status_tick_duration = 0.10
	controller.start(quick, PD.loadout(), DR.campaign.skill_slots)
	await _layout()
	var hud: BattleUI = level.ui
	var answers: BattleAnswers = hud.answers
	_check(answers.get_global_rect().position.y > hud.question_panel.get_global_rect().end.y, "Answers sit directly below question")
	for slot: int in 6:
		var enemy: BattleFighter = level.get_node("Arena/Enemy%d" % (slot + 1))
		_check(not enemy.clickable.input_pickable and not enemy.answer_button.visible, "No monster has an answer button or selectable body")
		_check(enemy.position == Vector2(950 + (slot % 3) * 350, 642 + floori(slot / 3.0) * 290), "Enemy slot belongs to the authored two-row, three-column grid")
	await _click_at(Vector2(950, 650))
	_check(controller.session.turns == 0, "Clicking the monster does not answer or select a target")
	await _capture("01-one-enemy")
	var wrong: int = (controller.session.options.find(controller.session.entry) + 1) % 3
	await _click(answers.buttons[wrong])
	await _resolved(controller)
	_check(controller.session.player_health == 4, "Wrong HUD answer triggers an animated counterattack")
	var captured: Dictionary = {}
	while not controller.session.is_finished():
		if controller.session.state == Constants.BattleState.CHOOSING_CHALLENGE:
			await _layout()
			var choice: BattleChallengeDialog = level.dialog_manager.current_dialog
			var old_damage: int = controller.session.hit_damage()
			_check(choice.visible and choice.get_node("Panel/Content/Warning").text.contains("Вопросы станут сложнее")
				and choice.get_node("%AttackValue").text == "%d → %d" % [old_damage, 7 if old_damage == 5 else 10]
				and choice.get_node("Panel/Content/Changes/Defense/Icon").texture != null
				and choice.get_node("%StarsValue").text == "%d → %d" % [1 + controller.session.challenges_taken, 2 + controller.session.challenges_taken],
				"Choice shows harder questions and icon-based damage, shield and victory stars")
			for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720)]:
				get_window().size = resolution
				await _layout()
				_check(hud.get_viewport().get_visible_rect().encloses(choice.get_node("Panel").get_global_rect()), "Challenge window and both choices fit the screen")
			await _capture("02-choice-%d" % controller.session.packs_completed)
			var menu: Button = choice.pause_button
			await _click(menu)
			_check(get_tree().paused, "Touch menu can pause even during a challenge choice")
			var manager: DialogManager = level.dialog_manager
			await _click(manager.dialog_root.get_child(0).get_node("Panel/Content/ResumeButton"))
			choice = manager.current_dialog
			await _click(choice.accept_button)
			_check(not manager.is_open and not get_tree().paused and controller.session.hit_damage() > old_damage,
				"Accept closes the managed dialog before granting the displayed boost")
			continue
		if not captured.has(controller.session.pack_index):
			captured[controller.session.pack_index] = true
			await _capture("03-pack-%d" % (controller.session.pack_index + 1))
		await _click(answers.buttons[controller.session.options.find(controller.session.entry)])
		await _resolved(controller)
	_check(hud.battle_progress.completed == 9 and controller.session.reward.stars == 3, "UI finishes nine packs and awards three stars despite the earlier mistake")
	await _click(level.dialog_manager.current_dialog.get_node("%PauseButton"))
	_check(get_tree().paused and level.dialog_manager.is_open, "Menu accepts a pointer tap over the result overlay")
	await _click(level.dialog_manager.current_dialog.get_node("Panel/Content/ResumeButton"))
	await _capture("04-three-star-victory")
	SB.restart_requested.emit()
	_check(not level.dialog_manager.is_open and not get_tree().paused
		and controller.session.hit_damage() == 5, "Restart clears battle dialogs and all boosts")
	# Exercise every authored question/answer length, not only the short demo words.
	for lesson: CampaignLevelData in DR.campaign.all_levels():
		for tier: int in 3:
			var deck: LearningDeck = lesson.deck.difficulty(tier)
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = 10
			controller.session._sampler = QuestionSampler.new(deck, rng)
			for question: LearningEntry in deck.question_entries():
				controller.session.entry = question
				controller.session.options = controller.session._sampler.answer_options(question)
				SB.question_changed.emit(controller.session)
				await _layout()
				for button: Button in answers.buttons:
					_check(button.get_global_rect().end.y <= 500.0,
						"Long answer stays above battle scene/status: %s/%d (%s; size %s)" % [lesson.id, tier, button.text, button.size])
				_check(hud.question_panel.get_global_rect().end.y < answers.get_global_rect().position.y,
					"Long prompt stays above answers: %s/%d" % [lesson.id, tier])
				var question_rect: Rect2 = hud.question_panel.get_global_rect()
				var menu_rect: Rect2 = level.menu_button.get_global_rect()
				_check(not question_rect.intersects(menu_rect)
					and is_equal_approx(question_rect.get_center().x, hud.get_viewport().get_visible_rect().get_center().x)
					and hud.battle_progress.get_global_rect().end.y < question_rect.position.y,
					"Every authored prompt stays centered below progress and clear of the menu: %s/%d" % [lesson.id, tier])
			if tier == 2 and lesson.id in ["meadow", "robots_boss", "space_quiz"]:
				await _capture("05-long-answers-" + lesson.id)
		var preview: BattleSession = BattleSession.new()
		preview.start(lesson.create_encounter(), 1, 42)
		preview.state = Constants.BattleState.CHOOSING_CHALLENGE
		preview.packs_completed = 3
		for tier: int in 2:
			preview.challenges_taken = tier
			var choice: BattleChallengeDialog = BattleLevel.CHALLENGE_DIALOG.instantiate()
			add_child(choice)
			choice.set_data(BattleText.challenge(preview))
			await _layout()
			_check(hud.get_viewport().get_visible_rect().encloses(choice.get_node("Panel").get_global_rect()),
				"Every challenge window fits with its actual example: %s/%d" % [lesson.id, tier])
			choice.queue_free()
	for zone: ZoneData in DR.campaign.zones:
		controller.start(zone.levels.back().create_encounter(), PD.loadout(), DR.campaign.skill_slots)
		controller.session.packs_completed = 8
		controller.session._next_pack()
		SB.battle_changed.emit(controller.session)
		_check(level.get_node("Arena/BossBody").visible and controller.session.alive_count() == 6,
			"Final boss pack has six grid targets: " + zone.id)
		await _capture("06-boss-" + zone.id)
	level.queue_free()
	await get_tree().process_frame


func _resolved(controller: BattleLevel) -> void:
	var deadline: int = Time.get_ticks_msec() + 5000
	while controller.session.state == Constants.BattleState.RESOLVING and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(controller.session.state != Constants.BattleState.RESOLVING, "Animation completes before next input")


func _layout() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _click(control: Control) -> void:
	await _click_at(control.get_global_transform_with_canvas() * (control.size * 0.5))


func _click_at(point: Vector2) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	get_viewport().push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	await get_tree().create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK, "Capture " + label)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
