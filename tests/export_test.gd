extends Node

# --- Constants ---

const MATH_QUESTION_COUNTS: Dictionary[String, int] = {
	"forest_math": 8, "robots_math": 10, "ocean_math": 10, "space_math": 10, "numbers_power": 12,
}

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _output: String


# --- Lifecycle ---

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


# --- Private ---

func _run() -> void:
	_check(DR.loadout_skills().size() == 54 and DR.skills.size() == 89 and DR.skills.has("forest_spores")
		and DR.skill_effects.size() == 46 and DR.skill_effects.has("burn"),
		"All charged skills, monster skills and shared effects survive export")
	_check(DR.ordinary_attacks().size() == 4, "All four separately selected ordinary attacks survive export")
	_check(DR.items.size() == 51, "All common and five-zone equipment resources survive export")
	_check(DR.campaign != null and DR.campaign.validate().is_empty(), "Exported campaign validates")
	if DR.campaign == null:
		_finish()
		return
	var levels: Array[CampaignLevelData] = DR.campaign.all_levels()
	_check(levels.size() == 35, "All campaign locations survive export")
	var profile: StateFixture = StateFixture.new()
	profile.restore({}, DR.campaign, DR.skills, DR.items)
	for lesson: CampaignLevelData in DR.campaign.zones[0].levels.slice(0, 5):
		profile.campaign.level_ratings[lesson.id] = 2
	_check(profile.campaign.completed_levels(DR.campaign.zones[0]) == 5 and not profile.campaign.is_level_unlocked("pastures"),
		"Export cannot unlock a new zone from high ratings while earlier lessons are unfinished")
	for lesson: CampaignLevelData in DR.campaign.zones[0].levels.slice(5):
		profile.campaign.level_ratings[lesson.id] = 1
	_check(profile.campaign.is_level_unlocked("pastures"), "Export opens a zone once every earlier lesson and boss has a star")
	var scene: PackedScene = load(Constants.BATTLE_SCENE)
	for index: int in levels.size():
		var lesson: CampaignLevelData = levels[index]
		var config: BattleData = lesson.create_encounter()
		_check(config != null and config.validate().is_empty(), "Valid exported encounter: " + lesson.id)
		var expected_questions: int = MATH_QUESTION_COUNTS.get(lesson.id, 10 if lesson.is_boss else 8)
		_check(lesson.deck.question_entries().size() == expected_questions, "Questions survive binary resource conversion: " + lesson.id)
		if config == null or not config.validate().is_empty():
			continue
		var level: Node = scene.instantiate()
		level.battle = config
		level.record_rewards = false
		level.use_campaign_selection = false
		get_tree().root.add_child(level)
		var controller: BattleLevel = level
		_check(controller.session != null, "Battle actually starts: " + lesson.id)
		if controller.session != null:
			await _wait_for_answer(controller)
			await get_tree().process_frame
			await get_tree().process_frame
			_check_fighters(level, controller.session)
			var menu: Button = level.menu_button
			_check(menu.is_visible_in_tree() and not menu.disabled and menu.size.y >= 88,
				"Touch-sized menu button is available: " + lesson.id)
			var prompt: Label = level.ui.prompt_label
			_check(prompt.text == controller.session.entry.prompt, "HUD receives the real question: " + lesson.id)
			var progress: BattleProgress = level.ui.battle_progress
			_check(progress.total == (3 if lesson.is_boss else 9) and progress.completed == 0
				and progress.choices_after.is_empty() and not progress.choosing_challenge,
				"Nine packs or three boss forms survive export, without inter-wave choices: " + lesson.id)
			var progress_rect: Rect2 = progress.get_global_rect()
			_check(progress_rect.position.y <= 32 and progress_rect.end.y < level.ui.question_panel.get_global_rect().position.y,
				"Progress stays at the top, entirely above the question: " + lesson.id)
			for slot: int in controller.session.options.size():
				var button: Button = level.ui.answers.buttons[slot]
				_check(button.text == controller.session.options[slot].answer and not button.disabled
					and button.size.y >= 112 and button.focus_mode == Control.FOCUS_NONE
					and button.get_theme_stylebox("hover") == button.get_theme_stylebox("normal"),
					"Answer is touch-sized, clickable and has no misleading hover highlight: " + lesson.id)
			if not _output.is_empty() and (index == 0 or lesson.is_boss or lesson.id.ends_with("_gaps")):
				RenderingServer.force_draw(false)
				var screenshot: String = _output.path_join(lesson.id + ".png")
				_check(get_viewport().get_texture().get_image().save_png(screenshot) == OK, "Capture exported battle: " + lesson.id)
			if index == 0:
				await _check_pause_menu(level, controller)
				await _answer(controller, controller.session.options.find(controller.session.entry))
				var wrong: int = (controller.session.options.find(controller.session.entry) + 1) % controller.session.options.size()
				await _answer(controller, wrong)
		level.queue_free()
		await get_tree().process_frame
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	_finish()


func _check_fighters(level: Node, session: BattleSession) -> void:
	var config: BattleData = session.config
	var player: BattleFighter = level.get_node("Arena/Player")
	_check(player.visual.get_child_count() == 1, "Panda rig is instantiated: " + config.id)
	_check_textures(player.visual, config.id + " panda")
	for slot: int in 6:
		var enemy: BattleFighter = level.get_node("Arena/Enemy%d" % (slot + 1))
		_check(not enemy.clickable.input_pickable and not enemy.answer_button.visible, "Enemies cannot be selected: " + config.id)
		_check(enemy.visual.get_child_count() == 1, "Enemy rig is instantiated: " + config.id)
		_check_textures(enemy.visual, config.id + " enemy")
		var data: CombatantData = session.enemy_data(slot)
		if data.texture != null:
			var artwork: Sprite2D = enemy.visual.get_child(0).get_node("Artwork")
			var expected: Texture2D = data.defeated_texture if session.enemy_health[slot] == 0 and data.defeated_texture != null else data.texture
			_check(artwork.texture == expected, "Themed enemy artwork survives export: " + config.id)
		_check(enemy.visible == (session.enemy_health[slot] > 0), "Only living enemies and summoned helpers are visible: " + config.id)
	if not config.boss_phases.is_empty():
		_check(config.boss_phases.size() == 3 and config.waves == null, "A boss exports exactly three forms instead of ordinary packs: " + config.id)
		for phase: BossPhaseData in config.boss_phases:
			_check(not phase.helpers.is_empty() and phase.boss.texture != null and phase.boss.texture.get_width() > 0
				and phase.boss.defeated_texture != null and phase.boss.defeated_texture.get_width() > 0,
				"Each boss form exports helpers, normal artwork and its weakened pose: " + phase.boss.id)
	elif config.boss_texture != null:
		var boss: Sprite2D = level.get_node("Arena/BossBody")
		_check(not boss.visible and boss.texture != null and boss.texture.get_width() > 0, "Boss art loads but appears only in the final pack: " + config.id)


func _check_pause_menu(level: Node, controller: BattleLevel) -> void:
	var menu: Button = level.menu_button
	var manager: DialogManager = level.dialog_manager
	menu.pressed.emit()
	_check(get_tree().paused and manager.is_open, "On-screen menu opens the same modal pause as Escape")
	menu.pressed.emit()
	_check(manager.dialog_root.get_child_count() == 1, "Repeated menu press cannot stack pause dialogs")
	var previous: int = controller.session.turns
	SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
	_check(controller.session.turns == previous, "Pause prevents battle answers")
	var dialog: Node = manager.dialog_root.get_child(0)
	_check(dialog.get_node("Panel/Content/MapButton").visible and dialog.get_node("Panel/Content/RestartButton").visible,
		"Mobile pause provides map exit and restart")
	dialog.get_node("Panel/Content/ResumeButton").pressed.emit()
	_check(not get_tree().paused and not manager.is_open, "On-screen resume unpauses the battle")
	await get_tree().process_frame


func _check_textures(visual: Node, label: String) -> void:
	var sprites: Array[Node] = visual.find_children("*", "Sprite2D", true, false)
	var loaded: int = 0
	for node: Node in sprites:
		var sprite: Sprite2D = node as Sprite2D
		if sprite.texture != null and sprite.texture.get_width() > 0:
			loaded += 1
	var expected: int = 1 if visual.get_child(0) is IllustratedRig else 6
	_check(loaded >= expected, "Character textures are present: " + label)


func _answer(controller: BattleLevel, slot: int) -> void:
	var previous: int = controller.session.turns
	SB.answer_selected.emit(slot)
	_check(controller.session.turns == previous + 1, "Exported battle accepts an answer")
	await _wait_for_answer(controller)
	for button: Button in controller.ui.answers.buttons:
		_check(button.modulate == Color.WHITE and not button.has_focus(),
			"New question clears feedback from the previous answer")


func _wait_for_answer(controller: BattleLevel) -> void:
	var deadline: int = Time.get_ticks_msec() + 5000
	while controller.session.state != Constants.BattleState.AWAITING_ANSWER and Time.get_ticks_msec() < deadline:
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
