extends Node

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- State ---

var _log_fixture: String

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await tests.describe("Map and catalog presentation", func() -> void:
		await tests.it("opens the selected lesson directly without a loading dialog", func() -> void:
			var level: CampaignLevelData = DR.level_by_id("forest_nouns")
			await story.open_map()
			await story.select_level(level.id)
			var card: MapLevelCard = story.map_ui.level_card
			story.press(card.play_button)
			tests.check(not story.map.dialog_manager.is_open and not get_tree().paused,
				"Play leaves the map without opening a preparation dialog")
			if not await story.until(func() -> bool: return get_tree().current_scene is BattleLevel,
					"The chosen battle opens once its resources are available"):
				return
			var battle: BattleLevel = get_tree().current_scene as BattleLevel
			tests.check(battle.uses_level(level) and not battle.waves.is_empty(),
				"The loaded battle is the lesson the player chose")
		)

		await tests.it("chooses a recorded launch from the map settings", func() -> void:
			_log_fixture = ProjectSettings.globalize_path("res://temp/ui-review/log-fixtures").path_join(
				"%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
			var source_directory: String = _log_fixture.path_join("logs")
			if not tests.check(DirAccess.make_dir_recursive_absolute(source_directory) == OK, "Set up isolated log files"):
				return
			var current: String = source_directory.path_join("godot.log")
			var archive: String = source_directory.path_join("godot2026-02-01T10.00.00.log")
			if not tests.check(FileAccess.open(current, FileAccess.WRITE) != null, "Create the current log fixture"):
				return
			if not tests.check(FileAccess.open(archive, FileAccess.WRITE) != null, "Create the previous log fixture"):
				return

			await story.open_map()
			await story.click(story.map.menu_button)
			var pause: PauseDialog = story.map.dialog_manager.current_dialog as PauseDialog
			if not tests.check(pause != null and pause.logs_button.is_visible_in_tree(), "The map menu offers Logs"):
				return
			var log_setting: String = SessionLogFiles.LOG_PATH_SETTING
			var original: String = ProjectSettings.get_setting(log_setting)
			ProjectSettings.set_setting(log_setting, current)
			await story.click(pause.logs_button)
			ProjectSettings.set_setting(log_setting, original)
			var dialog: SessionLogsDialog = story.map.dialog_manager.current_dialog as SessionLogsDialog
			if not tests.check(dialog != null and dialog.log_choices.item_count == 2, "Both launches can be selected"):
				return
			tests.check(is_equal_approx(dialog.export_button.size.x, dialog.export_button.get_combined_minimum_size().x)
				and is_equal_approx(dialog.export_button.get_global_rect().end.x, dialog.log_choices.get_global_rect().end.x),
				"The export button fits its label and aligns with the right edge")
			story.capture("session-logs")
			await story.click(dialog.log_choices)
			var choices: PopupMenu = dialog.log_choices.get_popup()
			for key: Key in [KEY_DOWN, KEY_DOWN, KEY_ENTER]:
				if key != KEY_DOWN or choices.get_focused_item() != 1:
					_press_window_key(get_viewport(), key)
					await story.frames()
			tests.check(dialog.log_choices.selected == 1 and not dialog.export_button.disabled,
				"The previous launch can be selected for export")
			if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
				await story.click(dialog.export_button)
				tests.check(dialog.feedback.visible and dialog.feedback.kind == UIAlert.Kind.ERROR
					and dialog.back_button.is_visible_in_tree() and not dialog.back_button.disabled,
					"When there is no native picker, the player gets an error and can go back")
				if Engine.is_embedded_in_editor() and OS.has_feature("macos"):
					tests.check(dialog.feedback.message.contains("Embed Game on Next Play"),
						"The embedded editor run explains how to open the system save dialog")
			await story.click(dialog.back_button)
			await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is PauseDialog,
				"Back returns to the map settings")
		)

		await tests.it("keeps short answer choices large complete and unchanged after a mistake", func() -> void:
			var topic: LearningTopic = LearningTopic.new()
			topic.id = "readable_answers"
			topic.title = "Короткие ответы"
			topic.description = "Выбирай короткий ответ на английском."
			topic.instruction = "Выбери ответ на английском"
			topic.tags = [Constants.LearningTag.WORLD, Constants.LearningTag.QUIZ]
			var prompts: Array[String] = ["Что такое Луна?", "Кто такой Ктулху?", "Что защищает от солнца на пляже?"]
			var options: Array[String] = ["Earth's natural satellite", "An imaginary creature", "A beach umbrella"]
			for index: int in prompts.size():
				var question: LearningQuestion = LearningQuestion.new()
				question.id = "readable_answer_%d" % index
				question.text = prompts[index]
				question.correct_answer = options[index]
				topic.questions.append(question)
			var level: CampaignLevelData = DR.level_by_id("ice_quiz").duplicate() as CampaignLevelData
			level.topic = topic
			PD.campaign.learning_course = PD.campaign.learning_course.duplicate() as LearningCourse
			PD.campaign.learning_course.topics[topic.id] = topic
			var answer_font: Font = preload("res://game_kit/fonts/inter_medium.tres")
			PD.campaign.learning_course.answer_font = answer_font
			StoryBattle.set_waves(level, [StoryBattle.wave([StoryBattle.enemy(5)])])
			await story.start_battle(level)
			tests.check(story.battle_ui.prompt_label.get_theme_font("font") != answer_font,
				"Choosing an answer font for a course does not restyle the Russian question")
			var clear_backdrop: Rect2 = Rect2(384, 0, 1152, 432)
			for control: Control in [story.battle_ui.battle_progress, story.battle_ui.question_panel, story.battle_ui.answers]:
				tests.check(clear_backdrop.encloses(control.get_global_rect()),
					"The real learning control stays inside the background's protected clear area: " + str(control.name))
			var answers: BattleAnswers = story.battle_ui.answers
			var presented: Array[String] = []
			for button: Button in answers.buttons:
				presented.append(button.text)
				tests.check(button.get_theme_font_size("font_size") == 34
					and button.get_theme_font("font") == answer_font
					and not button.has_theme_font_size_override("font_size")
					and button.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING,
					"Both short and two-line answers use the course's font at the shared large size with no truncation: " + button.text)
				tests.check(is_equal_approx(button.size.y, 112.0) and answers.get_global_rect().encloses(button.get_global_rect()),
					"The complete answer fits the approved control geometry without growing or leaving the row: " + button.text)
			presented.sort()
			options.sort()
			tests.check(presented == options, "All three choices preserve their complete words rather than ellipses or shortened UI copies")
			story.capture("readable-short-answer-buttons")
			await story.answer(false)
			tests.check(story.battle.state == Constants.BattleState.AWAITING_ANSWER,
				"A mistake returns to the same readable question")
			for button: Button in answers.buttons:
				tests.check(button.get_theme_font_size("font_size") == 34 and options.has(button.text)
					and button.get_theme_font("font") == answer_font
					and not button.has_theme_font_size_override("font_size"),
					"Feedback and question refresh keep the course font, full answer text and shared size")
			await story.answer()
			tests.check(story.battle.state == Constants.BattleState.VICTORY, "The full readable answer is accepted through its real button")
		)

		await tests.it("keeps Georgian phrases complete without splitting words or shrinking their font", func() -> void:
			var topic: LearningTopic = LearningTopic.new()
			topic.id = "readable_georgian"
			topic.title = "Грузинские фразы"
			topic.instruction = "Выбери ответ на грузинском"
			var options: Array[String] = ["სამუშაო ხალათი", "მღვიმეებში დამალვა", "შიგთავსი და გაფრთხილება"]
			for index: int in options.size():
				var question: LearningQuestion = LearningQuestion.new()
				question.id = "readable_georgian_%d" % index
				question.text = "Выбери ответ на грузинском"
				question.correct_answer = options[index]
				topic.questions.append(question)
			var level: CampaignLevelData = DR.level_by_id("lab_quiz").duplicate() as CampaignLevelData
			level.topic = topic
			StoryBattle.set_waves(level, [StoryBattle.wave([StoryBattle.enemy(5)])])
			PD.campaign.learning_course = DR.course_by_id("ka").duplicate() as LearningCourse
			PD.campaign.learning_course.topics[topic.id] = topic
			await story.start_battle(level)
			var expected_font: Font = PD.campaign.learning_course.answer_font
			var clear_backdrop: Rect2 = Rect2(384, 0, 1152, 432)
			for button: Button in story.battle_ui.answers.buttons:
				var style: StyleBox = button.get_theme_stylebox("normal")
				var available: Vector2 = button.size - style.get_minimum_size()
				var font: Font = button.get_theme_font("font")
				tests.check(font == expected_font and button.get_theme_font_size("font_size") == 34
					and options.has(button.text) and clear_backdrop.encloses(button.get_global_rect())
					and button.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING,
					"Georgian choices retain their course font, full text and large size inside the learning area")
				for word: String in button.text.split(" "):
					tests.check(font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 34).x <= available.x,
						"The answer wraps at spaces rather than breaking a Georgian word")
				tests.check(font.get_multiline_string_size(button.text, HORIZONTAL_ALIGNMENT_CENTER, available.x, 34).y <= available.y,
					"The complete wrapped Georgian phrase fits inside its answer control")
			story.capture("readable-georgian-answer-buttons")
			await story.answer()
			tests.check(story.battle.state == Constants.BattleState.VICTORY,
				"The readable Georgian answer is accepted through its real button")
		)

		await tests.it("keeps summoned guards in the five unchanged boss formation positions", func() -> void:
			PD.player.max_health = 30
			PD.player.strength = 24
			story.refresh_player()
			var data: CampaignLevelData = DR.level_by_id("computer_boss").duplicate() as CampaignLevelData
			StoryBattle.set_waves(data, [data.battle.waves[2]])
			await story.start_battle(data)
			tests.check(story.battle.alive_count() == 5, "The authored wave opens with the boss and four subagents before any mistake")
			story.capture("claude-authored-opening-subagents")
			await story.answer()
			for guard_action: int in 3:
				await story.answer(false)
				tests.check(story.battle.alive_count() == 4, "Guard actions preserve the vacant position until the boss's queued turn")
			var before_summon: int = story.battle.player_health
			await story.answer(false)
			tests.check(story.battle.player_health == before_summon and not story.battle_ui.has_node("PlayerDetailsSlot"),
				"The summon is not also an attack and leaves no duplicate status panel under the wallet")
			tests.check(story.battle.alive_count() == 5 and story.battle.enemy_data(5) == null
				and not story.battle.enemies[5].is_visible_in_tree(),
				"The boss's summon skill fills four existing guard positions without activating a sixth fighter")
			var bodies: Array[Rect2] = []
			var health: Array[Rect2] = []
			var positions: Array[Vector2] = [Vector2(830, 630), Vector2(830, 1000), Vector2(1070, 630),
				Vector2(1070, 1000), Vector2(1540, 950)]
			for index: int in 5:
				var fighter: BattleFighter = story.battle.enemies[index]
				tests.check(fighter.home_position == positions[index], "The authored boss and guard positions remain unchanged")
				var rig: HumanoidRig = fighter.visual.get_child(0) as HumanoidRig
				tests.check(rig.body_art.is_visible_in_tree(), "The living fighter is visible")
				var bounds: Rect2 = rig.body_art.get_global_transform_with_canvas() * rig.body_art.get_rect()
				for child: Node in rig.skeleton.get_children():
					var part: Polygon2D = child as Polygon2D
					if part == null or not part.is_visible_in_tree():
						continue
					var vertices: PackedVector2Array = part.polygon
					var deformed: PackedVector2Array = PackedVector2Array()
					deformed.resize(vertices.size())
					for i: int in part.get_bone_count():
						var joint: Bone2D = rig.skeleton.get_node(part.get_bone_path(i))
						var moving: Transform2D = joint.get_global_transform_with_canvas() * joint.get_skeleton_rest().affine_inverse()
						var weights: PackedFloat32Array = part.get_bone_weights(i)
						for vertex: int in vertices.size():
							deformed[vertex] += (moving * vertices[vertex]) * weights[vertex]
					for point: Vector2 in deformed:
						bounds = bounds.expand(point)
				for previous: Rect2 in bodies:
					tests.check(not bounds.intersects(previous), "Summoned silhouettes do not overlap an existing fighter or the boss")
				for control: Control in [story.battle_ui.question_panel, story.battle_ui.answers]:
					tests.check(not bounds.intersects(control.get_global_rect()), "Every fighter stays below the learning controls")
				bodies.append(bounds)
				health.append(fighter.health_display.get_global_rect())
			for index: int in health.size():
				for other: int in health.size():
					if index != other:
						tests.check(not health[index].intersects(health[other]) and not health[index].intersects(bodies[other]),
							"Each health display stays separate from every other fighter and health display")
			story.capture("claude-five-fighter-formation")
		)

		await tests.it("shows full locked lesson details with a prerequisite instead of Play", func() -> void:
			var owned_reward: SkillData = DR.level_by_id("forest_adjectives").reward as SkillData
			PD.campaign.owned_skill_ids.append(owned_reward.id)
			story.refresh_player()
			await story.open_map()
			var before: Dictionary = PD.serialize()
			await story.select_level("forest_adjectives")
			var card: MapLevelCard = story.map_ui.level_card
			var rewards_title: Label = card.get_node("%RewardsTitle") as Label
			tests.check(card.level_title.text == "Большие и маленькие" and not card.play_button.is_visible_in_tree()
				and card.play_button.disabled and card.unlock_alert.is_visible_in_tree()
				and card.unlock_alert.kind == UIAlert.Kind.WARNING
				and card.unlock_alert.title == "Уровень закрыт"
				and card.unlock_alert.message == "Сначала пройди «Лесная тропинка».",
				"A locked lesson replaces Play with the shared warning alert and its prerequisite")
			tests.check(card.unlock_alert.icon.is_visible_in_tree()
				and card.unlock_alert.icon.texture == preload("res://assets/images/icons/rough/lock.png")
				and card.unlock_alert.icon.get_global_rect().end.x <= card.unlock_alert.title_label.get_global_rect().position.x
				and card.unlock_alert.title_label.get_theme_font_size("font_size") == 40
				and card.unlock_alert.message_label.get_theme_font_size("font_size") == 28,
				"The warning uses a large authored lock beside a prominent heading and readable prerequisite")
			var topic: LearningTopic = DR.level_by_id("forest_adjectives").topic
			var tags: PackedStringArray = []
			for child: Node in card.topic_tags.get_children():
				tags.append((child as TopicTag).text)
			tests.check(card.learning_summary.is_visible_in_tree() and card.learning_summary.text == topic.description
				and card.learning_title.text == topic.title
				and card.learning_title.visible == (topic.title != card.level_title.text)
				and card.topic_tags.is_visible_in_tree() and tags == PackedStringArray(["Прилагательные"]),
				"The locked preview retains the topic title, description and topic badge without repeating the course language")
			tests.check(card.get_global_rect().encloses(card.learning_summary.get_global_rect())
				and card.get_global_rect().encloses(card.topic_tags.get_global_rect())
				and story.map_ui.preview_layout.get_global_rect().encloses(card.get_global_rect())
				and card.get_global_rect().encloses(card.unlock_alert.get_global_rect())
				and card.unlock_alert.get_global_rect().position.y >= card.rewards_section.get_global_rect().end.y,
				"The complete description and tags fit, with the unavailable reason below the rewards where Play normally appears")
			if tests.check(card.rewards_section.is_visible_in_tree() and card.rewards.get_child_count() == 1,
				"A locked lesson still shows its skill reward"):
				tests.check(rewards_title.is_visible_in_tree() and rewards_title.text == "Награды"
					and rewards_title.get_theme_font_size("font_size") == card.level_title.get_theme_font_size("font_size")
					and card.rewards_section.is_ancestor_of(rewards_title)
					and rewards_title.get_global_rect().position.y >= card.learning_summary.get_global_rect().end.y
					and rewards_title.get_global_rect().end.y <= card.rewards.get_global_rect().position.y
					and card.rewards_section.get_global_rect().encloses(rewards_title.get_global_rect()),
					"A distinct Rewards section has its heading after the description and above the reward, before the lock alert")
				var reward: LevelReward = card.rewards.get_child(0) as LevelReward
				tests.check(reward.reward_name.text == owned_reward.display_name
					and reward.artwork.texture == owned_reward.icon_texture
					and reward.artwork.material != LevelReward.CONCEALED
					and reward.artwork.custom_minimum_size == Vector2(192, 192)
					and reward.reward_name.get_theme_font_size("font_size") == 40
					and reward.get_child_count() == 2 and not reward.requirement.visible
					and reward.accessibility_name == owned_reward.display_name,
					"An already-owned reward stays revealed even on a locked lesson, without price, shop or requirement text")
				var reward_panel: PanelContainer = card.get_node("%RewardCard") as PanelContainer
				tests.check(reward_panel.get_global_rect().encloses(reward.get_global_rect())
					and reward.get_global_rect().encloses(reward.reward_name.get_global_rect()),
					"The reward illustration and name fit together within the rewards subcard")
			story.capture("locked-level-skill-reward")
			await story.click(card.close_button)
			await story.select_level("forest_math")
			tests.check(card.level_title.text == "Лесные запасы" and not card.play_button.is_visible_in_tree()
				and card.play_button.disabled
				and card.unlock_alert.is_visible_in_tree()
				and card.unlock_alert.kind == UIAlert.Kind.WARNING
				and card.unlock_alert.message == "Сначала пройди «Кто что делает».",
				"A later locked lesson also names its prerequisite even when that prerequisite is locked")
			if tests.check(card.rewards_section.is_visible_in_tree() and card.rewards.get_child_count() == 1,
				"A locked lesson also shows an equipment reward"):
				var reward: LevelReward = card.rewards.get_child(0) as LevelReward
				tests.check(reward.reward_name.text == "Капюшон лесного пастуха"
					and reward.artwork.texture == DR.item_by_id("shepherd_hood").texture
					and reward.artwork.material == LevelReward.CONCEALED
					and reward.get_child_count() == 2 and not reward.requirement.visible,
					"Unearned equipment also shows only its concealed illustration and name")
				tests.check(card.get_global_rect().encloses(reward.get_global_rect())
					and reward.get_global_rect().encloses(reward.reward_name.get_global_rect()),
					"A long equipment name fits beside its illustration inside the locked lesson card")
			story.capture("locked-level-equipment-reward")
			tests.check(PD.serialize() == before and PD.campaign.is_content_unlocked(DR.skill_by_id("common_heal"))
				and not PD.campaign.is_content_unlocked(DR.item_by_id("shepherd_hood")),
				"Browsing locked lesson rewards changes neither progress, wallet, ownership nor shop availability")
			await story.click(card.close_button)
			await story.select_level("forest_nouns")
			tests.check(rewards_title.is_visible_in_tree() and rewards_title.text == "Награды"
				and card.rewards_section.is_visible_in_tree() and card.play_button.is_visible_in_tree()
				and not card.play_button.disabled and not card.unlock_alert.is_visible_in_tree()
				and card.play_button.get_global_rect().position.y >= card.rewards_section.get_global_rect().end.y,
				"An available lesson keeps the same titled Rewards section and places Play below it without a lock alert")
			story.capture("available-level-reward-section")
		)

		await tests.it("shows locked boss review details with a prerequisite instead of Play", func() -> void:
			await story.open_map()
			var before: Dictionary = PD.serialize()
			await story.select_level("forest_boss")
			var card: MapLevelCard = story.map_ui.level_card
			tests.check(card.level_title.text == DR.level_by_id("forest_boss").display_name
				and card.learning_title.is_visible_in_tree() and card.learning_title.text == "Повторение тем зоны"
				and card.learning_summary.is_visible_in_tree()
				and card.learning_summary.text.contains("всех тем этой зоны")
				and card.topic_tags.is_visible_in_tree() and card.topic_tags.get_child_count() == 1
				and (card.topic_tags.get_child(0) as TopicTag).text == "Повторение",
				"A locked boss reveals its review title, description and tag just like an available boss")
			tests.check(card.rewards_section.is_visible_in_tree() and card.rewards.get_child_count() == 1
				and not card.play_button.is_visible_in_tree() and card.unlock_alert.is_visible_in_tree()
				and card.unlock_alert.kind == UIAlert.Kind.WARNING
				and card.unlock_alert.message == "Сначала пройди «Пропавшие слова».",
				"The boss reward remains visible and its prerequisite replaces Play")
			tests.check(card.get_global_rect().encloses(card.learning_summary.get_global_rect())
				and card.get_global_rect().encloses(card.unlock_alert.get_global_rect())
				and story.map_ui.preview_layout.get_global_rect().encloses(card.get_global_rect())
				and card.unlock_alert.get_global_rect().position.y >= card.rewards_section.get_global_rect().end.y,
				"The longer boss review description and prerequisite fit inside the card")
			story.capture("locked-boss-full-details")
			tests.check(PD.serialize() == before, "Previewing the locked boss does not grant access or alter progress")
		)

		await tests.it("keeps the island chain navigable within the sea canvas", func() -> void:
			for level: CampaignLevelData in DR.data.campaign.all_levels():
				PD.campaign.level_ratings[level.id] = Constants.LevelState.COMPLETED
			PD.campaign.last_level_id = "forest_boss"
			story.refresh_player()
			await story.open_map()
			var forest: MapIsland = story.map_canvas.get_node("Forest") as MapIsland
			var robots: MapIsland = story.map_canvas.get_node("Robots") as MapIsland
			var final_zone: ZoneData = DR.data.campaign.zones[-1]
			var final_level: CampaignLevelData = final_zone.levels[-1]
			var final_island: MapIsland = story.map_canvas.island_for_zone(final_zone.id)
			var camera: MapCamera = story.map.get_node("%MapCamera") as MapCamera
			var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
			tests.check(story.marker("forest_boss").state == Constants.LevelState.COMPLETED
				and story.marker("forest_boss").accessibility_description == "Пройден"
				and LevelMarker.artwork_radius(story.marker("forest_boss").level) == 60.0
				and LevelMarker.artwork_radius(story.marker("forest_nouns").level) == 42.0,
				"A completed boss uses the same green result as an ordinary level and a visibly larger point")
			story.capture("completed-boss-marker")
			tests.check(is_equal_approx(robots.position.x - forest.get_rect().end.x, 280.0)
				and absf(robots.position.y - forest.position.y) <= 230.0,
				"The next island continues to the right across a navigable sea gap")
			tests.check(story.map_canvas.size == camera.world_size
				and Rect2(Vector2.ZERO, camera.world_size).encloses(final_island.get_rect()),
				"The scrollable canvas and camera include the final island")
			await story.select_level("robots_nouns")
			var robot_marker: LevelMarker = story.marker("robots_nouns")
			tests.check(PD.campaign.last_level_id == "robots_nouns"
				and panda.position.is_equal_approx(robot_marker.position + robot_marker.size * 0.5 + robots.position),
				"Choosing the next island moves the panda along the real route and remembers the destination")
			await story.click(story.map_ui.level_card.close_button)
			var saved: Dictionary = PD.serialize()
			await _pan_map_to(final_island.get_global_rect().get_center())
			tests.check(PD.serialize() == saved and not story.map_ui.is_level_preview_visible(),
				"Browsing forward along the chain neither selects a lesson nor moves the panda or progress")
			story.capture("map-island-browsing")
			await _pan_map_to(camera.world_size * 2.0)
			var sea: TextureRect = story.map.get_node("Sea") as TextureRect
			var visible: Rect2 = get_viewport().get_visible_rect()
			var to_world: Transform2D = story.map_canvas.get_canvas_transform().affine_inverse()
			tests.check(camera.position.is_equal_approx(camera.world_size)
				and sea.get_global_rect().has_point(to_world * visible.position)
				and sea.get_global_rect().has_point(to_world * visible.end),
				"Panning to the map boundary clamps the camera and keeps sea artwork behind the full viewport")
			await story.select_level(final_level.id)
			tests.check(PD.selected_level_id == final_level.id and PD.campaign.last_level_id == final_level.id
				and story.map_ui.level_card.level_title.text == final_level.display_name,
				"The final island remains selectable after a long horizontal scroll")
			await story.click(story.map_ui.level_card.close_button)
			story.capture("map-final-arrival")
			await _pan_map_to(final_island.get_global_rect().get_center())
			story.capture("map-final-overview")
		)

		await tests.it("zooms out to browse nearby islands and still lets the player choose a lesson", func() -> void:
			for level: CampaignLevelData in DR.zone_by_id("forest").levels:
				PD.campaign.level_ratings[level.id] = Constants.LevelState.COMPLETED
			PD.campaign.last_level_id = "forest_boss"
			story.refresh_player()
			await story.open_map()
			var camera: MapCamera = story.map.camera
			var ui: MapUI = story.map_ui
			var forest: MapIsland = story.map_canvas.island_for_zone("forest")
			var robots: MapIsland = story.map_canvas.island_for_zone("robots")
			var viewport: Rect2 = get_viewport().get_visible_rect()
			await _pan_map_to((forest.get_global_rect().get_center() + robots.get_global_rect().get_center()) * 0.5)
			var original: Dictionary = PD.serialize()
			story.capture("map-zoom-100")
			for step: int in 6:
				await story.click(ui.zoom_out_button)
			var transform: Transform2D = story.map_canvas.get_canvas_transform()
			tests.check(camera.zoom.is_equal_approx(Vector2.ONE * 0.5)
				and ui.zoom_out_button.disabled and not ui.zoom_in_button.disabled
				and viewport.encloses(transform * forest.get_global_rect())
				and viewport.encloses(transform * robots.get_global_rect()),
				"At the zoom-out limit both neighboring islands fit together in the viewport")
			tests.check(PD.serialize() == original and not ui.is_level_preview_visible(),
				"Zooming only browses the map; it does not select a lesson")
			story.capture("map-zoom-50")

			var wheel: InputEventMouseButton = InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP
			wheel.position = viewport.get_center() + Vector2(220, -110)
			wheel.pressed = true
			wheel.ctrl_pressed = true
			wheel.factor = 1.0
			var under_pointer: Vector2 = transform.affine_inverse() * wheel.position
			get_viewport().push_input(wheel, true)
			await story.frames()
			tests.check(camera.zoom.is_equal_approx(Vector2.ONE * 0.6)
				and (story.map_canvas.get_canvas_transform() * under_pointer).distance_to(wheel.position) < 1.0,
				"With Ctrl-scroll the map stays anchored at the pointer")
			var pinch: InputEventMagnifyGesture = InputEventMagnifyGesture.new()
			pinch.position = wheel.position
			pinch.factor = 0.75
			get_viewport().push_input(pinch, true)
			await story.frames()
			tests.check(camera.zoom.is_equal_approx(Vector2.ONE * 0.5) and ui.zoom_out_button.disabled,
				"A trackpad zoom gesture stays within the same zoom limits")
			await story.select_level("robots_nouns")
			tests.check(PD.campaign.last_level_id == "robots_nouns" and ui.is_level_preview_visible()
				and camera.zoom.is_equal_approx(Vector2.ONE * 0.5),
				"A tap still selects the correct lesson and travel preserves the overview zoom")
			await story.click(ui.level_card.close_button)
			await _pan_map_to(camera.world_size * 2.0)
			var sea: TextureRect = story.map.get_node("Sea") as TextureRect
			transform = story.map_canvas.get_canvas_transform()
			tests.check(sea.get_global_rect().grow(0.5).encloses(transform.affine_inverse() * viewport),
				"At the world edge the sea still fills the viewport at the widest zoom")
			for step: int in 6:
				await story.click(ui.zoom_in_button)
			tests.check(camera.zoom.is_equal_approx(Vector2.ONE) and ui.zoom_in_button.disabled,
				"The player can return to the original view but cannot zoom beyond it")
		)

		await tests.it("pinches the map on touch without selecting a lesson until the next tap", func() -> void:
			await story.open_map()
			var camera: MapCamera = story.map.camera
			var level: LevelMarker = story.marker("forest_nouns")
			var first: Vector2 = level.get_global_transform_with_canvas() * (level.size * 0.5)
			var second: Vector2 = first + Vector2(240.0, 0.0)
			var original: Dictionary = PD.serialize()
			var emulated: InputEventMouseButton = InputEventMouseButton.new()
			emulated.device = InputEvent.DEVICE_ID_EMULATION
			emulated.button_index = MOUSE_BUTTON_LEFT
			emulated.position = first
			emulated.pressed = true
			_map_touch(0, first, true)
			get_viewport().push_input(emulated, true)
			_map_touch(1, second, true)
			var drag: InputEventScreenDrag = InputEventScreenDrag.new()
			drag.index = 1
			drag.position = first.lerp(second, 0.5)
			get_viewport().push_input(drag, true)
			await story.frames()
			tests.check(camera.zoom.is_equal_approx(Vector2.ONE * 0.5) and story.map_ui.zoom_out_button.disabled,
				"Moving two touches closer together zooms out to the same limit as the button")
			drag.position = second
			get_viewport().push_input(drag, true)
			await story.frames()
			tests.check(camera.zoom.is_equal_approx(Vector2.ONE) and story.map_ui.zoom_in_button.disabled,
				"Spreading the two touches returns to the original zoom")
			_map_touch(1, second, false)
			emulated.pressed = false
			get_viewport().push_input(emulated, true)
			_map_touch(0, first, false)
			await story.frames()
			tests.check(PD.serialize() == original and not story.map_ui.is_level_preview_visible(),
				"Releasing the pinch over the first lesson does not select it")
			_map_touch(0, first, true)
			emulated.pressed = true
			get_viewport().push_input(emulated, true)
			emulated.pressed = false
			get_viewport().push_input(emulated, true)
			_map_touch(0, first, false)
			await story.until(story.map_ui.is_level_preview_visible, "The next single-finger tap still opens the level preview")
		)

		await tests.it("follows the authored sea route in both directions", func() -> void:
			for level: CampaignLevelData in DR.data.campaign.all_levels():
				PD.campaign.level_ratings[level.id] = Constants.LevelState.COMPLETED
			PD.campaign.last_level_id = "lava_boss"
			story.refresh_player()
			await story.open_map()
			var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
			panda.travel_duration = 3.0
			panda.max_travel_duration = 3.0
			var lava: MapIsland = story.map_canvas.get_node("Lava") as MapIsland
			var dinosaurs: MapIsland = story.map_canvas.get_node("Dinosaurs") as MapIsland
			var path: PackedVector2Array = [lava.position + Vector2(1340, 440), dinosaurs.position + Vector2(220, 440)]
			for destination: String in ["dinosaurs_nouns", "lava_boss"]:
				var marker: LevelMarker = story.marker(destination)
				await _pan_map_to(marker.get_global_rect().get_center())
				story.press(marker)
				var follows_path: bool = true
				var runs_toward_target: bool = true
				var moving_frames: int = 0
				var foot: Bone2D = panda.rig.get_node("Motion/Skeleton2D/Hip/NearThigh/NearShin/NearFoot") as Bone2D
				var previous_pose: Vector2 = panda.rig.motion.to_local(foot.global_position)
				var previous_position: Vector2 = panda.position
				var samples: int = 0
				var deadline: int = Time.get_ticks_msec() + 5000
				while not story.map_ui.is_level_preview_visible() and Time.get_ticks_msec() < deadline:
					var distance: float = INF
					for segment: int in range(path.size() - 1):
						distance = minf(distance, panda.position.distance_to(Geometry2D.get_closest_point_to_segment(
							panda.position, path[segment], path[segment + 1])))
					follows_path = follows_path and distance < 0.1
					if not panda.position.is_equal_approx(previous_position):
						runs_toward_target = runs_toward_target and panda.rig.player.current_animation == &"run" \
							and panda.rig.transform.x.dot(path[-1] - path[0]) > 0
						var pose: Vector2 = panda.rig.motion.to_local(foot.global_position)
						if not pose.is_equal_approx(previous_pose):
							moving_frames += 1
						previous_pose = pose
						previous_position = panda.position
					samples += 1
					await get_tree().process_frame
				tests.check(runs_toward_target and moving_frames > 1 and panda.rig.player.current_animation == &"idle",
					"The panda runs facing the destination and rests on arrival")
				tests.check(samples > 1 and follows_path and story.map_ui.is_level_preview_visible()
					and PD.campaign.last_level_id == destination and panda.position.distance_to(path[-1]) < 0.1,
					"The real panda follows the direct sea crossing between the rightmost boss and the next leftmost lesson, in either direction: " + destination)
				await story.click(story.map_ui.level_card.close_button)
				path.reverse()
		)

		await tests.it("scrolls equipment skills pets and enemies directly on their tiles", func() -> void:
			await story.open_map()
			await story.open_shop()
			await _check_catalog_scroll(story.shop.catalog_scroll, "Equipment")
			var tabs: TabBar = (story.shop.get_node("%Tabs") as TabContainer).get_tab_bar()
			await story.click_at(tabs.get_global_transform_with_canvas() * tabs.get_tab_rect(1).get_center())
			var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("attack"))])
			await _check_catalog_scroll(loadout.catalog_scroll, "Skills")
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("tactic"))])
			await _check_catalog_scroll(loadout.catalog_scroll, "Pets")
			story.capture("pet-catalog-after-swipe")
			await story.close_shop()
			await story.click(story.map_ui.codex_button)
			var codex: BaseDialog = story.map.dialog_manager.current_dialog
			if not tests.check(codex != null and codex.has_node("%Catalog"), "Enemy codex opens"):
				return
			await _check_catalog_scroll(codex.get_node("%Catalog") as ScrollContainer, "Enemies")
		)

		await tests.it("shows rarity consistently in catalog details and combat", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)])
			PD.campaign.owned_item_ids.append("rootbreaker")
			PD.campaign.owned_skill_ids.append("lab_caustic_splash")
			story.prepare_profile(PD.player.money, {"forest_nouns": Constants.LevelState.GOLD,
				"lab_nouns": Constants.LevelState.GOLD, "lab_boss": Constants.LevelState.GOLD})
			await story.open_map()
			await story.open_shop()
			var catalog: BuildCatalog = story.shop.get_node("%ItemGroups") as BuildCatalog
			var equipment: CatalogGroup = catalog.get_child(0) as CatalogGroup
			tests.check(catalog.get_child_count() == 1 and not equipment.heading.visible
				and equipment.entries.columns == 4 and equipment.entry_count() == catalog.entry_ids().size(),
				"All equipment shares one four-column grid without rarity headings")
			var tile: CatalogTile = await story.select_item("rootbreaker")
			var copies: Array[CatalogTile] = catalog.entry_tiles("rootbreaker")
			tests.check(copies.size() == 1
				and tile.get_parent() == equipment.entries,
				"A weapon recommended for multiple builds appears once in the grid")
			var common_color: Color = (tile.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color
			var action: Button = story.shop.get_node("%ItemAction") as Button
			await story.click(action)
			tests.check(tile.equipped_badge.visible and tile.button_pressed
				and (tile.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color == common_color,
				"Equipping an owned item changes its badge and selection without replacing its rarity border")
			var epic_item: ItemData = DR.item_by_id("lab_sample_tongs")
			var item_tile: CatalogTile = await story.select_item(epic_item.id)
			var preview_frame: RarityFrame = story.shop.get_node("%ItemRarityFrame") as RarityFrame
			var item_rarity_color: Color = (item_tile.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color
			tests.check((preview_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color == item_rarity_color
				and item_rarity_color != common_color
				and (story.shop.get_node("%ItemAttack") as Label).text == "+%d" % epic_item.strength_bonus
				and action.text == "Купить за %d" % epic_item.price and action.disabled,
				"The selected equipment shows its own rarity, bonus and unaffordable purchase price")
			story.capture("rarity-catalog-epic-equipment")
			await story.select_item("lava_basalt_hammer")
			tests.check((preview_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color == common_color,
				"A locked item's frame remains neutral rather than revealing its rarity")
			var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
			var tab_bar: TabBar = tabs.get_tab_bar()
			await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
			var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("attack"))])
			var previous_element: int = -1
			var elements: Array[String] = ["Огонь", "Лёд", "Молния", "Яд", "Вода"]
			for child: Node in loadout.skill_catalog.get_children():
				var group: CatalogGroup = child as CatalogGroup
				var element: int = elements.find(group.heading.text)
				tests.check(group.heading.visible and element > previous_element and group.entry_count() > 0
					and group.entries.columns == 4, "Element grids have headings and omit empty categories")
				previous_element = element
			for id: String in loadout.skill_catalog.entry_ids():
				var entry: CatalogTile = loadout.skill_catalog.entry_control(id)
				tests.check((entry.get_parent().get_parent() as CatalogGroup).heading.text == elements[DR.skill_by_id(id).element],
					"Each skill belongs to its own element: " + id)
			tests.check(not loadout.skill_catalog.has_entry("common_heal"),
				"The attack catalog excludes support cards rather than mixing incompatible slots")
			var selected: SkillData = DR.skill_by_id("lab_caustic_splash")
			var skill_tile: CatalogTile = await story.select_skill(loadout, selected.display_name)
			var rarity_color: Color = (skill_tile.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color
			tests.check((skill_tile.get_parent().get_parent() as CatalogGroup).heading.text == elements[selected.element]
				and rarity_color != common_color
				and (loadout.skill_description.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color == rarity_color,
				"A skill appears in its element group with the same border in the list and details")
			story.capture("rarity-catalog-epic-skill")
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("ultimate"))])
			var ultimate: SkillData = DR.skill_by_id("lab_quarantine")
			var ultimate_tile: CatalogTile = await story.select_skill(loadout, ultimate.display_name)
			tests.check((ultimate_tile.get_parent().get_parent() as CatalogGroup).heading.text == elements[ultimate.element]
				and (ultimate_tile.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color == rarity_color
				and (loadout.skill_description.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color == rarity_color
				and loadout.skill_stats.get_child_count() == ultimate.effects.size()
				and loadout.skill_action.text == "Купить за %d" % ultimate.price and loadout.skill_action.disabled,
				"An unaffordable ultimate shows its rarity, every authored effect and its actual purchase price")
			story.capture("rarity-catalog-epic-ultimate")
			loadout.skill_scroll.ensure_control_visible(loadout.skill_action)
			await story.frames()
			tests.check(loadout.skill_scroll.get_global_rect().encloses(loadout.skill_action.get_global_rect()),
				"The skill scroll reaches the purchase control below the complete effect list")
			story.capture("rarity-catalog-epic-ultimate-price")
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("support"))])
			tests.check(loadout.skill_catalog.entry_tiles("common_heal").size() == 1
				and (loadout.skill_catalog.entry_control("common_heal").get_parent().get_parent() as CatalogGroup).heading.text == "Вода",
				"Shared healing appears once in the water grid regardless of its build recommendations")
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("attack"))])
			await story.select_skill(loadout, selected.display_name)
			await story.apply_skill(loadout)
			await story.close_shop()
			await story.play_level("forest_nouns")
			var battle_card: BattleSkillCard = story.skill_card("attack")
			var battle_frame_color: Color = battle_card.frame_material.get_shader_parameter("frame_color")
			tests.check(battle_frame_color.is_equal_approx(rarity_color)
				and battle_card.skill_icon.texture == selected.icon_texture,
				"The equipped skill keeps its selected illustration and rarity color in combat")
			story.capture("rarity-battle-frame")
		)

		await tests.it("removes obsolete equipment from an old paid collection", func() -> void:
			await story.open_map()
			await story.open_shop()
			var groups: BuildCatalog = story.shop.get_node("%ItemGroups") as BuildCatalog
			tests.check(not groups.has_entry("grove_call") and not groups.has_entry("space_orbital_beacon"),
				"A fresh shop does not offer removed equipment")
			await story.close_shop()
			var saved: Dictionary = PD.serialize()
			saved.player.money = 240
			saved.player.equipment_slots = [{"slot_id": "hand", "item_id": "grove_call"}]
			saved.campaign.owned_item_ids = ["grove_call", "lava_ember_lantern", "rootbreaker"]
			saved.campaign.unlocked_item_ids = ["space_orbital_beacon", "lab_field_analyzer"]
			PD.restore(saved)
			await story.open_shop()
			groups = story.shop.get_node("%ItemGroups") as BuildCatalog
			for id: String in ["grove_call", "space_orbital_beacon", "lava_ember_lantern", "lab_field_analyzer"]:
				tests.check(not groups.has_entry(id) and not PD.campaign.owned_item_ids.has(id)
					and not PD.campaign.unlocked_item_ids.has(id), "Removed equipment cannot return through old ownership or unlocks: " + id)
			tests.check(PD.player.equipment_slot("hand").item_id.is_empty() and PD.player.money == 240
				and PD.campaign.owned_item_ids == ["rootbreaker"],
				"Restoration empties the removed assignment without replacing it, refunding it or losing the surviving purchase")
			await story.select_item("rootbreaker")
			var action: Button = story.shop.get_node("%ItemAction") as Button
			tests.check(action.is_visible_in_tree() and not action.disabled and action.text == "Надеть",
				"The surviving paid item remains available without another purchase")
			await story.click(action)
			tests.check(PD.player.money == 240 and PD.player.equipment_slot("hand").item_id == "rootbreaker"
				and PD.campaign.owned_item_ids == ["rootbreaker"], "Reequipping the surviving purchase costs nothing")
			story.capture("removed-equipment-cleaned")
			var round_trip: Dictionary = PD.serialize()
			await story.close_shop()
			PD.restore(round_trip)
			tests.check(PD.serialize() == round_trip,
				"A second save round trip does not resurrect removed equipment or lose the current assignment")
		)

		await tests.it("fits weapon and headwear on the shared preview map and battle rig", func() -> void:
			PD.campaign.owned_item_ids.append_array(["robots_tesla_coil", "district_flat_cap"])
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(200)])
			story.refresh_player()
			await story.open_map()
			await story.open_shop()
			var preview: EquipmentPreview = story.shop.get_node("%PandaPreview") as EquipmentPreview
			var action: Button = story.shop.get_node("%ItemAction") as Button
			var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
			await story.select_item("robots_tesla_coil")
			await story.click(action)
			await story.select_item("district_flat_cap")
			await story.click(action)
			_check_equipment_pose(preview.rig, "robots_tesla_coil", "district_flat_cap", Vector2(256, 594))
			for sprite: Sprite2D in [preview.rig.hand_item, preview.rig.head_item]:
				var image: Image = sprite.texture.get_image()
				var used: Rect2 = Rect2(image.get_used_rect())
				used.position += sprite.offset - Vector2(image.get_size()) * 0.5
				var fits: bool = true
				for corner: Vector2 in [used.position, Vector2(used.end.x, used.position.y), used.end, Vector2(used.position.x, used.end.y)]:
					fits = fits and preview.get_global_rect().grow(1.0).has_point(sprite.get_global_transform_with_canvas() * corner)
				tests.check(fits, "The visible equipment silhouette fits inside the shop preview")
			story.capture("equipment-fit-preview")
			await story.click(action)
			tests.check(panda.rig.head_item.texture == null and panda.rig.left_ear.visible and panda.rig.right_ear.visible
				and panda.rig.hand_item.texture == DR.item_by_id("robots_tesla_coil").worn_texture,
				"Taking off a helmet clears the real map rig and restores both ears without removing its weapon")
			await story.click(action)
			await story.select_item("robots_tesla_coil")
			await story.click(action)
			tests.check(panda.rig.hand_item.texture == null and panda.rig.head_item.texture == DR.item_by_id("district_flat_cap").texture,
				"Taking off a weapon clears its sprite without dropping the equipped helmet")
			await story.click(action)
			await story.close_shop()
			tests.check(panda.rig.hand_item.texture == DR.item_by_id("robots_tesla_coil").worn_texture
				and panda.rig.head_item.texture == DR.item_by_id("district_flat_cap").texture
				and not panda.rig.left_ear.visible and not panda.rig.right_ear.visible,
				"The map receives both equipped items and the helmet's ear-concealment setting")
			await story.play_level("forest_nouns")
			await story.answer()
			var battle_rig: PandaRig = story.battle.player.visual.get_child(0) as PandaRig
			tests.check(battle_rig.hand_item.texture == DR.item_by_id("robots_tesla_coil").worn_texture
				and battle_rig.head_item.texture == DR.item_by_id("district_flat_cap").texture,
				"Starting combat carries the same equipment into the battle rig")
			story.capture("equipment-fit-battle")
		)

		await tests.it("holds the radio hammer by its shaft and swings it with the paw", func() -> void:
			PD.campaign.owned_item_ids.append("district_cassette_radio")
			story.refresh_player()
			await story.open_map()
			await story.open_shop()
			var action: Button = story.shop.get_node("%ItemAction") as Button
			await story.select_item("district_cassette_radio")
			await story.click(action)
			var preview: EquipmentPreview = story.shop.get_node("%PandaPreview") as EquipmentPreview
			var item: Sprite2D = preview.rig.hand_item
			var grip: Vector2 = Vector2(256, 594) - item.texture.get_size() * 0.5 + item.offset
			var angle: float = item.global_rotation
			tests.check(item.texture == DR.item_by_id("district_cassette_radio").worn_texture
				and item.to_global(grip).distance_to(preview.rig.grip.global_position) < 0.1
				and item.to_global(Vector2.UP).x > item.global_position.x,
				"The radio head points forward and the paw covers the handle")
			story.capture("radio-hammer")
			# At accelerated test speed the entire swing can fit between rendered frames.
			preview.rig.player.speed_scale = 1.0 / Engine.time_scale
			preview.rig.play_skill(PD.player.skill_slot("attack").skill)
			await story.until(func() -> bool: return absf(angle_difference(angle, item.global_rotation)) > 0.4,
				"The radio swings with the attacking paw")
			tests.check(item.to_global(grip).distance_to(preview.rig.grip.global_position) < 0.1,
				"The handle stays in the paw during the swing")
			await story.close_shop()
		)

		await tests.it("fits all five bonuses in either slot and conceals locked item details", func() -> void:
			for id: String in ["rootbreaker", "robots_capacitor_crown"]:
				var prepared: ItemData = DR.item_by_id(id).duplicate() as ItemData
				if id == "robots_capacitor_crown":
					prepared.display_name = "Корона смотрителя грозовой башни и хранителя заряженных кристаллов"
				prepared.health_bonus = 4
				prepared.strength_bonus = 1
				prepared.magic_bonus = 2
				prepared.physical_defense_bonus = 2
				prepared.magic_defense_bonus = 1
				story.prepare_item(prepared)
				PD.campaign.owned_item_ids.append(id)
			story.refresh_player()
			await story.open_map()
			var before: Dictionary = PD.serialize()
			await story.open_shop()
			var description: Label = story.shop.get_node("%ItemDescription") as Label
			var icon: TextureRect = story.shop.get_node("%ItemIcon") as TextureRect
			var stats: GridContainer = story.shop.get_node("%ItemStats") as GridContainer
			var section: Control = story.shop.get_node("%ItemSection") as Control
			var details: ScrollContainer = story.shop.get_node("%DescriptionScroll") as ScrollContainer
			var health: Label = story.shop.get_node("%ItemHealth") as Label
			var strength: Label = story.shop.get_node("%ItemAttack") as Label
			var physical_defense: Label = story.shop.get_node("%ItemDefense") as Label
			var magic: SkillParameter = story.shop.get_node("%ItemMagic") as SkillParameter
			var defense: SkillParameter = story.shop.get_node("%ItemMagicDefense") as SkillParameter
			await story.select_item("rootbreaker")
			var preview_size: Vector2 = icon.size
			for id: String in ["rootbreaker", "robots_capacitor_crown"]:
				await story.select_item(id)
				var item: ItemData = DR.item_by_id(id)
				tests.check(description.is_visible_in_tree() and description.text.ends_with(item.description)
					and not description.text.is_empty() and icon.texture == item.texture,
					"An owned item displays its own artwork and authored description: " + id)
				_check_item_stats_grid(stats, section)
				tests.check(icon.get_global_rect().end.x <= stats.get_global_rect().position.x
					and maxf(icon.get_global_rect().end.y, stats.get_global_rect().end.y) <= details.get_global_rect().position.y,
					"Artwork and bonuses fit side by side above the description")
				tests.check(icon.size.is_equal_approx(preview_size),
					"Item artwork keeps its size even when the name wraps")
				tests.check(health.is_visible_in_tree() and health.text == "+4"
					and strength.is_visible_in_tree() and strength.text == "+1"
					and physical_defense.is_visible_in_tree() and physical_defense.text == "+2"
					and magic.is_visible_in_tree() and magic.parameter_value.text == "+2"
					and defense.is_visible_in_tree() and defense.parameter_value.text == "+1",
					"Weapons can show HP and unequal defenses; headwear can show strength and intellect: " + id)
				story.capture("item-details-" + id)
			await story.select_item("dinosaurs_amber_crown")
			var locked: Label = story.shop.get_node("%ItemDescription") as Label
			tests.check(locked.text.contains("кубок") and locked.text.contains("85%") and not locked.text.contains(DR.item_by_id("dinosaurs_amber_crown").description),
				"A locked item's requirement replaces the description rather than leaking hidden content")
			tests.check(icon.size.is_equal_approx(preview_size),
				"The locked item's preview has the same size as the owned item's preview")
			_check_item_stats_grid(stats, section)
			story.capture("item-details-locked")
			tests.check(PD.serialize() == before, "Reading known and locked item details never changes purchases, wallet or equipped gear")
		)

		await tests.it("explains encountered enemies without revealing unknown skills", func() -> void:
			PD.campaign.encountered_enemy_ids.append_array(["forest_stump", "computer_boss_1"])
			await story.open_map()
			var before: Dictionary = PD.serialize()
			await story.click(story.map_ui.codex_button)
			var codex: BaseDialog = story.map.dialog_manager.current_dialog
			if not tests.check(codex != null, "The real codex control opens the encountered enemy's entry"):
				return
			var portrait: TextureRect = codex.get_node("%EnemyPortrait") as TextureRect
			var portrait_size: Vector2 = portrait.size
			var skills: VBoxContainer = codex.get_node("%Skills") as VBoxContainer
			if not tests.check(skills.get_child_count() == 1, "The encountered stump lists its one combined skill"):
				return
			var description: SkillDescription = skills.get_child(0) as SkillDescription
			tests.check(not description.rarity_frame.visible,
				"Enemy skill descriptions do not use player rarity frames")
			tests.check(description.scene_file_path == "res://components/ui/dialog_codex/ui_codex_skill_card.tscn"
				and description.theme_type_variation == &"CatalogSection"
				and description.get_theme_stylebox("panel") is StyleBoxFlat
				and description.title.text == "Живая кора"
				and description.title.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
				and description.title.get_theme_font_size("font_size") == 44
				and description.description.is_visible_in_tree()
				and description.description.text == "Вода · " + preload("res://game_data/skill/monsters/living_bark.tres").description + " Каждые 3 применения дают щит на 25 HP."
				and description.icon.custom_minimum_size == Vector2(200, 200)
				and description.icon.texture == preload("res://game_data/skill/monsters/living_bark.tres").icon_texture,
				"Each codex skill has its own framed card with a large heading, short description and unique illustration")
			var damage: SkillEffectRow = description.skill_stats.get_child(0) as SkillEffectRow
			var armor: SkillEffectRow = description.skill_stats.get_child(1) as SkillEffectRow
			tests.check(description.skill_stats.get_child_count() == 2
				and damage.description.text == "Наносит физический урон панде."
				and damage.formula.parameter_value.text == "×1 = 1"
				and damage.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.STRENGTH)
				and armor.formula.parameter_value.text == "+50%"
				and damage.scene_file_path == "res://components/ui/ui_skill_effect_row.tscn"
				and armor.scene_file_path == damage.scene_file_path
				and damage.theme_type_variation == &"SkillEffectCard" and armor.theme_type_variation == &"SkillEffectCard"
				and damage.get_global_rect().end.y <= armor.get_global_rect().position.y,
				"Enemy skills use the same separate effect mini-cards and calculate from the enemy's own strength, not the panda's")
			var formula_bounds: Rect2 = damage.formula.icon.get_global_rect().merge(damage.formula.parameter_value.get_global_rect())
			tests.check(absf(formula_bounds.get_center().x - damage.get_global_rect().get_center().x) <= 1.0
				and description.title.get_global_rect().end.y <= description.description.get_global_rect().position.y
				and description.title.get_parent() == description.description.get_parent()
				and description.description.get_global_rect().end.y <= description.icon.get_global_rect().position.y
				and description.description.get_global_rect().end.y <= description.skill_stats.get_global_rect().position.y
				and description.icon.get_global_rect().end.x <= description.skill_stats.get_global_rect().position.x
				and description.get_global_rect().encloses(description.title.get_global_rect())
				and description.get_global_rect().encloses(description.description.get_global_rect())
				and description.get_global_rect().encloses(description.icon.get_global_rect())
				and description.get_global_rect().encloses(damage.get_global_rect())
				and description.get_global_rect().encloses(armor.get_global_rect()),
				"The heading and description sit above both columns; the lower row places the illustration left and effect subcards right")
			var entry_scroll: ScrollContainer = codex.get_node("%EntryScroll") as ScrollContainer
			tests.check(entry_scroll.is_ancestor_of(description)
				and entry_scroll.find_children("*", "ScrollContainer", true, false).is_empty(),
				"The skill card stays inside the enemy entry's one scroll without adding a nested scroll")
			story.capture("codex-two-column-skill-card")
			var entries: VBoxContainer = codex.get_node("%Entries") as VBoxContainer
			var catalog: ScrollContainer = codex.get_node("%Catalog") as ScrollContainer
			var summoner: CatalogTile
			for node: Node in entries.find_children("*", "Button", true, false):
				var tile: CatalogTile = node as CatalogTile
				if tile != null and tile.accessibility_name == DR.enemy_by_id("computer_boss_1").display_name:
					summoner = tile
					break
			if tests.check(summoner != null, "The encountered summoner has a real codex entry"):
				catalog.ensure_control_visible(summoner)
				await story.frames()
				await story.click(summoner)
				var summon_card: SkillDescription = skills.get_child(0) as SkillDescription
				var summon_effect: SkillEffectRow = summon_card.skill_stats.get_child(0) as SkillEffectRow
				tests.check(skills.get_child_count() == 1 and summon_card.skill_stats.get_child_count() == 1
					and summon_card.title.text == "Призыв сабагентов"
					and summon_effect.formula.parameter_value.text == "4"
					and summon_effect.description.text == "Призывает до 4 союзников на свободные места: Мини-Клод · Искра. Живых бойцов не заменяет.",
					"The codex explains the enemy's real summon instead of a pet or removed attack")
				entry_scroll.ensure_control_visible(summon_card)
				await story.frames()
				tests.check(summon_effect.get_global_rect().encloses(summon_effect.description.get_global_rect()),
					"The complete summon description fits inside its ordinary effect card")
				story.capture("codex-enemy-summon")
			var concealed: CatalogTile
			for node: Node in entries.find_children("*", "Button", true, false):
				if node is not CatalogTile:
					continue
				var tile: CatalogTile = node as CatalogTile
				if tile.accessibility_name == "???":
					concealed = tile
					break
			if tests.check(concealed != null, "The codex also contains an unencountered enemy"):
				tests.check(not concealed.rarity_frame.visible, "Codex creatures retain their neutral non-rarity styling")
				catalog.ensure_control_visible(concealed)
				await story.frames()
				await story.click(concealed)
				tests.check((codex.get_node("%EnemyName") as Label).text == "???" and skills.get_child_count() == 0
					and (codex.get_node("%UnknownSkillsSection") as Control).is_visible_in_tree(),
					"Selecting an unknown enemy clears all real skill descriptions instead of leaking names, artwork or calculations")
				tests.check(portrait.size.is_equal_approx(portrait_size),
					"The unknown enemy's silhouette has the same portrait area as the encountered enemy")
				story.capture("codex-unknown-portrait")
			await story.click(codex.get_node("%CloseButton") as Button)
			tests.check(PD.serialize() == before, "Reading known and unknown enemy skills never changes purchases, loadout or campaign progress")
		)

		await tests.it("opens the codex on demand with original creature textures", func() -> void:
			PD.campaign.encountered_enemy_ids.append("forest_boss")
			await story.open_map()
			var manager: DialogManager = story.map.dialog_manager
			tests.check(not manager.find_children("*", "", true, false).any(func(node: Node) -> bool:
				return node is BaseDialog),
				"The map starts without hidden shop or codex instances")
			var before: Dictionary = PD.serialize()
			await story.click(story.map_ui.codex_button)
			var codex: BaseDialog = story.map.dialog_manager.current_dialog
			var entries: VBoxContainer = codex.get_node("%Entries") as VBoxContainer
			var catalog: ScrollContainer = codex.get_node("%Catalog") as ScrollContainer
			var portrait: TextureRect = codex.get_node("%EnemyPortrait") as TextureRect
			var enemy: EnemyData = DR.data.enemies["forest_boss"]
			var selected: CatalogTile
			for node: Node in entries.find_children("*", "Button", true, false):
				if node is CatalogTile and (node as CatalogTile).accessibility_name == enemy.display_name:
					selected = node as CatalogTile
					break
			if not tests.check(selected != null, "The codex contains the known creature"):
				return
			catalog.ensure_control_visible(selected)
			await story.frames()
			await story.click(selected)
			tests.check(portrait.texture == enemy.texture and selected.artwork.texture == enemy.texture,
				"Thumbnail and portrait use the original texture directly")
			for view: TextureRect in [portrait, selected.artwork]:
				tests.check(view.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					and view.expand_mode == TextureRect.EXPAND_IGNORE_SIZE and view.is_visible_in_tree(),
					"Both views center the full texture without stretching or cropping")
			story.capture("codex-portrait")
			await story.click(codex.get_node("%CloseButton") as Button)
			await story.frames()
			tests.check(not is_instance_valid(codex) and manager.dialog_root.get_child_count() == 0
				and not get_tree().paused, "Closing the codex releases its cards and resumes the map")
			await story.click(story.map_ui.codex_button)
			tests.check(manager.current_dialog != null and get_tree().paused, "The codex opens again")
			await story.click(manager.current_dialog.get_node("%CloseButton") as Button)
			tests.check(PD.serialize() == before, "Comparing creature sizes in the codex changes no player progress")
		)

		await tests.it("distinguishes effect symbols recipients and source stats", func() -> void:
			var guard: SkillData = StorySkills.magic_guard()
			var poison_skill: SkillData = StorySkills.poison_volley()
			var tide_hit: SkillEffectData = StorySkills.damage(1.0, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.ALL_OPPONENTS)
			tide_hit.damage_type = SkillEffectData.DamageType.MAGICAL
			tide_hit.damage_symbol = Constants.DamageSymbol.WATER
			var tide: SkillData = StorySkills.skill("fixture_tide", [tide_hit])
			var bleed: SkillEffectData = StorySkills.damage(0.2, SkillEffectData.Kind.POISON, 2, SkillEffectData.Target.ALL_OPPONENTS)
			bleed.damage_symbol = Constants.DamageSymbol.BLEEDING
			var bleeding_skill: SkillData = StorySkills.skill("fixture_bleeding", [StorySkills.damage(0.2), bleed], "ultimate")
			var whirlpool: SkillData = DR.skill_by_id("mage_ice_storm").duplicate() as SkillData
			var cancellation: SkillEffectData = whirlpool.effects[1].duplicate() as SkillEffectData
			cancellation.duration = 2
			whirlpool.effects = [whirlpool.effects[0], cancellation]
			for skill: SkillData in [guard, poison_skill, tide, bleeding_skill, whirlpool]:
				story.prepare_skill(skill)
				PD.campaign.owned_skill_ids.append(skill.id)
			PD.campaign.owned_skill_ids.append_array(["warrior_armor_piercing_strike", "mage_fireball", "mage_collapse"])
			await story.open_map()
			var status: PandaStatus = story.map_ui.panda_status
			tests.check(status.magic_stat.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC)
				and status.magic_stat.icon.texture == preload("res://assets/images/icons/stats/intelligence.png")
				and status.magic_stat.tooltip_text.is_empty()
				and status.magic_stat.parameter_value.accessibility_name == "Интеллект: 5"
				and status.magic_defense_stat.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC_DEFENSE)
				and status.magic_stat.icon.texture != status.magic_defense_stat.icon.texture
				and not status.defense_value.text.contains("/"),
				"Player stats give magical defense its own icon and value instead of merging both defenses")
			tests.check(status.attack_value.text == "5" and status.magic_stat.parameter_value.text == "5"
				and status.defense_value.text == "0" and status.magic_defense_stat.parameter_value.text == "0"
				and not status.has_node("%SummoningStat"),
				"The map shows whole stat values without redundant decimal points or zeroes")
			await story.open_shop()
			var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
			var tab_bar: TabBar = tabs.get_tab_bar()
			await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
			var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("attack"))])
			await story.select_skill(loadout, DR.skill_by_id("warrior_armor_piercing_strike").display_name)
			var damage: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			var debuff: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
			tests.check(loadout.skill_stats.get_child_count() == 3 and debuff.formula.parameter_value.text == "−40%"
				and debuff.effect_icon.texture == SkillText.DEBUFF
				and debuff.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.PHYSICAL_DEFENSE)
				and debuff.description.text == "Снижает физическую защиту у одного врага на 2 входящих попадания."
				and damage.get_global_rect().end.y <= debuff.get_global_rect().position.y,
				"Armor piercing lists damage above a shield icon and minus percentage, then explains whose defense falls and for how long")
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("support"))])
			await story.select_skill(loadout, guard.display_name)
			var buff: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			var magic_buff: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
			tests.check(buff.formula.parameter_value.text == "+40%"
				and buff.effect_icon.texture == SkillText.BUFF
				and buff.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC_DEFENSE)
				and buff.description.text == "Повышает магическую защиту у себя на 4 входящих попадания.",
				"Magic shield visibly buffs self magical defense rather than looking like enemy weakening or generic magic")
			tests.check(magic_buff.formula.parameter_value.text == "+20%"
				and magic_buff.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC)
				and magic_buff.description.text == "Повышает интеллект у себя на 2 атаки.",
				"The second magical-shield effect buffs the magic stat instead of showing a separate damage bonus")
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("attack"))])
			await story.select_skill(loadout, DR.skill_by_id("mage_fireball").display_name)
			var nettle: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			var sting: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
			tests.check(nettle.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC)
				and sting.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC)
				and nettle.effect_icon.texture == preload("res://assets/images/icons/skills/fireball.png")
				and sting.effect_icon.texture == nettle.effect_icon.texture
				and nettle.description.text == "Наносит огненный урон одному врагу."
				and sting.description.text == "Наносит огненный урон одному врагу каждый ход. Действует 2 хода.",
				"Fireball distinguishes the initial hit from the burn and uses intellect for both")
			await story.select_skill(loadout, poison_skill.display_name)
			var hit: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			var poison: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
			tests.check(hit.description.text == "Наносит физический урон всем врагам." and hit.formula.parameter_value.text == "×0.2 = 1"
				and poison.formula.parameter_value.text == "×0.2 = 1"
				and hit.formula.icon.texture == preload("res://assets/images/icons/stats/strength.png")
				and poison.formula.icon.texture == preload("res://assets/images/icons/stats/strength.png")
				and hit.effect_icon.texture == preload("res://assets/images/icons/rough/attack.png")
				and poison.effect_icon.texture == preload("res://assets/images/icons/skills/poison.png")
				and poison.description.text == "Наносит урон ядом всем врагам каждый ход. Действует 2 хода."
				and not poison.formula.tooltip_text.contains("пропадают")
				and hit.get_global_rect().end.y <= poison.get_global_rect().position.y,
				"The sword and green poison drop identify effects while both lower calculations use the biceps strength stat")
			story.capture("skill-effect-list")
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("attack"))])
			await story.select_skill(loadout, tide.display_name)
			var water: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			tests.check(water.effect_icon.texture == preload("res://assets/images/icons/damage/water.png")
				and water.formula.icon.texture == preload("res://assets/images/icons/stats/intelligence.png")
				and water.description.text == "Наносит урон водой всем врагам.",
				"The tidal-wave card uses water above its independent intellect calculation")
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("ultimate"))])
			await story.select_skill(loadout, "Коллапс")
			var magic_hit: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			tests.check(magic_hit.effect_icon.texture == preload("res://assets/images/icons/stats/magical_damage.png")
				and magic_hit.formula.icon.texture == preload("res://assets/images/icons/stats/intelligence.png")
				and magic_hit.description.text == "Наносит магический урон всем врагам.",
				"Collapse distinguishes magical damage from the intellect icon used by its source calculation")
			await story.select_skill(loadout, bleeding_skill.display_name)
			var bleeding: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
			tests.check(bleeding.effect_icon.texture == preload("res://assets/images/icons/damage/bleeding.png")
				and bleeding.effect_icon.texture != preload("res://assets/images/icons/skills/poison.png")
				and bleeding.formula.icon.texture == preload("res://assets/images/icons/stats/strength.png")
				and bleeding.description.text == "Наносит урон кровотечением всем врагам каждый ход. Действует 2 хода.",
				"Bleeding has a red drop, not the poison symbol, and retains its physical source stat")
			await story.select_skill(loadout, DR.skill_by_id("mage_ice_storm").display_name)
			var wave: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			var freeze: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
			tests.check(wave.effect_icon.texture == preload("res://assets/images/icons/skills/ice.png")
				and wave.description.text == "Наносит урон льдом одному врагу."
				and freeze.effect_icon.texture == preload("res://assets/images/effects/particles/snowflake.png")
				and not freeze.formula.icon.visible
				and freeze.formula.parameter_value.text == "1/3"
				and freeze.description.text == "При накоплении 3 меток цель пропускает действие.",
				"The whirlpool explains how frost accumulates before a single skipped action")
			tests.check(absf(freeze.formula.parameter_value.get_global_rect().get_center().x
				- freeze.get_global_rect().get_center().x) <= 1.0,
				"An unscaled effect also centers its calculation when there is no source-stat icon")
			loadout.skill_scroll.ensure_control_visible(freeze)
			await story.frames()
			story.capture("damage-symbols-freeze")
		)

		await tests.it("shows a pet's own skill and clears it for other or locked selections", func() -> void:
			PD.campaign.unlocked_skill_ids.append_array(["ice_snow_fox", "summoner_first_helper"])
			story.refresh_player()
			await story.open_map()
			await story.open_shop()
			var before: Dictionary = PD.serialize()
			var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
			var tab_bar: TabBar = tabs.get_tab_bar()
			await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
			var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("tactic"))])
			var summon: SkillData = DR.skill_by_id("ice_snow_fox")
			var pet_action: SkillData = summon.pet.actor.skills[0]
			await story.select_skill(loadout, summon.display_name)
			var pet_card: SkillDescription = loadout.pet_skill_description
			tests.check(pet_card.is_visible_in_tree()
				and pet_card.title.text == pet_action.display_name
				and not pet_card.art_section.visible and not pet_card.icon.is_visible_in_tree()
				and not pet_card.rarity_frame.is_visible_in_tree()
				and pet_card.skill_stats.get_child_count() == pet_action.effects.size(),
				"An unlocked summon shows the selected pet action and every effect without a duplicated illustration")
			var summon_card: SkillDescription = loadout.skill_description
			var preview_size: Vector2 = summon_card.icon.size
			tests.check(summon_card.icon.is_visible_in_tree()
				and summon_card.icon.texture == summon.icon_texture
				and summon_card.description.is_visible_in_tree()
				and summon_card.description.text.begins_with(SkillText.element_name(summon) + " · " + summon.description)
				and not summon_card.skill_stats.visible and summon_card.skill_stats.get_child_count() == 0,
				"The summon has one main illustration and a plain explanation, without a separate pet-symbol effect card or a meaningless count")
			tests.check(summon_card.art_section.get_global_rect().end.y <= summon_card.description.get_global_rect().position.y
				and summon_card.description.get_global_rect().end.y <= pet_card.title.get_global_rect().position.y
				and pet_card.title.get_global_rect().end.y <= pet_card.skill_stats.get_global_rect().position.y,
				"Pet details read top to bottom: illustration, summon description, then the named pet skill and its effects")
			story.capture("pet-summon-description")
			var first_effect: SkillEffectRow = pet_card.skill_stats.get_child(0) as SkillEffectRow
			var last_effect: SkillEffectRow = pet_card.skill_stats.get_child(pet_card.skill_stats.get_child_count() - 1) as SkillEffectRow
			tests.check(not first_effect.description.text.is_empty() and not first_effect.formula.parameter_value.text.is_empty()
				and pet_card.get_global_rect().encloses(pet_card.title.get_global_rect())
				and pet_card.get_global_rect().encloses(last_effect.get_global_rect()),
				"Pet effects have readable descriptions and values and fit inside their detail card")
			loadout.skill_scroll.ensure_control_visible(pet_card.title)
			await story.frames()
			story.capture("pet-skill-name-and-effects")
			loadout.skill_scroll.ensure_control_visible(last_effect)
			await story.frames()
			tests.check(loadout.skill_scroll.get_global_rect().encloses(last_effect.get_global_rect()),
				"The player can scroll to the final pet effect without it being clipped")
			story.capture("pet-skill-all-effects")
			var healer: SkillData = DR.skill_by_id("summoner_first_helper")
			await story.select_skill(loadout, healer.display_name)
			var strike: SkillEffectRow = pet_card.skill_stats.get_child(0) as SkillEffectRow
			tests.check(pet_card.title.text == healer.pet.actor.skills[0].display_name
				and not pet_card.art_section.visible
				and pet_card.skill_stats.get_child_count() == healer.pet.actor.skills[0].effects.size()
				and not strike.formula.parameter_value.text.is_empty() and not strike.description.text.is_empty()
				and summon_card.description.text == "Вода · " + healer.description + " Каждые 3 применения дают щит на 25 HP.",
				"Switching pets replaces the previous name and effects with the newly selected pet's details")
			loadout.skill_scroll.ensure_control_visible(strike)
			await story.frames()
			story.capture("pet-healer-strike")
			var heal: SkillEffectRow = pet_card.skill_stats.get_child(pet_card.skill_stats.get_child_count() - 1) as SkillEffectRow
			loadout.skill_scroll.ensure_control_visible(heal)
			await story.frames()
			tests.check(not heal.description.text.is_empty() and not heal.formula.parameter_value.text.is_empty()
				and loadout.skill_scroll.get_global_rect().encloses(heal.get_global_rect()),
				"The pet's healing effect is readable and reachable below its attack")
			story.capture("pet-skill-healing")
			await story.select_skill(loadout, DR.skill_by_id("summoner_crab").display_name)
			tests.check(not pet_card.visible and pet_card.icon.texture == null
				and pet_card.skill_stats.get_child_count() == 0 and not loadout.skill_action.visible,
				"A locked summon conceals and clears the previous pet action instead of leaking its name, art or effects")
			tests.check(summon_card.icon.is_visible_in_tree()
				and summon_card.icon.size.is_equal_approx(preview_size)
				and summon_card.rarity_frame.size.is_equal_approx(preview_size),
				"The locked pet preview and its frame stay the same size as the unlocked preview")
			story.capture("pet-locked-preview")
			for index: int in loadout.slots.size():
				await story.click(loadout.slots[index])
				tests.check(not loadout.skill_catalog.has_entry(pet_action.id)
					and not loadout.skill_catalog.has_entry(healer.pet.actor.skills[0].id),
					"Neither the pet's attack nor its healing action is sold or assigned in a panda slot")
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("basic_attack"))])
			tests.check(not pet_card.visible and pet_card.skill_stats.get_child_count() == 0
				and loadout.skill_name.text == "Удар" and summon_card.description.text == "Огонь"
				and summon_card.art_section.visible and summon_card.skill_stats.is_visible_in_tree(),
				"An ordinary skill has no pet section; selected title: " + loadout.skill_name.text)
			tests.check(PD.serialize() == before, "Reading pet skills never changes purchases or the loadout")
		)

		await tests.it("keeps the skill card and all five slot controls readable", func() -> void:
			var skill: SkillData = StorySkills.lightning()
			story.prepare_skill(skill)
			PD.campaign.owned_skill_ids.append(skill.id)
			await story.open_map()
			await story.open_shop()
			var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
			var tab_bar: TabBar = tabs.get_tab_bar()
			await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
			var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
			var attack_index: int = PD.player.skill_slots.find(PD.player.skill_slot("attack"))
			await story.click(loadout.slots[attack_index])
			await story.select_skill(loadout, skill.display_name)
			tests.check(loadout.skill_scroll.is_ancestor_of(loadout.skill_name)
				and loadout.skill_scroll.is_ancestor_of(loadout.skill_icon)
				and loadout.skill_scroll.is_ancestor_of(loadout.skill_stats)
				and loadout.skill_scroll.is_ancestor_of(loadout.skill_behavior)
				and loadout.skill_scroll.is_ancestor_of(loadout.skill_action)
				and loadout.skill_scroll.find_children("*", "ScrollContainer", true, false).is_empty(),
				"The entire selected-skill card shares one scroll without a nested effect-list scroll")
			await story.apply_skill(loadout)
			tests.check(PD.player.skill_slot("attack").skill == skill and PD.player.money == 0, "Assign selects the owned skill without a purchase")
			tests.check(loadout.slots.size() == 5 and not loadout.has_node("%SkillBudget")
				and not SkillText.behavior(DR.skill_by_id("summoner_first_helper")).contains("бюджет"),
				"The real loadout shows five slots without exposing internal balancing budgets in its labels or skill explanations")
			var damage_parameter: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			tests.check(damage_parameter.formula.parameter_value.is_visible_in_tree()
				and damage_parameter.formula.parameter_value.text == "×2 = 10"
				and damage_parameter.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC)
				and damage_parameter.effect_icon.texture == preload("res://assets/images/icons/skills/lightning.png")
				and damage_parameter.formula.get_child_count() == 2
				and damage_parameter.theme_type_variation == &"SkillEffectCard"
				and damage_parameter.get_theme_stylebox("panel") is StyleBoxFlat
				and damage_parameter.get_child_count() == 1
				and damage_parameter.effect_icon.get_parent() == damage_parameter.description.get_parent()
				and damage_parameter.effect_icon.get_parent().get_parent() == damage_parameter.formula.get_parent()
				and damage_parameter.effect_icon.size == Vector2(72, 72)
				and damage_parameter.formula.icon.size == Vector2(40, 40)
				and damage_parameter.formula.parameter_value.get_theme_font_size("font_size") == 32
				and damage_parameter.description.get_theme_font_size("font_size") == 26
				and damage_parameter.description.text == "Наносит урон молнией одному врагу."
				and damage_parameter.effect_icon.get_global_rect().end.x <= damage_parameter.description.get_global_rect().position.x
				and damage_parameter.description.get_global_rect().end.y <= damage_parameter.formula.get_global_rect().position.y
				and damage_parameter.effect_icon.get_global_rect().end.y <= damage_parameter.formula.get_global_rect().position.y
				and damage_parameter.get_global_rect().encloses(damage_parameter.effect_icon.get_global_rect())
				and damage_parameter.get_global_rect().encloses(damage_parameter.formula.get_global_rect())
				and damage_parameter.get_global_rect().encloses(damage_parameter.description.get_global_rect()),
				"Each mini-card shows a large damage symbol beside the description, then a separate source-stat formula below")
			var formula_bounds: Rect2 = damage_parameter.formula.icon.get_global_rect().merge(
				damage_parameter.formula.parameter_value.get_global_rect())
			tests.check(absf(formula_bounds.get_center().x - damage_parameter.get_global_rect().get_center().x) <= 1.0,
				"The source-stat icon and calculation form one centered row inside the effect mini-card")
			for slot: SkillSlotButton in loadout.slots:
				tests.check(slot.is_visible_in_tree() and story.shop.get_global_rect().encloses(slot.get_global_rect()),
					"Every skill-slot control remains visible inside the dialog: " + slot.slot_name.text)
			var visible_slot_ids: Array[String] = []
			for child: Node in loadout.slot_list.get_children():
				if child is SkillSlotButton:
					visible_slot_ids.append(PD.player.skill_slots[loadout.slots.find(child)].id)
			tests.check(visible_slot_ids == ["basic_attack", "attack", "ultimate", "tactic", "support"],
				"The loadout keeps the ordinary attack above attack, ultimate, buff/debuff and defensive support")
			story.capture("five-skill-slots")
			await story.close_shop()
			await story.play_level("forest_nouns")
			var card: BattleSkillCard = story.skill_card("attack")
			tests.check(card.skill_icon.texture == skill.icon_texture, "Battle shows the skill chosen in the shop")
		)

		await tests.it("conceals retired equipment and rejects stale purchase requests", func() -> void:
			PD.player.money = 1000
			story.refresh_player()
			await story.open_map()
			await story.open_shop()
			var catalog: BuildCatalog = story.shop.get_node("%ItemGroups") as BuildCatalog
			tests.check(not catalog.has_entry("sword") and catalog.has_entry("rootbreaker")
				and PD.player.equipment_slot("hand").item_id.is_empty()
				and PD.player.equipment_slot("head").item_id.is_empty(),
				"A new panda is unequipped and sees the zonal catalog without the old starter assortment")
			var before: Dictionary = PD.serialize()
			SB.item_purchase_requested.emit("sword", "hand")
			tests.check(PD.serialize() == before, "The state owner rejects a direct purchase request for a removed item")
		)

		await tests.it("presents island anticipation burst and return without changing map geometry", func() -> void:
			for level: CampaignLevelData in DR.zone_by_id("forest").levels:
				PD.campaign.level_ratings[level.id] = Constants.LevelState.GOLD
			PD.campaign.pending_zone_reveal_ids.assign(["robots"])
			story.refresh_player()
			await story.open_map(false)
			var island: MapIsland = story.map_canvas.get_node("Robots") as MapIsland
			var camera: MapCamera = story.map.get_node("%MapCamera") as MapCamera
			var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
			var panda_position: Vector2 = panda.position
			var island_position: Vector2 = island.position
			var island_size: Vector2 = island.size
			var visual: TextureRect = island.get_node("%IslandVisual") as TextureRect
			var particle_pool: EffectPool = story.map.get_node("%EffectPool") as EffectPool
			var burst: Dictionary = {}
			var observe_particle: Callable = func(child: Node) -> void:
				if child is not ParticleEffect:
					return
				var effect: ParticleEffect = child as ParticleEffect
				effect.visibility_changed.connect(func() -> void:
					if not effect.visible:
						return
					burst["active_count"] = particle_pool.active_count
					burst["markers_visible"] = story.marker("robots_nouns").visible
					burst["sound_playing"] = AM.is_sfx_playing(Constants.Sfx.COMPLETE)
				)
			story.map.child_entered_tree.connect(observe_particle)
			for child: Node in story.map.get_children():
				observe_particle.call(child)
			var original_camera_position: Vector2 = panda.global_position + camera.follow_target_offset
			tests.check(not story.marker("robots_nouns").visible
				and island.reveal_material.get_shader_parameter("reveal_progress") == 0.0
				and not story.map_ui.actions.visible,
				"The newly unlocked island stays a black silhouette and map controls are withheld during the camera approach")
			if await story.until(func() -> bool: return visual.scale != Vector2.ONE,
				"Camera reaches the island before its appearance effect starts"):
				if tests.check(visual.get_parent() == island and visual.size == island_size,
					"The zone animates its own full-size artwork inside its scene"):
					var forest_visual: TextureRect = story.map_canvas.get_node("Forest/IslandVisual") as TextureRect
					tests.check(visual.material != forest_visual.material, "Each zone owns an independent reveal material")
					tests.check(island.reveal_material.get_shader_parameter("reveal_progress") == 0.0
						and AM.is_sfx_playing(Constants.Sfx.MAGIC),
						"The charge sound starts while the island is still a black silhouette")
					tests.check(camera.global_position.distance_to(island.get_global_rect().get_center()) < 1.0
						and not story.marker("robots_nouns").visible,
						"The camera frames the destination without exposing its level markers early")
					if await story.until(func() -> bool:
						return is_equal_approx(visual.scale.x, 1.16),
						"The black island grows beyond its authored size"):
						tests.check(not visual.position.is_zero_approx()
							and island.position == island_position and island.size == island_size
							and island.reveal_material.get_shader_parameter("reveal_progress") == 0.0,
							"At its authored growth peak the black island shakes without changing map geometry")
						story.capture("island-reveal-anticipation")
					var pan: InputEventPanGesture = InputEventPanGesture.new()
					pan.position = get_viewport().get_visible_rect().size * 0.5
					pan.delta = Vector2(100, 0)
					get_viewport().push_input(pan, true)
					var cancel: InputEventKey = InputEventKey.new()
					cancel.keycode = KEY_ESCAPE
					cancel.pressed = true
					get_viewport().push_input(cancel, true)
					story.press_at(story.map_ui.shop_button.get_global_transform_with_canvas() * (story.map_ui.shop_button.size * 0.5))
					tests.check(not story.map.dialog_manager.is_open and not get_tree().paused
						and camera.global_position.distance_to(island.get_global_rect().get_center()) < 1.0
						and panda.position == panda_position,
						"Panning, Escape and the shop cannot interrupt the reveal or move the panda")
					if await story.until(func() -> bool:
						return float(island.reveal_material.get_shader_parameter("reveal_progress")) > 0.45,
						"A radial color reveal follows the anticipation"):
						if tests.check(not burst.is_empty(), "The real appearance emits a particle burst"):
							tests.check(burst.active_count == 1 and not burst.markers_visible and burst.sound_playing,
								"At emission the burst owns one active effect and its sound while lesson details remain concealed")
						story.capture("island-reveal-color")
			await story.until(func() -> bool: return story.map_ui.actions.visible, "Opening finishes and restores map control")
			tests.check(PD.campaign.pending_zone_reveal_ids.is_empty()
				and island.position == island_position and island.size == island_size and island.scale == Vector2.ONE
				and visual.position == Vector2.ZERO and visual.scale == Vector2.ONE and is_zero_approx(visual.rotation)
				and island.reveal_material.get_shader_parameter("reveal_progress") == 1.0 and island.zone_label.text == island.zone.display_name
				and camera.global_position.distance_to(original_camera_position) < 1.0 and camera.zoom == Vector2.ONE
				and panda.position == panda_position,
				"The real reveal restores authored geometry and returns the camera without moving the panda")
		)
	)
	if not _log_fixture.is_empty():
		var source_directory: String = _log_fixture.path_join("logs")
		for path: String in [source_directory.path_join("godot.log"), source_directory.path_join("godot2026-02-01T10.00.00.log")]:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(source_directory)
		DirAccess.remove_absolute(_log_fixture)
	await tests.finish()


func _press_window_key(viewport: Viewport, key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		viewport.push_input(event, true)


func _check_catalog_scroll(scroll: ScrollContainer, catalog: String) -> void:
	scroll.scroll_vertical = 0
	await story.frames()
	var viewport_rect: Rect2 = scroll.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, scroll.size)
	var tile: CatalogTile
	var point: Vector2
	for node: Node in scroll.find_children("*", "Button", true, false):
		var candidate: CatalogTile = node as CatalogTile
		if candidate == null or not candidate.is_visible_in_tree() or candidate.button_pressed:
			continue
		var center: Vector2 = candidate.get_global_transform_with_canvas() * (candidate.size * 0.5)
		if viewport_rect.grow(-8.0).has_point(center):
			tile = candidate
			point = center
			break
	if not tests.check(tile != null and scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page,
			catalog + " has an unselected visible tile and more content below"):
		return
	var viewport: Viewport = get_viewport()
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.position = point
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	viewport.push_input(wheel, true)
	var wheel_release: InputEventMouseButton = wheel.duplicate() as InputEventMouseButton
	wheel_release.pressed = false
	viewport.push_input(wheel_release, true)
	tests.check(scroll.scroll_vertical > 0, catalog + " scrolls with the wheel over the tile")
	scroll.scroll_vertical = 0
	await story.frames()

	var pan: InputEventPanGesture = InputEventPanGesture.new()
	pan.position = point
	pan.delta = Vector2(0, 2)
	viewport.push_input(pan, true)
	tests.check(scroll.scroll_vertical > 0, catalog + " scrolls with a trackpad gesture over the tile")
	scroll.scroll_vertical = 0
	await story.frames()

	# This engine scrolls touch lists via the emulated mouse events emitted on mobile.
	var emulate_touch: bool = Input.emulate_touch_from_mouse
	Input.emulate_touch_from_mouse = true
	var hover: InputEventMouseMotion = InputEventMouseMotion.new()
	hover.position = point
	viewport.push_input(hover, true)
	var press_tile: InputEventMouseButton = InputEventMouseButton.new()
	press_tile.button_index = MOUSE_BUTTON_LEFT
	press_tile.position = point
	press_tile.pressed = true
	viewport.push_input(press_tile, true)
	var drag: InputEventMouseMotion = InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(0, -minf(72.0, point.y - viewport_rect.position.y - 4.0))
	drag.position = point + drag.relative
	viewport.push_input(drag, true)
	var release: InputEventMouseButton = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = drag.position
	viewport.push_input(release, true)
	Input.emulate_touch_from_mouse = emulate_touch
	await story.frames()
	tests.check(scroll.scroll_vertical > 0, catalog + " can start a swipe on a tile")
	tests.check(not tile.button_pressed, catalog + " does not select a tile when swiping")

	scroll.scroll_vertical = 0
	await story.frames()
	await story.click_at(point)
	tests.check(tile.button_pressed, catalog + " still selects the tile on a tap")


func _pan_map_to(point: Vector2) -> void:
	var camera: MapCamera = story.map.get_node("%MapCamera") as MapCamera
	var event: InputEventPanGesture = InputEventPanGesture.new()
	event.position = get_viewport().get_visible_rect().size * 0.5
	event.delta = (point - camera.get_screen_center_position()) * camera.zoom / camera.scroll_step
	get_viewport().push_input(event, true)
	await story.frames()


func _map_touch(index: int, point: Vector2, pressed: bool) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	get_viewport().push_input(event, true)


func _check_equipment_pose(rig: PandaRig, hand_id: String, head_id: String, grip: Vector2) -> void:
	tests.check(rig.hand_item.texture == DR.item_by_id(hand_id).worn_texture and rig.head_item.texture == DR.item_by_id(head_id).texture,
		"The actual equipped weapon and headwear reach the shared panda rig")
	var point: Vector2 = grip - rig.hand_item.texture.get_size() * 0.5 + rig.hand_item.offset
	var held: Vector2 = rig.to_local(rig.hand_item.to_global(point))
	tests.check(held.distance_to(rig.to_local(rig.grip.global_position)) < 0.1,
		"The authored handle or carrying loop lies in the near paw, including the hand anchor's rotation: " + hand_id)
	tests.check(rig.hand_item.texture.get_image().get_pixelv(Vector2i(grip)).a > 0.95,
		"The grip lands on the real solid handle, not an adjacent transparent pixel: " + hand_id)
	tests.check(rig.holding.visible and rig.fingers.visible and not rig.free_arm.visible
		and rig.holding.z_index < rig.hand_item.z_index and rig.hand_item.z_index < rig.fingers.z_index,
		"The handle sits between the arm and curled fingers")
	var fingers: Image = rig.fingers.texture.get_image()
	for distance: float in [-90.0, 0.0, 90.0]:
		var handle: Vector2 = rig.hand_item.to_global(point + Vector2(0, distance))
		var pixel: Vector2 = rig.fingers.to_local(handle) - rig.fingers.get_rect().position
		var covered: bool = Rect2(Vector2.ZERO, rig.fingers.texture.get_size()).has_point(pixel) \
			and fingers.get_pixelv(Vector2i(pixel)).a > 0.95
		tests.check(covered == is_zero_approx(distance), "The fingers wrap the middle and expose both ends of the grip")
	var top: Vector2 = rig.to_local(rig.hand_item.to_global(Vector2.UP)) - rig.to_local(rig.hand_item.global_position)
	tests.check(top.normalized().dot(Vector2.RIGHT) > 0.85, "The weapon points forward in the resting grip")
	var held_bounds: Rect2 = Rect2(rig.hand_item.texture.get_image().get_used_rect())
	held_bounds.position += rig.hand_item.offset - rig.hand_item.texture.get_size() * 0.5
	var to_rig: Transform2D = rig.global_transform.affine_inverse() * rig.hand_item.global_transform
	tests.check((to_rig * held_bounds).end.y <= rig.standing_point().y,
		"The held item stays above the soles instead of dragging below the ground: " + hand_id)
	var face: Node2D = rig.get_node("Motion/Skeleton2D/Hip/Chest/Head/Body/Face")
	for sprite: Sprite2D in [rig.head_item, rig.hand_item]:
		var item_image: Image = sprite.texture.get_image()
		var overlaps: int = 0
		for region: Rect2i in [Rect2i(169, 143, 120, 122), Rect2i(318, 135, 72, 94), Rect2i(244, 297, 126, 67)]:
			for y: int in range(region.position.y, region.end.y):
				for x: int in range(region.position.x, region.end.x):
					var pixel: Vector2 = sprite.to_local(face.to_global(Vector2(x, y))) - sprite.offset + sprite.texture.get_size() * 0.5
					if Rect2(Vector2.ZERO, Vector2(item_image.get_size())).has_point(pixel) and item_image.get_pixelv(Vector2i(pixel)).a >= 0.5:
						overlaps += 1
		tests.check(overlaps == 0, "Neither headwear nor the held item overlaps actual eye or mouth pixels: %s (%d pixels)" % [sprite.texture.resource_path, overlaps])
	var image: Image = rig.head_item.texture.get_image()
	var brow: Vector2 = rig.head_item.to_local(face.to_global(Vector2(223, 72))) - rig.head_item.offset + Vector2(image.get_size()) * 0.5
	tests.check(image.get_pixelv(Vector2i(brow)).a > 0.2,
		"The front brim actually rests on the forehead instead of floating above the head")
	tests.check(not rig.left_ear.visible and not rig.right_ear.visible,
		"Both ears stay hidden while the panda wears headgear")
	tests.check(rig.head_item.z_index > (face.get_parent() as Sprite2D).z_index
		and rig.hand_item.z_index < rig.fingers.z_index,
		"The front-only headwear remains over the head while the near paw occludes the weapon's grip")


func _check_item_stats_grid(stats: GridContainer, section: Control) -> void:
	var cells: Array[Rect2] = []
	for child: Node in stats.get_children():
		var stat: Control = child as Control
		if not stat.visible:
			continue
		var bounds: Rect2 = stat.get_global_rect()
		tests.check(section.get_global_rect().grow(1.0).encloses(bounds),
			"Every item stat stays inside its card without horizontal clipping")
		for cell: Rect2 in cells:
			tests.check(not cell.intersects(bounds), "Visible bonuses never overlap")
		if cells.size() % 2 == 1:
			tests.check(is_equal_approx(bounds.get_center().y, cells.back().get_center().y)
				and cells.back().end.x <= bounds.position.x, "Paired bonuses align in two columns")
		cells.append(bounds)
	tests.check(not cells.is_empty(), "The selected item has visible bonuses")
