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
	session.start(config, 1, 42, StateFixture.default_skills(), DR.player_template.skill_slots)
	var phased: bool = not config.boss_phases.is_empty()
	_check(session.alive_count() == (config.boss_phases[0].helpers.size() + 1 if phased else 1)
		and session.options.size() == 3 and session.hit_damage() == 5, "Opening group, three independent answers, five base damage")
	var safety: int = 0
	var hit_bound: int = 0
	if phased:
		for phase: BossPhaseData in config.boss_phases:
			hit_bound += ceili(float(phase.boss.max_health) / maxi(1, config.hit_damage - phase.boss.defense)) + 2
			for helper: CombatantData in phase.helpers:
				hit_bound += ceili(float(helper.max_health) / maxi(1, config.hit_damage - helper.defense))
	else:
		for size: int in config.waves.sizes:
			for index: int in size:
				var enemy: CombatantData = config.enemies[index % config.enemies.size()]
				hit_bound += ceili(float(enemy.max_health) / maxi(1, config.hit_damage - enemy.defense))
	while not session.is_finished() and safety <= hit_bound:
		safety += 1
		if session.state == Constants.BattleState.BOSS_SUMMONING:
			_check(session.answer(0) == null and session.finish_boss_entry(), "Answers wait until the boss helper entrance completes")
			continue
		if session.state == Constants.BattleState.BOSS_TRANSITION:
			_check(session.answer(0) == null and session.advance_boss_phase(), "Clearing the whole group advances the boss form")
			continue
		_check(not session.choose_challenge((choices & (1 << (session.pack_index % 2))) != 0)
			and session.hit_damage() == 5 and session.shield == 0 and session.question_deck == config.deck,
			"Obsolete accept/decline requests cannot change power, shield or question difficulty")
		var pack: int = session.pack_index
		var old: Array[int] = session.enemy_health.duplicate()
		var target: int = session.target_slot()
		var turn: BattleTurn = session.answer(session.options.find(session.entry))
		var expected_damage: int = maxi(1, session.hit_damage() - session.enemy_data(target).defense)
		_check(turn.target_slot == target and turn.base_enemy_health[target] == maxi(0, old[target] - expected_damage), "Correct answer attacks first surviving enemy and respects its armor")
		_check(session.answer(0) == null, "Input locks during all combat presentation")
		_check(session.pack_index == pack, "No new pack spawns before presentation is complete")
		session.finish_turn()
		if session.pack_index != pack and not phased:
			_check(session.alive_count() == config.waves.sizes[session.pack_index], "Whole next pack arrives together")
		_check(session.options.size() == 3, "Always three unique answers, including with one or six enemies")
	_check(session.state == Constants.BattleState.VICTORY and session.packs_completed == (3 if phased else 9)
		and session.choices_made == 0, "All nine packs or three boss forms complete without inter-wave choices")
	var enemies: int = 33
	if phased:
		enemies = 0
		for phase: BossPhaseData in config.boss_phases:
			enemies += phase.helpers.size() + 1
	_check(session.defeated_count == enemies and session.kill_coins_earned == (enemies - (2 if phased else 0)) * config.coins_per_enemy,
		"Each helper pays once; three forms count as three defeats but the same boss pays only on its final defeat")
	_check(session.reward != null and session.reward.stars == 3, "Perfect accuracy earns three stars independently of time and obsolete challenge requests")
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
	controller.start(quick, PD.loadout(), DR.player_template.skill_slots)
	await _layout()
	var hud: BattleUI = level.ui
	var answers: BattleAnswers = hud.answers
	_check(answers.get_global_rect().position.y > hud.question_panel.get_global_rect().end.y, "Answers sit directly below question")
	for slot: int in 6:
		var enemy: BattleFighter = level.get_node("Arena/Enemy%d" % (slot + 1))
		_check(not enemy.clickable.input_pickable and not enemy.answer_button.visible, "No monster has an answer button or selectable body")
		_check(enemy.home_position == Vector2(950 + floori(slot / 2.0) * 350, 642 + (slot % 2) * 290),
			"Enemy slots fill the left column top-to-bottom, then the middle and right columns, including during entrance")
	await _click_at(Vector2(950, 650))
	_check(controller.session.turns == 0, "Clicking the monster does not answer or select a target")
	await _capture("01-one-enemy")
	var wrong: int = (controller.session.options.find(controller.session.entry) + 1) % 3
	await _click(answers.buttons[wrong])
	await _resolved(controller)
	_check(controller.session.player_health == 4, "Wrong HUD answer triggers an animated counterattack")
	var captured: Dictionary = {}
	while not controller.session.is_finished():
		if not captured.has(controller.session.pack_index):
			captured[controller.session.pack_index] = true
			_check_pack_formation(controller)
			_check(not level.dialog_manager.is_open and controller.session.hit_damage() == 5
				and controller.session.question_deck == quick.deck, "The next wave starts without a modal or hidden stat/deck boost")
			if controller.session.packs_completed in [3, 6]:
				level.open_pause()
				await _layout()
				_check(get_tree().paused, "The existing pause remains available between ordinary packs")
				await _click(level.dialog_manager.current_dialog.get_node("%ResumeButton"))
				_check(not level.dialog_manager.is_open and not get_tree().paused, "Resume returns directly to the same pack")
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
	for zone: ZoneData in DR.campaign.zones:
		controller.start(zone.levels.back().create_encounter(), PD.loadout(), DR.player_template.skill_slots)
		await _resolved(controller)
		_check(not level.get_node("Arena/BossBody").visible and controller.session.config.boss_phases.size() == 3
			and controller.session.alive_count() == controller.session.config.boss_phases[0].helpers.size() + 1,
			"Each boss starts as one full-body form with its own real helpers: " + zone.id)
		await _capture("06-boss-" + zone.id)
	controller.start(quick, PD.loadout(), DR.player_template.skill_slots)
	await _layout()
	_check_pack_formation(controller)
	_check(level.get_node("Arena/Enemy5").home_position == Vector2(1650, 642),
		"Returning from a boss restores the ordinary column formation, including the boss's reused slot")
	level.queue_free()
	await get_tree().process_frame


func _check_pack_formation(level: BattleLevel) -> void:
	var count: int = level.session.config.waves.sizes[level.session.pack_index]
	for slot: int in 6:
		var enemy: BattleFighter = level.get_node("Arena/Enemy%d" % (slot + 1))
		_check(enemy.visible == (slot < count), "Each new wave fills consecutive column slots without gaps: " + str(count))
		if slot < count:
			_check(enemy.home_position == Vector2(950 + floori(slot / 2.0) * 350, 642 + (slot % 2) * 290),
				"A wave completes each vertical pair before starting the next column: " + str(count))
	_check(level.session.target_slot() == 0, "A new column-filled wave still targets the first living slot")


func _resolved(controller: BattleLevel) -> void:
	var deadline: int = Time.get_ticks_msec() + 5000
	while controller.session.state in [Constants.BattleState.RESOLVING, Constants.BattleState.BOSS_SUMMONING,
			Constants.BattleState.BOSS_TRANSITION] and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(controller.session.state not in [Constants.BattleState.RESOLVING, Constants.BattleState.BOSS_SUMMONING,
		Constants.BattleState.BOSS_TRANSITION], "Animation completes before next input")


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
	# Occluded macOS test windows may stop presenting; explicitly draw the real viewport.
	RenderingServer.force_draw(false)
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK, "Capture " + label)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
