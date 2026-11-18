extends Node

# --- Constants ---

const CONFIG: BattleData = preload("res://game_data/battle/encounters/meadow.tres")
const LEVEL: PackedScene = preload("res://levels/battle/battle_level.tscn")
const MATH: LearningDeck = preload("res://tests/fixtures/math_deck.tres")

# --- State ---

var _checks: int = 0
var _failures: int = 0


# --- Lifecycle ---

func _ready() -> void:
	_run.call_deferred()


# --- Private ---

func _run() -> void:
	_test_content()
	_test_sampler()
	_test_hit_and_lock()
	_test_mistake_and_defeat()
	_test_victory_and_resources()
	_test_other_subject()
	await _test_level_integration()
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Battle tests: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % message)


func _session(seed_value: int = 10, config: BattleData = CONFIG) -> BattleSession:
	var session: BattleSession = BattleSession.new()
	var fixture: BattleData = config.duplicate()
	fixture.defeat_target = 0
	fixture.replenish_enemies = false
	fixture.waves = null
	fixture.hit_damage = 1
	fixture.enemies = []
	# Three neutral targets isolate this fixture from campaign roster changes.
	for enemy: CombatantData in config.enemies.slice(0, 3):
		var small_enemy: CombatantData = enemy.duplicate()
		small_enemy.max_health = 2
		small_enemy.attack = 1
		small_enemy.defense = 0
		small_enemy.skills = [DR.skills["basic_attack"]]
		fixture.enemies.append(small_enemy)
	session.start(fixture, 1, seed_value)
	return session


func _wrong_slot(session: BattleSession) -> int:
	for slot: int in session.options.size():
		if session.options[slot] != session.entry:
			return slot
	return -1


func _test_content() -> void:
	_check(CONFIG.validate().is_empty(), "Demo config validates")
	_check(CONFIG.deck.entries.size() == 8, "First zone has eight food words")
	var invalid: BattleData = CONFIG.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	invalid.deck.entries[1].answer = invalid.deck.entries[0].answer
	_check(not invalid.validate().is_empty(), "Ambiguous answers are rejected")
	invalid = CONFIG.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	invalid.enemies.clear()
	_check(not invalid.validate().is_empty(), "Empty enemy list is rejected")
	invalid = CONFIG.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	invalid.player = null
	_check(not invalid.validate().is_empty(), "Missing player is rejected")
	invalid = CONFIG.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	invalid.approach_duration = 0.0
	_check(not invalid.validate().is_empty(), "Zero animation duration is rejected")


func _test_sampler() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 35
	var sampler: QuestionSampler = QuestionSampler.new(CONFIG.deck, rng)
	var seen: Array[String] = []
	for index: int in CONFIG.deck.entries.size():
		seen.append(sampler.next_entry().id)
	var unique: Dictionary = {}
	for id: String in seen:
		unique[id] = true
	_check(unique.size() == CONFIG.deck.entries.size(), "Shuffle bag has no repeats")
	_check(sampler.next_entry().id != seen.back(), "Bag boundary has no immediate repeat")
	for seed_value: int in 100:
		var session: BattleSession = _session(seed_value)
		var words: Dictionary = {}
		var correct: int = 0
		for option: LearningEntry in session.options:
			words[option.answer] = true
			if option == session.entry:
				correct += 1
		_check(correct == 1 and words.size() == 3, "Exactly one correct unique answer (seed %d)" % seed_value)


func _test_hit_and_lock() -> void:
	var session: BattleSession = _session()
	var correct_slot: int = session.options.find(session.entry)
	var target: int = session.target_slot()
	var before: int = session.enemy_health[target]
	_check(session.answer(-1) == null and session.answer(3) == null, "Out-of-range input is rejected")
	var turn: BattleTurn = session.answer(correct_slot)
	_check(turn.is_correct, "Correct answer hits")
	_check(session.enemy_health[target] == before - session.config.hit_damage and turn.target_slot == target, "Correct answer damages the automatic target")
	_check(session.player_health == CONFIG.player.max_health, "Correct answer does not hurt panda")
	_check(session.answer(correct_slot) == null and session.turns == 1, "Double input is locked")
	session.finish_turn()
	_check(session.state == Constants.BattleState.AWAITING_ANSWER, "Next turn unlocks after presentation")
	session.finish_turn()
	_check(session.turns == 1, "Repeated completion does nothing")


func _test_mistake_and_defeat() -> void:
	var session: BattleSession = _session()
	var prompt: LearningEntry = session.entry
	var before: Array[int] = session.enemy_health.duplicate()
	var turn: BattleTurn = session.answer(_wrong_slot(session))
	_check(not turn.is_correct and session.enemy_health == before, "Block prevents enemy damage")
	_check(session.player_health == CONFIG.player.max_health - CONFIG.mistake_damage, "Mistake causes counter damage")
	_check(turn.expected_answer == prompt.answer, "Result teaches the correct pair")
	session.finish_turn()
	_check(session.entry == prompt, "Mistaken prompt is repeated")
	while not session.is_finished():
		session.answer(_wrong_slot(session))
		session.finish_turn()
	_check(session.state == Constants.BattleState.DEFEAT and session.player_health == 0, "Mistakes lead to defeat at zero HP")
	_check(session.answer(0) == null, "Post-defeat input is rejected")


func _test_victory_and_resources() -> void:
	# Runtime state must not live in shared Resources.
	var original_health: int = CONFIG.enemies[0].max_health
	var original_entry: String = CONFIG.deck.entries[0].answer
	var session: BattleSession = _session()
	while not session.is_finished():
		var slot: int = session.options.find(session.entry)
		session.answer(slot)
		session.finish_turn()
		_check(session.options.size() == 3, "Three answers remain independent of defeated enemies")
	_check(session.state == Constants.BattleState.VICTORY and session.turns == 6, "Six hits win demo battle")
	_check(session.correct_answers == 6 and session.player_health == 5, "Victory statistics are accurate")
	_check(CONFIG.enemies[0].max_health == original_health and CONFIG.deck.entries[0].answer == original_entry,
		"Shared .tres resources are unchanged")
	session.start(CONFIG, 2, 5)
	_check(session.turns == 0 and session.alive_count() == 1 and session.player_health == 5, "Restart resets entire wave session")
	_check(LearningUtils.accuracy(0, 0) == 0 and LearningUtils.accuracy(2, 3) == 67, "Accuracy handles zero and rounding")


func _test_other_subject() -> void:
	var config: BattleData = CONFIG.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	config.deck = MATH
	config.waves = null
	_check(config.validate().is_empty(), "Math deck validates without gameplay changes")
	var session: BattleSession = _session(22, config)
	_check(session.entry.prompt.contains("+") and session.entry.answer.is_valid_int(), "Questions are subject-independent")
	config.enemies.resize(1)
	session = _session(2, config)
	_check(session.options.size() == 3 and session.options.has(session.entry), "Single-enemy encounter still has three answers")


func _test_level_integration() -> void:
	var bus: Node = get_tree().root.get_node("SB")
	var config: BattleData = CONFIG.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	config.approach_duration = 0.01
	config.impact_duration = 0.01
	config.return_duration = 0.01
	config.feedback_duration = 0.01
	config.defeat_target = 0
	config.replenish_enemies = false
	config.waves = null
	config.hit_damage = 1
	config.enemies = _session().config.enemies
	for enemy: CombatantData in config.enemies:
		enemy.max_health = 2
	var level: Node2D = LEVEL.instantiate()
	level.battle = config
	level.use_campaign_selection = false
	level.use_profile_skills = false
	level.record_rewards = false
	get_tree().root.add_child(level)
	await get_tree().process_frame
	var controller: BattleLevel = level
	_check(controller.session != null, "Level starts independently without a GameManager")
	var hud: BattleUI = level.ui
	_check(hud.prompt_label.text == controller.session.entry.prompt,
		"HUD displays current prompt")
	var wrong: int = _wrong_slot(controller.session)
	var button: Button = hud.answers.buttons[wrong]
	button.pressed.emit()
	_check(controller.session.state == Constants.BattleState.RESOLVING, "Word button starts animated turn")
	bus.answer_selected.emit(wrong)
	_check(controller.session.turns == 1, "Controller ignores rapid duplicate choices")
	var previous_id: int = controller.session.battle_id
	bus.restart_requested.emit()
	bus.turn_presented.emit(previous_id, 1)
	_check(controller.session.turns == 0 and controller.session.battle_id != previous_id, "Mid-animation restart ignores stale completions")
	await get_tree().create_timer(0.2).timeout
	_check(controller.session.turns == 0 and controller.session.player_health == 5, "Killed animation cannot damage restarted battle")
	for index: int in 6:
		bus.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await get_tree().create_timer(0.2).timeout
	_check(controller.session.state == Constants.BattleState.VICTORY, "Full level reaches victory through presentation signals")
	_check(level.dialog_manager.current_dialog is BattleResultDialog and get_tree().paused,
		"Victory result opens through DialogManager and owns modal pause")
	bus.restart_requested.emit()
	for index: int in 5:
		bus.answer_selected.emit(_wrong_slot(controller.session))
		await get_tree().create_timer(0.25).timeout
	_check(controller.session.state == Constants.BattleState.DEFEAT, "Full level reaches defeat through animated blocks")
	_check(level.dialog_manager.current_dialog is BattleResultDialog and get_tree().paused,
		"Defeat result opens through the same dialog manager")
	bus.restart_requested.emit()
	_check(not level.dialog_manager.is_open and not get_tree().paused, "Restart closes the result dialog and restores pause")
	level.queue_free()
	await get_tree().process_frame
	level = LEVEL.instantiate()
	level.record_rewards = false
	get_tree().root.add_child(level)
	await get_tree().process_frame
	_check(level.session.turns == 0 and not level.has_node("BattleController"), "Fresh level owns its session without a controller node")
	level.queue_free()
	await get_tree().process_frame
