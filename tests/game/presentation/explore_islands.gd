extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await tests.describe("Island exploration", func() -> void:
		await tests.it("previews locked islands on the whole chart before sailing", func() -> void:
			PD.campaign.level_ratings["forest_nouns"] = Constants.LevelState.COMPLETED
			PD.campaign.merchant_rescued = true
			await story.open_map()
			await story.board_ship()
			var ui: MapUI = story.map_ui
			tests.check(ui.objectives.text.contains("2") and ui.land.visible,
				"The home port shows the two remaining lieutenants")
			story.capture("home-chart")
			var far: MapIsland = story.map_canvas.island_for_zone("time_library")
			var motion: InputEventMouseMotion = InputEventMouseMotion.new()
			motion.position = far.get_global_transform_with_canvas() * (far.size * 0.5)
			get_viewport().push_input(motion, true)
			await story.frames()
			tests.check(far.island_visual.is_visible_in_tree() and get_viewport().get_visible_rect().has_point(motion.position)
				and ui.island_name.text == CampaignData.LIBRARY_TEMPLATE.display_name
				and not ui.objectives.text.is_empty() and not ui.land.visible,
				"Hovering the distant Library reveals its prerequisite without panning")
			story.capture("locked-chart")
			await story.click(story.map_canvas.island_for_zone("forest"))
			await story.click(ui.land)
			tests.check(story.map.walk.visible and story.map.walk.zone == PD.campaign.zones.front(),
				"Returning to shore leaves the panda at the original port")
		)
		await tests.it("recalls the island request from the compass without covering the speaker", func() -> void:
			var island: ZoneData = PD.campaign.zone_by_id("ice")
			for previous: ZoneData in PD.campaign.zones:
				if previous == island:
					break
				PD.campaign.level_ratings[previous.levels.back().id] = Constants.LevelState.COMPLETED
			PD.campaign.last_level_id = island.levels[0].id
			await story.open_map()
			tests.check(story.map.walk.zone == island, "The map opens on the ice island")
			var ui: MapUI = story.map_ui
			tests.check(not ui.interact.is_visible_in_tree() and not ui.quest.is_visible_in_tree()
				and not ui.panda_status.is_visible_in_tree(), "Walking near a monster leaves the trail clear")
			await story.click(ui.compass)
			tests.check(ui.quest.is_visible_in_tree(), "The expanded compass offers the island request")
			await story.click(ui.quest)
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is DialoguePanel,
				"The guide returns to tell the story"):
				return
			var panel: DialoguePanel = story.map.dialog_manager.current_dialog as DialoguePanel
			await story.click_at(Vector2(960, 900))
			var words: RichTextLabel = panel.message
			story.capture("request")
			tests.check(words.is_visible_in_tree() and words.text == story.map.walk.zone.opening
				and not ui.compass.is_visible_in_tree(), "Only the guide's opening is visible during the story")
			tests.check(words.get_content_height() <= words.size.y, "Opening needs %d pixels and has %d" % [words.get_content_height(), words.size.y])
			tests.check(panel.dialogue.is_visible_in_tree() and panel.dialogue.get_global_rect().position.y > story.map.walk.panda_head().y,
				"Opening is in a dialogue window below the characters")
			await story.finish_story()
			tests.check(ui.compass.is_visible_in_tree() and not ui.compass.expanded and not ui.quest.is_visible_in_tree(),
				"Closing the story restores the small compass")
		)
		await tests.it("walks to a monster and enters its battle", func() -> void:
			await story.open_map()
			var walk: IslandWalk = story.map.walk
			tests.check(walk.visible and not story.map_canvas.visible and not story.map_ui.zoom_controls.visible,
				"The campaign starts on land without a world selector")
			await story.frames(6)
			story.capture("forest")
			var start: Vector2 = walk.location
			await story.click_at(walk.camera.unproject_position(Vector3(-5, 0, 5)))
			await story.until(func() -> bool: return walk.location.distance_to(Vector2(-5, 5)) < 0.1,
				"Tapping the ground moves the panda")
			tests.check(walk.location.distance_to(start) > 2.0, "The walk crosses open ground")
			var camp: Vector2 = walk.points[0]
			await story.use_compass(camp)
			await story.until(story.map_ui.is_level_preview_visible, "Reach the distant guards")
			await story.click(story.map_ui.level_card.close_button)
			await story.frames(5)
			await story.click_at(walk.camera.unproject_position(Vector3(camp.x, 0.8, camp.y)))
			await story.until(func() -> bool: return story.map_ui.is_level_preview_visible(), "Approach opens the lesson")
			story.capture("encounter")
			await story.play_selected()
			tests.check(story.battle.uses_level(PD.campaign.zones[0].levels[0]), "The encounter launches the authored battle")
			story.capture("battle")
			tests.check(not story.battle_ui.battle_progress.is_visible_in_tree(), "No wave counter for one group")
			await story.answer()
			tests.check(story.battle.enemy_health[0] > 0 and story.battle.player_health <= PD.effective_stats.max_health - 4,
				"The first hit leaves both guards alive and their combined counterattack matters")
			story.capture("first-counter")
			for turn: int in 10:
				if story.battle.is_finished():
					break
				await story.answer()
			tests.check(story.battle.state == Constants.BattleState.VICTORY and PD.player.money == 176,
				"Defeating the two forest enemies ends the fight and awards the full bounty")
			var result: BattleResultDialog = story.result_dialog()
			tests.check(result.loot.is_visible_in_tree() and not result.retry_button.visible and not result.answer_stats.visible,
				"The victory shows loot and no answer tally or retry")
			tests.check(result.loot.bottle.is_visible_in_tree() and result.loot.essence_count.text == "×1"
				and result.loot.coin_count.text == "×176" and result.loot.ore.visible == (story.battle.ore_found > 0),
				"Show earned materials and coins with their quantities")
			await story.frames(6)
			story.capture("one-group-victory")
			await story.return_to_map()
			await story.frames(8)
			story.capture("cleared-camp")
			tests.check(not story.map.walk.prisoners[0].guarded and not story.map.walk._monsters.has(0),
				"Neither the guard patrol nor the two cage sentries respawn")
			tests.check(not PD.select_level("forest_nouns") and story.map_ui.interact.visible and not PD.campaign.merchant_rescued,
				"The defeated guards cannot be fought again and the cage is waiting")
			await story.click_at(story.map.walk.camera.unproject_position(Vector3(camp.x, 0.8, camp.y)))
			await story.frames(12)
			tests.check(not story.map_ui.is_level_preview_visible(), "No battle remains at the cleared camp")
		)
		await tests.it("clears the road after a patrol ambush", func() -> void:
			var patrol: int = 4
			var id: String = PD.campaign.zones[0].levels[patrol].id
			story.prepare_single_wave(id, [StoryBattle.enemy(5)])
			await story.open_map()
			var distant: Sprite3D = story.map.walk._monsters[patrol]
			await story.frames(8)
			tests.check(distant.is_visible_in_tree() and distant.scale.is_equal_approx(Vector3.ONE),
				"The patrol is present at full world size from the pier")
			story.capture("distant-patrol")
			story.map.walk.visit(patrol)
			await story.frames(14)
			tests.check(distant.is_visible_in_tree() and distant.scale.is_equal_approx(Vector3.ONE),
				"The patrol keeps its size as the camera moves")
			story.capture("approaching-patrol")
			if not await story.until(func() -> bool: return get_tree().current_scene is BattleLevel, "The patrol attacks on approach"):
				return
			story.battle = get_tree().current_scene as BattleLevel
			story.battle_ui = story.battle.ui as BattleUI
			await story.battle_idle()
			if not story.check(story.battle.level_id == id, "The selected patrol started the fight"):
				return
			await story.answer()
			await story.return_to_map()
			var walk: IslandWalk = story.map.walk
			tests.check(not walk._monsters.has(patrol) and patrol not in walk._patrols and not PD.select_level(id),
				"The defeated patrol has no sprite, ambush or selectable battle")
			walk.navigate(walk.points[patrol])
			await story.until(func() -> bool: return walk.location.distance_to(walk.points[patrol]) < 0.2, "Walk through the cleared patrol")
			story.capture("cleared-road")
		)
		await tests.it("walks with keys and stops at the coast", func() -> void:
			await story.open_map()
			var walk: IslandWalk = story.map.walk
			var shore: Vector2 = Vector2(0, 6)
			await story.use_compass(shore)
			await story.until(func() -> bool: return walk.location.distance_to(shore) < 0.1, "Leave the narrow pier before walking west")
			var start: Vector2 = walk.location
			var key: InputEventKey = InputEventKey.new()
			key.physical_keycode = KEY_A
			key.keycode = KEY_A
			key.pressed = true
			Input.parse_input_event(key)
			await story.frames(65)
			key.pressed = false
			Input.parse_input_event(key)
			await story.frames(3)
			tests.check(walk.location.x < start.x - 1 and walk.scenery.can_walk(walk.location),
				"Manual walking follows the camera and stays on land")
			tests.check(not story.map_canvas.visible and not story.map_ui.is_level_preview_visible(),
				"Crossing camp boundaries on foot does not force an encounter")
			story.capture("coast")
		)
		await tests.it("a patrol intercepts the panda on the northern trail", func() -> void:
			await story.open_map()
			var patrol: CampaignLevelData = story.map.walk.zone.levels[3]
			await story.use_compass(story.map.walk.points[3])
			if not await story.until(func() -> bool: return get_tree().current_scene is BattleLevel, "The patrol starts a battle without a confirmation"):
				return
			story.battle = get_tree().current_scene as BattleLevel
			story.battle_ui = story.battle.ui as BattleUI
			await story.battle_idle()
			tests.check(story.battle.uses_level(patrol), "The nearby patrol is the attacker")
			tests.check(story.battle.question_pool == PD.campaign.learning_questions(PD.campaign.zones[0].levels[0]),
				"Patrol and lieutenant teach the same island vocabulary")
		)
		await tests.it("hunts roaming enemies in any order", func() -> void:
			await story.open_map()
			var previous: String = PD.campaign.last_level_id
			story.map.walk.visit(1)
			await story.until(story.map_ui.is_level_preview_visible, "Walk to the second camp")
			tests.check(story.map_ui.level_card.play_button.visible and PD.campaign.last_level_id != previous,
				"A different monster can be fought first")
			await story.click(story.map_ui.level_card.close_button)
			await story.use_compass(story.map.walk.points[0])
			await story.until(story.map_ui.is_level_preview_visible, "Find another undefeated monster")
			tests.check(story.map_ui.level_card.play_button.visible and PD.selected_level_id == previous,
				"Hunting leads back to the first undefeated opponent")
		)
	)
	await tests.finish()
