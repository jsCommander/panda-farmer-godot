extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await story.reset_case("bodybuilder_island_waits_for_lava")
	_complete_before("lava_boss")
	await story.open_map()
	var marker: LevelMarker = story.marker("dinosaurs_nouns")
	story.check(not marker.visible, "The dinosaur island conceals lessons until the lava boss is defeated")
	var camera: MapCamera = story.map.get_node("%MapCamera") as MapCamera
	var pan: InputEventPanGesture = InputEventPanGesture.new()
	pan.position = get_viewport().get_visible_rect().size * 0.5
	pan.delta = (marker.global_position + marker.size * 0.5 - camera.get_screen_center_position()) * camera.zoom / camera.scroll_step
	get_viewport().push_input(pan, true)
	await story.frames()
	await story.click_at(marker.get_global_transform_with_canvas() * (marker.size * 0.5))
	story.check(story.map_ui.is_level_preview_visible()
		and not story.map_ui.level_card.play_button.visible
		and story.map_ui.level_card.unlock_label.text.contains("Лавовые земли"),
		"The locked island explains its actual prerequisite without offering Play")
	await story.capture("dinosaurs-locked")
	await story.reset_case("old_campaign_enters_dinosaur_gym")
	_complete_before("dinosaurs_nouns")
	PD.player.money = 845
	var saved: Dictionary = PD.serialize()
	PD.restore(saved)
	story.check(PD.player.money == 845 and PD.campaign.level_ratings["lava_boss"] == 1
		and PD.campaign.is_level_unlocked("dinosaurs_nouns")
		and not PD.campaign.is_level_unlocked("ice_nouns"),
		"Restoring seven completed zones keeps money and opens dinosaurs, not ice, without a save reset")
	await story.open_map()
	await story.select_level("dinosaurs_nouns")
	story.check(story.map_ui.level_card.level_title.text == "Добро пожаловать в качалку"
		and not story.map_ui.level_card.play_button.disabled,
		"The first prehistoric lesson can be selected through the real map")
	await story.capture("dinosaurs-map")
	await story.play_selected()
	story.check(story.battle.enemy_data(0).id == "dinosaurs_raptor"
		and story.battle.level_data.background_texture == DR.level_by_id("dinosaurs_nouns").background_texture,
		"The lesson starts its authored gym raptor encounter and bodybuilding arena")
	await story.capture("dinosaurs-first-encounter")
	await story.reset_case("buy_rogatik_and_stone_dumbbell")
	await _buy_and_develop_pet("dinosaurs", "bone_club", "hatchling", "Рогатик", 845, 400)
	await story.reset_case("bicepsosaur_opens_dubak")
	await _defeat_boss("dinosaurs", 36)
	await story.return_to_map()
	await story.select_level("ice_nouns")
	story.check(not story.map_ui.level_card.play_button.disabled,
		"Defeating all three Bicepsosaur phases and their guards opens Dubak")
	await story.capture("ice-map")
	await story.play_selected()
	story.check(story.battle.enemy_data(0).id == "ice_snow_wolf",
		"The newly opened resort lesson starts its authored towel-hoarding seal encounter")
	await story.capture("ice-first-encounter")
	await story.reset_case("buy_lifeguard_fox_and_dad_slipper")
	await _buy_and_develop_pet("ice", "glacier_hammer", "snow_fox", "Снежок", 945, 450)
	await story.reset_case("walrus_dad_unlocks_cannonball")
	await _defeat_boss("ice", 40)
	await story.return_to_map()
	story.check(PD.campaign.level_ratings["ice_boss"] == 3
		and PD.campaign.unlocked_skill_ids.has("ice_avalanche")
		and not PD.campaign.owned_skill_ids.has("ice_avalanche"),
		"A perfect walrus boss victory unlocks Cannonball for purchase, rather than granting free ownership")
	await story.reset_case("dinosaur_and_gym_questions")
	await _answer_authored_questions("dinosaurs_quiz", {
		"У какого динозавра три рога на голове?": "Трицератопс",
		"Как в спортзале называют диски, которые надевают на гриф?": "Блины",
		"Какие современные животные происходят от динозавров?": "Птицы",
	})
	await story.reset_case("resort_sentences_translate_whole_phrases")
	await _answer_authored_questions("ice_adjectives", {
		"замёрзший бассейн": "a frozen pool", "сердитый турист": "an angry tourist",
		"мокрое полотенце": "a wet towel",
	})
	await story.reset_case("gym_arithmetic")
	await _answer_authored_questions("dinosaurs_math", {
		"Раптор сделал 6 повторений, затем ещё 5. Сколько всего?": "11",
		"Рогатик сделал 3 подхода по 4 повторения. Сколько повторений?": "12",
		"На штанге 4 блина слева и 4 справа. Сколько блинов всего?": "8",
	})
	await story.finish()


func _complete_before(level_id: String) -> void:
	for level: CampaignLevelData in DR.campaign.all_levels():
		if level.id == level_id:
			break
		PD.campaign.level_ratings[level.id] = 1
	story.refresh_player()


func _buy_and_develop_pet(zone: String, item: String, summon: String, title: String, money: int, item_price: int) -> void:
	_complete_before(zone + "_math")
	PD.campaign.level_ratings[zone + "_nouns"] = 2
	PD.campaign.level_ratings[zone + "_verbs"] = 3
	PD.player.money = money
	story.prepare_single_wave(zone + "_nouns", [StoryBattle.enemy(600)], 0)
	story.refresh_player()
	await story.open_map()
	await story.open_shop()
	await story.select_item(zone + "_" + item)
	await story.click(story.shop.get_node("%ItemAction") as Button)
	story.check(PD.player.money == money - item_price
		and PD.player.equipment_slot("hand").item_id == zone + "_" + item,
		"The new weapon is bought for its normal price and equipped through the shop")
	var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
	var bar: TabBar = tabs.get_tab_bar()
	await story.click_at(bar.get_global_transform_with_canvas() * bar.get_tab_rect(1).get_center())
	var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("tactic"))])
	await story.select_skill(loadout, title)
	story.check(not PD.campaign.owned_skill_ids.has(zone + "_" + summon)
		and loadout.skill_action.text == "Купить за %d" % (money - item_price),
		"The three-star summon has a normal purchase price, not automatic ownership")
	loadout.skill_scroll.ensure_control_visible(loadout.skill_action)
	await story.frames()
	await story.click(loadout.skill_action)
	story.check(PD.player.money == 0 and PD.player.skill_slot("tactic").skill.id == zone + "_" + summon,
		"The summon purchase spends the remaining coins and assigns the support slot")
	await story.capture(zone + "-pet-purchase")
	await story.close_shop()
	await story.select_level(zone + "_nouns")
	await story.play_selected()
	var expected_names: PackedStringArray = PackedStringArray(["Рогатик", "Рогатик · разрыв футболки", "Рогатик · кожаная броня"]) if zone == "dinosaurs" else PackedStringArray(["Снежок", "Лис-спасатель", "Капитан спасателей"])
	for form: int in 3:
		for answer: int in 4:
			await story.answer()
		await story.use_skill("tactic")
		var expected_texture: Texture2D = story.battle.pet.summon_data.actor.texture if form == 0 else story.battle.pet.summon_data.upgrades[form - 1].texture
		var rig: IllustratedRig = story.battle.pet_visual.visual.get_child(0) as IllustratedRig
		story.check(story.battle.pet.form == form and story.battle.pet.data.display_name == expected_names[form]
			and story.battle.pet.health == 8 + form and rig.artwork.texture == expected_texture,
			"A real charged summon displays the named pet form and its growing base health")
		await story.capture("%s-pet-form-%d" % [zone, form + 1])
	var health: int = story.battle.enemy_health[0]
	await story.answer()
	story.check(story.battle.enemy_health[0] < health - PD.effective_stats.strength,
		"The third pet form contributes actual damage alongside the panda")


func _defeat_boss(zone: String, bounty: int) -> void:
	var level_id: String = zone + "_boss"
	_complete_before(level_id)
	var authored: CampaignLevelData = DR.level_by_id(level_id)
	# Short immutable fixture copies retain the authored actions, artwork and guards.
	story.prepare_single_wave(level_id, [StoryBattle.enemy(5)], 0)
	var prepared: CampaignLevelData = DR.level_by_id(level_id)
	prepared.waves = []
	for wave: BattleWaveData in authored.waves:
		var enemies: Array[EnemyData] = []
		for source: EnemyData in wave.enemies:
			var enemy: EnemyData = source.duplicate() as EnemyData
			enemy.max_health = 5
			enemy.physical_defense = 0
			enemies.append(enemy)
		prepared.waves.append(StoryBattle.wave(enemies))
	await story.open_map()
	await story.select_level(level_id)
	await story.play_selected()
	for phase: int in 3:
		var id: String = level_id if phase == 0 else "%s_phase_%d" % [zone, phase + 1]
		var slot: int = story.enemy_slot(id)
		if not story.check(slot >= 0 and story.battle.wave_index == phase and story.battle.alive_count() == phase + 3,
			"Each boss transformation arrives with its two, three or four authored guards"):
			return
		var rig: IllustratedRig = story.battle.enemies[slot].visual.get_child(0) as IllustratedRig
		story.check(rig.artwork.texture == authored.waves[phase].boss().texture,
			"Wave playback displays the authored boss form rather than reusing its previous pose")
		await story.capture("%s-boss-form-%d" % [zone, phase + 1])
		var answers: int = 0
		while story.battle.wave_index == phase and story.battle.state == Constants.BattleState.AWAITING_ANSWER and answers < 8:
			await story.answer()
			answers += 1
		if phase < 2:
			story.check(story.result_dialog() == null, "Intermediate boss forms cannot finish the battle")
	story.check(story.battle.state == Constants.BattleState.VICTORY and story.battle.enemy_money_earned == bounty + 36,
		"Only the final boss form pays its bounty; nine guards each pay their four coins")
	await story.capture(zone + "-boss-defeated")


func _answer_authored_questions(level_id: String, expected: Dictionary[String, String]) -> void:
	var level: CampaignLevelData = DR.level_by_id(level_id).duplicate() as CampaignLevelData
	var topic: LearningTopic = level.topic.duplicate() as LearningTopic
	topic.questions = []
	for question: LearningQuestion in level.topic.questions:
		if expected.has(question.text):
			topic.questions.append(question)
	if not story.check(topic.questions.size() == 3, "The authored topic contains the three independently specified question-answer pairs"):
		return
	level.topic = topic
	level.waves = [StoryBattle.wave([StoryBattle.enemy(100)])]
	await story.start_battle(level)
	var seen: Dictionary[String, bool] = {}
	for index: int in 3:
		var question: LearningQuestion = story.battle.question
		story.check(expected.has(question.text) and not seen.has(question.text)
			and question.correct_answer == expected[question.text]
			and story.battle_ui.answers.buttons[story.battle.correct_slot].text == expected[question.text],
			"The actual question and correct answer match the full authored knowledge pair")
		seen[question.text] = true
		await story.capture("%s-question-%d" % [level_id, index + 1])
		await story.answer()
	story.check(seen.size() == 3, "All three different questions can be answered through the real controls")
