extends Node

var _checks: int = 0
var _failures: int = 0
var _output: String


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	if not _output.is_empty():
		DirAccess.make_dir_recursive_absolute(_output)
	if SD.enabled:
		push_error("Run export checks with -- --test-profile to protect real saves.")
		get_tree().quit(1)
		return
	_run.call_deferred()


func _run() -> void:
	_check(DR.skills.size() == 11, "All skills survive export")
	_check(DR.cosmetics.size() == 8, "All cosmetic resources survive export")
	_check(DR.campaign != null and DR.campaign.validate().is_empty(), "Exported campaign validates")
	if DR.campaign == null:
		_finish()
		return
	var levels: Array[CampaignLevelData] = DR.campaign.all_levels()
	_check(levels.size() == 35, "All campaign locations survive export")
	var scene: PackedScene = load(Constants.BATTLE_SCENE)
	for index: int in levels.size():
		var lesson: CampaignLevelData = levels[index]
		var config: BattleData = lesson.create_encounter()
		_check(config != null and config.validate().is_empty(), "Valid exported encounter: " + lesson.id)
		_check(lesson.deck.question_entries().size() == (10 if lesson.is_boss else 8), "Questions survive binary resource conversion: " + lesson.id)
		if config == null or not config.validate().is_empty():
			continue
		var level: Node = scene.instantiate()
		level.battle = config
		level.record_rewards = false
		level.use_campaign_selection = false
		get_tree().root.add_child(level)
		var controller: BattleController = level.get_node("BattleController")
		_check(controller.session != null, "Battle actually starts: " + lesson.id)
		if controller.session != null:
			_check_fighters(level, config)
			var prompt: Label = level.get_node("CanvasLayer/BattleHud/QuestionPanel/PromptLabel")
			_check(prompt.text == controller.session.entry.prompt, "HUD receives the real question: " + lesson.id)
			for slot: int in controller.session.options.size():
				var button: Button = level.get_node("Arena/Enemy%d/AnswerButton" % (slot + 1))
				_check(button.text == controller.session.options[slot].answer and not button.disabled, "Answer is initialized and clickable: " + lesson.id)
			if not _output.is_empty() and (index == 0 or lesson.is_boss or lesson.id.ends_with("_gaps")):
				await RenderingServer.frame_post_draw
				var screenshot: String = _output.path_join(lesson.id + ".png")
				_check(get_viewport().get_texture().get_image().save_png(screenshot) == OK, "Capture exported battle: " + lesson.id)
			if index == 0:
				await _answer(controller, controller.session.options.find(controller.session.entry))
				var wrong: int = (controller.session.options.find(controller.session.entry) + 1) % controller.session.options.size()
				await _answer(controller, wrong)
		level.queue_free()
		await get_tree().process_frame
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	_finish()


func _check_fighters(level: Node, config: BattleData) -> void:
	var player: BattleFighter = level.get_node("Arena/Player")
	_check(player.visual.get_child_count() == 1, "Panda rig is instantiated: " + config.id)
	_check_textures(player.visual, config.id + " panda")
	for slot: int in config.enemies.size():
		var enemy: BattleFighter = level.get_node("Arena/Enemy%d" % (slot + 1))
		_check(enemy.visual.get_child_count() == 1, "Enemy rig is instantiated: " + config.id)
		if config.boss_texture == null:
			_check_textures(enemy.visual, config.id + " sheep")
	if config.boss_texture != null:
		var boss: Sprite2D = level.get_node("Arena/BossBody")
		_check(boss.visible and boss.texture != null and boss.texture.get_width() > 0, "Boss artwork is loaded: " + config.id)


func _check_textures(visual: Node, label: String) -> void:
	var sprites: Array[Node] = visual.find_children("*", "Sprite2D", true, false)
	var loaded: int = 0
	for node: Node in sprites:
		var sprite: Sprite2D = node as Sprite2D
		if sprite.texture != null and sprite.texture.get_width() > 0:
			loaded += 1
	_check(loaded >= 6, "Character textures are present: " + label)


func _answer(controller: BattleController, slot: int) -> void:
	var previous: int = controller.session.turns
	SB.answer_selected.emit(slot)
	_check(controller.session.turns == previous + 1, "Exported battle accepts an answer")
	var deadline: int = Time.get_ticks_msec() + 5000
	while controller.session.state == Constants.BattleState.RESOLVING and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(controller.session.state == Constants.BattleState.AWAITING_ANSWER, "Combat presentation finishes and unlocks input")


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + description)


func _finish() -> void:
	print("Export smoke tests: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)
