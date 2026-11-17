extends Node

var _output: String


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


func _run() -> void:
	var map: Node = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await get_tree().create_timer(0.2).timeout
	await _capture("01-map")
	var view: Control = map.get_node("CanvasLayer/MapCanvas")
	# Preview a star gate without waiting for a long trip across the entire island.
	map._selected = DR.campaign.zones[1].levels[0]
	map._show_card()
	assert(view.get_node("LevelCard/Content/UnlockLabel").text.contains("10 ★"))
	assert(view.get_node("LevelCard/Content/UnlockLabel").text.contains("0/7"))
	await _capture("01-zone-star-gate")
	for lesson: CampaignLevelData in DR.campaign.zones[0].levels.slice(0, 5):
		PD.profile.stars[lesson.id] = 2
	SB.profile_changed.emit()
	assert(view.get_node("LevelCard/Content/PlayButton").disabled)
	assert(view.get_node("LevelCard/Content/UnlockLabel").text.contains("5/7"))
	await _capture("01-enough-stars-missing-levels")
	PD.profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	SB.profile_changed.emit()
	map._close_card()
	view.get_node("Actions/ShopButton").pressed.emit()
	var shop: BaseDialog = map.dialog_manager.current_dialog
	await _capture("02-shop")
	# In-memory test wallet only; real saves are disabled by --test-profile.
	PD.profile.coins = 300
	SB.profile_changed.emit()
	SB.cosmetic_purchase_requested.emit("farmer_hat")
	SB.cosmetic_purchase_requested.emit("sword")
	await _capture("03-wardrobe")
	shop.get_node("Panel/Content/Header/CloseButton").pressed.emit()
	view.get_node("Actions/SkillsButton").pressed.emit()
	var loadout: BaseDialog = map.dialog_manager.current_dialog
	await _capture("04-attack-shop")
	SB.skill_purchase_requested.emit("lightning")
	loadout.get_node("Panel/Content/Slots/Slot2Button").pressed.emit()
	await _capture("04-support-shop")
	SB.skill_purchase_requested.emit("shield")
	SB.skill_equip_requested.emit(1, "heal")
	loadout.get_node("Panel/Content/Slots/Slot3Button").pressed.emit()
	await _capture("04-ultimate-shop")
	loadout.get_node("Panel/Content/Header/CloseButton").pressed.emit()
	map._markers[0].pressed.emit()
	await view.get_node("LevelCard").visibility_changed
	await _capture("04-location-card")
	view.get_node("LevelCard/Content/PlayButton").pressed.emit()
	await _scene_ready()
	var level: Node = get_tree().current_scene
	assert(level.name == "BattleLevel")
	var quick: BattleData = level.battle.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	var controller: BattleController = level.get_node("BattleController")
	controller.start(quick, PD.loadout(), DR.campaign.skill_slots)
	await _capture("05-battle")
	# A real support activation with no correct answers at all.
	for mistake: int in 3:
		var wrong: int = -1
		for slot: int in controller.session.options.size():
			if controller.session.options[slot] != controller.session.entry:
				wrong = slot
		SB.answer_selected.emit(wrong)
		if mistake == 2:
			await SB.skill_presented
			await get_tree().create_timer(quick.skill_duration * 0.5).timeout
			await _capture("06-support-rescue")
		await SB.turn_presented
	for combo: int in range(1, 7):
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		if combo in [4, 6]:
			await SB.skill_presented
			var duration: float = quick.skill_duration if combo == 4 else quick.ultimate_duration
			await get_tree().create_timer(duration * 0.5).timeout
			await _capture("06-attack" if combo == 4 else "06-ultimate")
		await SB.turn_presented
	while not controller.session.is_finished():
		if controller.session.state == Constants.BattleState.CHOOSING_CHALLENGE:
			SB.challenge_selected.emit(true)
			continue
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
	await _capture("07-reward")
	assert(PD.profile.is_level_unlocked("forest_adjectives", DR.campaign), "Imperfect win opens next lesson")
	# A perfect replay improves best stars, but is not required to advance.
	SB.restart_requested.emit()
	while not controller.session.is_finished():
		if controller.session.state == Constants.BattleState.CHOOSING_CHALLENGE:
			SB.challenge_selected.emit(true)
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
	for skill: SkillData in DR.skills.values():
		effect.play(skill, Vector2(350, 650), targets, 0.2)
		await get_tree().create_timer(0.12).timeout
		await RenderingServer.frame_post_draw
	get_tree().current_scene.queue_free()
	await get_tree().process_frame
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Campaign visual smoke test passed: purchases, typed slots, mistake rescue, rewards, five missing-word lessons, bosses, burn/poison/freeze, all eleven skill VFX.")
	get_tree().quit()


func _capture_new_lessons() -> void:
	# Replace the map: its CanvasLayer would otherwise cover the battle arena.
	get_tree().current_scene.queue_free()
	await get_tree().process_frame
	var level: Node = load(Constants.BATTLE_SCENE).instantiate()
	level.record_rewards = false
	level.use_campaign_selection = false
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var controller: BattleController = level.get_node("BattleController")
	for zone: ZoneData in DR.campaign.zones:
		var lesson: CampaignLevelData = DR.level_by_id(zone.id + "_gaps")
		controller.start(lesson.create_encounter(), PD.loadout(), DR.campaign.skill_slots)
		await _capture("09-" + lesson.id)
		var progress: BattleProgress = level.get_node("CanvasLayer/BattleHud/BattleProgress")
		assert(progress.total == 9 and progress.completed == 0)
		assert(not progress.get_global_rect().intersects(level.get_node("CanvasLayer/BattleHud/QuestionPanel").get_global_rect()))
		assert(progress.position.y <= 32 and progress.position.y + progress.size.y < level.get_node("CanvasLayer/BattleHud/QuestionPanel").position.y)
		assert(level.get_node("CanvasLayer/BattleHud/QuestionPanel/PromptLabel").text.contains("___"))
		for index: int in controller.session.options.size():
			assert(level.get_node("CanvasLayer/BattleHud/Answers").get_child(index).text == controller.session.options[index].answer)
		controller.start(zone.levels.back().create_encounter(), PD.loadout(), DR.campaign.skill_slots)
		# Preview the final boss formation without playing the entire battle again.
		controller.session.packs_completed = 8
		controller.session._next_pack()
		SB.battle_changed.emit(controller.session)
		await _capture("10-" + zone.id + "-boss")
		for slot: int in 3:
			var part: Sprite2D = level.get_node("Arena/Enemy%d/Visual" % (slot + 1)).get_child(0).get_node("Artwork")
			assert(part.texture == controller.session.config.boss_enemies[slot].texture)
	var loadout: Array[SkillData] = [DR.skills["poison"], DR.skills["heal"], DR.skills["ice"]]
	controller.start(DR.campaign.zones[0].levels[0].create_encounter(), loadout, DR.campaign.skill_slots)
	for answer: int in 6:
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
	assert(controller.session.freeze_charges > 0 and controller.session.enemy_poison_turns.has(1))
	await _capture("11-poison-and-freeze")
	controller.start(DR.campaign.zones[0].levels[0].create_encounter(), DR.campaign.default_skills, DR.campaign.skill_slots)
	for answer: int in 4:
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
	assert(controller.session.enemy_burn_turns.has(2))
	await _capture("12-burning")
	while controller.session.defeated_count < 3:
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
	assert(level.get_node("CanvasLayer/BattleHud/BattleProgress").completed == controller.session.packs_completed)
	await _capture("13-progress-partly-complete")


func _scene_ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path: String = _output.path_join(label + ".png")
	var error: Error = get_viewport().get_texture().get_image().save_png(path)
	assert(error == OK)
	print("Screenshot: %s" % path)
