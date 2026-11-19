extends Node

# --- State ---

var _output: String
var _checks: int = 0
var _failures: int = 0


# --- Lifecycle ---

func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	if _output.is_empty() or SD.enabled or DisplayServer.get_name() == "headless":
		push_error("Use graphical Godot with -- --test-profile --output=/absolute/directory")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


# --- Private ---

func _run() -> void:
	var map: Node = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await get_tree().create_timer(0.2).timeout
	await _capture("01-map")
	# Preview the previous-zone completion gate without a long trip across the island.
	map._selected = DR.campaign.zones[1].levels[0]
	map._show_card()
	var card: Control = map.map_ui.level_card.get_node("LevelCard")
	_check(card.get_node("Content/UnlockLabel").text.contains("0/7"), "The closed zone explains its completion gate")
	_check(not card.get_node("Content/LevelDescription").visible, "The closed zone conceals its description")
	await _capture("01-zone-completion-gate")
	for lesson: CampaignLevelData in DR.campaign.zones[0].levels.slice(0, 5):
		PD.campaign.level_ratings[lesson.id] = 2
	StateFixture.refresh_live()
	_check(not card.get_node("Content/PlayButton").visible, "Incomplete zones cannot start a battle")
	_check(card.get_node("Content/UnlockLabel").text.contains("5/7"), "The gate counts completed levels, not total stars")
	await _capture("01-enough-stars-missing-levels")
	PD.restore({})
	StateFixture.refresh_live()
	map.map_ui.level_card.close_button.pressed.emit()
	map.ui.get_node("%ShopButton").pressed.emit()
	var shop: BaseDialog = map.dialog_manager.current_dialog
	await _capture("02-shop")
	# In-memory test wallet only; real saves are disabled by --test-profile.
	PD.player.money = 300
	StateFixture.refresh_live()
	SB.item_purchase_requested.emit("farmer_hat", "head")
	SB.item_purchase_requested.emit("sword", "hand")
	await _capture("03-wardrobe")
	shop.select_tab(1)
	var loadout: SkillLoadout = shop.get_node("%LoadoutPanel")
	await _capture("04-attack-shop")
	SB.skill_purchase_requested.emit("lightning", "attack")
	loadout.slots[1].pressed.emit()
	await _capture("04-support-shop")
	SB.skill_purchase_requested.emit("shield", "support")
	SB.skill_equip_requested.emit("support", "heal")
	loadout.slots[2].pressed.emit()
	await _capture("04-ultimate-shop")
	shop.close_button.pressed.emit()
	map.map_canvas._islands[0]._markers[0].pressed.emit()
	while not map.map_ui.is_level_preview_visible() or map._travelling:
		await get_tree().process_frame
	await _capture("04-location-card")
	map.map_ui.level_card.play_button.pressed.emit()
	await _scene_ready()
	var level: Node = get_tree().current_scene
	_check(level.name == "BattleLevel", "The explicit play action enters battle")
	var quick: BattleData = level.battle.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	var controller: BattleLevel = level
	controller.start(quick, PD.loadout(), DR.player_template.skill_slots)
	await _capture("05-battle")
	# A real support activation with no correct answers at all.
	for mistake: int in 3:
		var wrong: int = -1
		for slot: int in controller.session.options.size():
			if controller.session.options[slot] != controller.session.entry:
				wrong = slot
		SB.answer_selected.emit(wrong)
		await SB.turn_presented
	SB.skill_use_requested.emit(1)
	await SB.skill_presented
	await get_tree().create_timer(quick.skill_duration * 0.5).timeout
	await _capture("06-manual-support")
	await SB.turn_presented
	for combo: int in range(1, 7):
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
		if combo in [4, 6]:
			SB.skill_use_requested.emit(0 if combo == 4 else 2)
			await SB.skill_presented
			var duration: float = quick.skill_duration if combo == 4 else quick.ultimate_duration
			await get_tree().create_timer(duration * 0.5).timeout
			await _capture("06-attack" if combo == 4 else "06-ultimate")
			await SB.turn_presented
	while not controller.session.is_finished():
		if controller.session.state == Constants.BattleState.CHOOSING_CHALLENGE:
			level.dialog_manager.close_dialog({"accepted": true})
			continue
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
	await _capture("07-reward")
	_check(PD.campaign.is_level_unlocked("forest_adjectives"), "Imperfect win opens next lesson")
	# A perfect replay improves best stars, but is not required to advance.
	SB.restart_requested.emit()
	while not controller.session.is_finished():
		if controller.session.state == Constants.BattleState.CHOOSING_CHALLENGE:
			level.dialog_manager.close_dialog({"accepted": true})
			continue
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
	SB.map_requested.emit()
	await _scene_ready()
	await _capture("08-map-unlocked")
	await _capture_new_lessons()
	# Render every visual variant, not only the three equipped skills.
	var effect: SkillEffect = load("res://components/effects/skill_effect.tscn").instantiate()
	get_tree().current_scene.add_child(effect)
	var targets: Array[Vector2] = [Vector2(850, 700), Vector2(1160, 700), Vector2(1470, 700)]
	for skill: SkillData in DR.loadout_skills():
		effect.play(skill, Vector2(350, 650), targets, 0.2)
		await get_tree().create_timer(0.12).timeout
		await RenderingServer.frame_post_draw
	get_tree().current_scene.queue_free()
	await get_tree().process_frame
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Campaign visual: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _capture_new_lessons() -> void:
	# Replace the map: its UI would otherwise cover the battle arena.
	get_tree().current_scene.queue_free()
	await get_tree().process_frame
	var level: Node = load(Constants.BATTLE_SCENE).instantiate()
	level.record_rewards = false
	level.use_campaign_selection = false
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var controller: BattleLevel = level
	for zone: ZoneData in DR.campaign.zones:
		var lesson: CampaignLevelData = DR.level_by_id(zone.id + "_gaps")
		controller.start(lesson.create_encounter(), PD.loadout(), DR.player_template.skill_slots)
		await _capture("09-" + lesson.id)
		var progress: BattleProgress = level.ui.battle_progress
		_check(progress.total == 9 and progress.completed == 0, "The context lesson starts with empty progress")
		_check(not progress.get_global_rect().intersects(level.ui.question_panel.get_global_rect()), "Progress does not overlap the question")
		_check(progress.get_global_rect().end.y < level.ui.question_panel.get_global_rect().position.y, "Progress stays above the question")
		_check(not level.menu_button.get_global_rect().intersects(level.ui.question_panel.get_global_rect()), "The menu does not overlap the question")
		_check(level.ui.prompt_label.text.contains("___"), "The context question includes its blank")
		for index: int in controller.session.options.size():
			_check(level.ui.answers.buttons[index].text == controller.session.options[index].answer, "Visible answers match the current question")
		controller.start(zone.levels.back().create_encounter(), PD.loadout(), DR.player_template.skill_slots)
		if not controller.session.config.boss_phases.is_empty():
			await get_tree().create_timer(1.0).timeout
			await _capture("10-" + zone.id + "-boss")
			var boss_art: Sprite2D = level.get_node("Arena/Enemy5/Visual").get_child(0).get_node("Artwork")
			_check(boss_art.texture == controller.session.config.boss_phases[0].boss.texture, "The authored boss form is rendered")
			continue
		# Preview the final boss formation without playing the entire battle again.
		controller.session.packs_completed = 8
		controller.session._next_pack()
		SB.battle_changed.emit(controller.session)
		await _capture("10-" + zone.id + "-boss")
		for slot: int in 3:
			var part: Sprite2D = level.get_node("Arena/Enemy%d/Visual" % (slot + 1)).get_child(0).get_node("Artwork")
			_check(part.texture == controller.session.config.boss_enemies[slot].texture, "The authored boss formation is rendered")
	var loadout: Array[SkillData] = [DR.skills["poison"], DR.skills["heal"], DR.skills["ice"]]
	controller.start(_status_encounter(), loadout, DR.player_template.skill_slots)
	for answer: int in 6:
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
		if answer in [3, 5]:
			SB.skill_use_requested.emit(0 if answer == 3 else 2)
			await SB.turn_presented
	_check(controller.session.freeze_charges > 0 and controller.session.enemy_poison_turns.has(1), "Poison and freeze remain visible on living targets")
	await _capture("11-poison-and-freeze")
	controller.start(_status_encounter(), StateFixture.default_skills(), DR.player_template.skill_slots)
	for answer: int in 4:
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
	SB.skill_use_requested.emit(0)
	await SB.turn_presented
	_check(controller.session.enemy_burn_turns.has(2), "Burn remains visible after manual activation")
	await _capture("12-burning")
	controller.start(DR.campaign.zones[0].levels[0].create_encounter(), StateFixture.default_skills(), DR.player_template.skill_slots)
	while controller.session.defeated_count < 3:
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
	_check(level.ui.battle_progress.completed == controller.session.packs_completed, "Progress matches the completed packs")
	await _capture("13-progress-partly-complete")


func _status_encounter() -> BattleData:
	# Durable, scene-local targets keep the visual fixture independent of wave RNG
	# and ordinary kills; authored health, defenses and status durations stay unchanged.
	var config: BattleData = DR.campaign.zones[0].levels[0].create_encounter()
	config.waves = null
	config.replenish_enemies = false
	config.defeat_target = 0
	for enemy: CombatantData in config.enemies:
		enemy.max_health = 100
		enemy.defense = 0
	return config


func _scene_ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path: String = _output.path_join(label + ".png")
	var error: Error = get_viewport().get_texture().get_image().save_png(path)
	_check(error == OK, "Screenshot saved: " + label)
	print("Screenshot: %s" % path)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + description)
