extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await story.reset_case("district_waits_for_necropolis")
	_complete_before("necropolis_boss")
	await story.open_map()
	var marker: LevelMarker = story.marker("district_nouns")
	story.check(not marker.visible, "Locked District conceals its lesson markers")
	var camera: MapCamera = story.map.get_node("%MapCamera") as MapCamera
	var pan: InputEventPanGesture = InputEventPanGesture.new()
	pan.position = get_viewport().get_visible_rect().size * 0.5
	pan.delta = (marker.global_position + marker.size * 0.5 - camera.get_screen_center_position()) * camera.zoom / camera.scroll_step
	get_viewport().push_input(pan, true)
	await story.frames()
	await story.click_at(marker.get_global_transform_with_canvas() * (marker.size * 0.5))
	story.check(story.map_ui.is_level_preview_visible()
		and not story.map_ui.level_card.play_button.visible
		and story.map_ui.level_card.unlock_label.text.contains("Некрополь")
		and story.map_ui.level_card.unlock_label.text.contains("6/7"),
		"Clicking the concealed island explains the unfinished Necropolis gate without offering Play")
	await story.capture("district-locked")
	await story.reset_case("district_purchase_and_pigeon")
	await _buy_and_summon_pigeon()
	await story.reset_case("district_boss_opens_lava")
	await _play_boss("district", 28)
	await story.return_to_map()
	await story.select_level("lava_nouns")
	story.check(not story.map_ui.level_card.play_button.disabled,
		"Defeating all three district forms and guards opens the first lava lesson")
	await story.capture("lava-unlocked")
	await story.play_selected()
	story.check(story.battle.level_data.id == "lava_nouns"
		and story.battle.enemy_data(0).id == "lava_elemental",
		"The newly unlocked lava lesson starts its authored first encounter")
	await story.capture("lava-first-encounter")
	await story.reset_case("lava_boss_transformations")
	await _play_boss("lava", 32)
	await story.reset_case("coal_fights_beside_panda")
	await _summon_coal()
	await story.reset_case("district_nouns_have_one_prompt")
	await _check_translation_answers("district_nouns", {
		"кореш": "buddy", "спортивка": "tracksuit", "семки": "seeds",
	})
	await story.reset_case("district_adjectives_translate_whole_phrases")
	await _check_translation_answers("district_adjectives", {
		"мокрые кроссы": "wet sneakers", "крутой прикид": "a cool outfit",
		"тёплая ушанка": "a warm earflap hat",
	})
	await story.reset_case("lava_adjectives_translate_whole_phrases")
	await _check_translation_answers("lava_adjectives", {
		"горячая лава": "hot lava", "яркая искра": "a bright spark",
		"безопасный мост": "a safe bridge",
	})
	await story.reset_case("district_verbs_translate_whole_actions")
	await _check_translation_answers("district_verbs", {
		"гулять по району": "walk around the neighborhood", "гонять мяч": "play ball",
		"кормить голубя": "feed a pigeon",
	})
	await story.finish()


func _complete_before(level_id: String) -> void:
	for level: CampaignLevelData in DR.campaign.all_levels():
		if level.id == level_id:
			break
		PD.campaign.level_ratings[level.id] = 1
	story.refresh_player()


func _buy_and_summon_pigeon() -> void:
	_complete_before("district_math")
	PD.campaign.level_ratings["district_verbs"] = 3
	PD.campaign.level_ratings["district_nouns"] = 2
	PD.player.money = 645
	story.prepare_single_wave("district_nouns", [StoryBattle.enemy(400)], 0)
	story.refresh_player()
	await story.open_map()
	await story.select_level("district_nouns")
	story.check(not story.map_ui.level_card.play_button.disabled,
		"An existing completed five-zone campaign can enter District without reset or migration")
	await story.capture("district-map")
	await story.open_shop()
	await story.select_item("district_courtyard_bat")
	await story.click(story.shop.get_node("%ItemAction") as Button)
	story.check(PD.player.money == 345
		and PD.player.equipment_slot("hand").item_id == "district_courtyard_bat"
		and PD.effective_stats.strength == 13,
		"The 300-coin district bat is purchased normally and adds eight strength")
	var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
	var bar: TabBar = tabs.get_tab_bar()
	await story.click_at(bar.get_global_transform_with_canvas() * bar.get_tab_rect(1).get_center())
	var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("tactic"))])
	await story.select_skill(loadout, "Голубь в адидасе")
	story.check(loadout.skill_action.text == "Купить за 345"
		and not PD.campaign.owned_skill_ids.has("district_yard_pigeon"),
		"Three stars unlock the pigeon for purchase, not free ownership")
	loadout.skill_scroll.ensure_control_visible(loadout.skill_action)
	await story.frames()
	await story.click(loadout.skill_action)
	story.check(PD.player.money == 0
		and PD.campaign.owned_skill_ids.count("district_yard_pigeon") == 1
		and PD.player.skill_slot("tactic").skill.id == "district_yard_pigeon",
		"Buying the pigeon spends the normal price and equips its one support slot")
	await story.capture("pigeon-purchase")
	await story.close_shop()
	await story.select_level("district_nouns")
	await story.play_selected()
	for answer: int in 4:
		await story.answer()
	await story.use_skill("tactic")
	story.check(story.battle.pet != null and story.battle.pet.health == 8
		and story.battle.pet.summon_data.display_name == "Голубь в адидасе",
		"The real charged support control summons the striped courtyard pigeon")
	await story.capture("district-pigeon-summoned")
	var health: int = story.battle.enemy_health[0]
	await story.answer()
	story.check(story.battle.enemy_health[0] < health - 13,
		"The pigeon attacks alongside the panda rather than remaining a cosmetic sprite")
	await _upgrade_pet("Голубь-спортсмен", "Чемпион двора", "pigeon")


func _summon_coal() -> void:
	_complete_before("lava_adjectives")
	PD.campaign.owned_skill_ids.append("lava_coal_helper")
	PD.player.skill_slot("tactic").skill = DR.skills["lava_coal_helper"]
	story.prepare_single_wave("lava_nouns", [StoryBattle.enemy(300)], 0)
	story.refresh_player()
	await story.open_map()
	await story.select_level("lava_nouns")
	await story.play_selected()
	for answer: int in 4:
		await story.answer()
	await story.use_skill("tactic")
	story.check(story.battle.pet != null and story.battle.pet.health == 8
		and story.battle.pet.summon_data.display_name == "Уголёк",
		"The charged lava support summons Coal through the actual battle control")
	await story.capture("lava-coal-summoned")
	var health: int = story.battle.enemy_health[0]
	await story.answer()
	story.check(story.battle.enemy_health[0] == health - 10,
		"Coal adds its five magic damage to the panda's five physical damage")
	await _upgrade_pet("Базальтовый страж", "Обсидиановый страж", "coal")


func _upgrade_pet(second_name: String, third_name: String, label: String) -> void:
	for answer: int in 3:
		await story.answer()
	story.check(not story.skill_card("tactic").disabled,
		"Four further correct answers offer an upgrade to the already living pet")
	var question: LearningQuestion = story.battle.question
	await story.use_skill("tactic")
	var rig: IllustratedRig = story.battle.pet_visual.visual.get_child(0) as IllustratedRig
	story.check(story.battle.pet.form == 1 and story.battle.pet.data.display_name == second_name
		and story.battle.pet.health == 9 and story.battle.pet.stat_value(Constants.CombatStat.STRENGTH) == 7.0
		and story.battle.question == question and story.battle.pet_visual.health_display.value_label.text == "9"
		and rig.artwork.texture == story.battle.pet.summon_data.upgrades[0].texture,
		"The actual charged control advances to the named second form, displays its new artwork and spends no answer")
	await story.capture(label + "-second-form")
	for answer: int in 4:
		await story.answer()
	await story.use_skill("tactic")
	rig = story.battle.pet_visual.visual.get_child(0) as IllustratedRig
	story.check(story.battle.pet.form == 2 and story.battle.pet.data.display_name == third_name
		and story.battle.pet.health == 10 and story.battle.pet.stat_value(Constants.CombatStat.MAGIC) == 8.0
		and story.battle.pet_visual.health_display.value_label.text == "10"
		and rig.artwork.texture == story.battle.pet.summon_data.upgrades[1].texture,
		"The next real activation displays the named final form with its upgraded health and intellect")
	await story.capture(label + "-third-form")


func _check_translation_answers(level_id: String, expected: Dictionary[String, String]) -> void:
	var level: CampaignLevelData = DR.level_by_id(level_id).duplicate() as CampaignLevelData
	var topic: LearningTopic = level.topic.duplicate() as LearningTopic
	var questions: Array[LearningQuestion] = []
	for question: LearningQuestion in topic.questions:
		if expected.has(question.text):
			questions.append(question)
	if not story.check(questions.size() == 3, "The authored lesson contains the three representative translation pairs"):
		return
	topic.questions = questions
	level.topic = topic
	level.waves = [StoryBattle.wave([StoryBattle.enemy(100)])]
	await story.start_battle(level)
	var seen: Dictionary[String, bool] = {}
	for index: int in 3:
		var question: LearningQuestion = story.battle.question
		story.check(expected.has(question.text) and not seen.has(question.text)
			and question.correct_answer == expected[question.text]
			and story.battle_ui.prompt_label.text == question.text
			and story.battle_ui.answers.buttons[story.battle.correct_slot].text == expected[question.text],
			"The actual prompt and correct answer show the independently specified complete translation")
		seen[question.text] = true
		for button: Button in story.battle_ui.answers.buttons:
			story.check(expected.values().has(button.text) and button.get_minimum_size().y <= button.size.y,
				"All answer buttons display whole translations without clipped text")
		await story.capture("%s-translation-%d" % [level_id, index + 1])
		await story.answer()
	story.check(seen.size() == 3, "All three representative prompts are answered through the real controls")


func _play_boss(zone_id: String, bounty: int) -> void:
	var level_id: String = zone_id + "_boss"
	_complete_before(level_id)
	var original: CampaignLevelData = DR.level_by_id(level_id)
	# Short fixture actors preserve authored poses, actions, guards and bounty.
	story.prepare_single_wave(level_id, [StoryBattle.enemy(5)], 0)
	var prepared: CampaignLevelData = DR.level_by_id(level_id)
	prepared.waves = []
	for wave: BattleWaveData in original.waves:
		var enemies: Array[EnemyData] = []
		for authored: EnemyData in wave.enemies:
			var enemy: EnemyData = authored.duplicate() as EnemyData
			enemy.max_health = 5
			enemy.physical_defense = 0
			enemies.append(enemy)
		prepared.waves.append(StoryBattle.wave(enemies))
	await story.open_map()
	await story.select_level(level_id)
	await story.play_selected()
	for phase: int in 3:
		var id: String = level_id if phase == 0 else "%s_phase_%d" % [zone_id, phase + 1]
		var slot: int = story.enemy_slot(id)
		if not story.check(slot >= 0 and story.battle.wave_index == phase
			and story.battle.alive_count() == phase + 3,
			"Each new boss form arrives with two, three or four ordinary guards"):
			return
		var fighter: BattleFighter = story.battle.enemies[slot]
		var rig: IllustratedRig = fighter.visual.get_child(0) as IllustratedRig
		story.check(rig.artwork.texture == original.waves[phase].boss().texture,
			"Actual wave playback renders the authored transformation")
		await story.capture("%s-boss-phase-%d" % [zone_id, phase + 1])
		var answers: int = 0
		while story.battle.wave_index == phase and story.battle.state == Constants.BattleState.AWAITING_ANSWER and answers < 8:
			await story.answer()
			answers += 1
		if phase < 2:
			story.check(story.result_dialog() == null,
				"An intermediate form never ends the boss battle")
	story.check(story.battle.state == Constants.BattleState.VICTORY
		and story.battle.enemy_money_earned == bounty + 27,
		"Final victory credits nine guards and exactly one final-form bounty")
	await story.capture(zone_id + "-boss-defeated")
