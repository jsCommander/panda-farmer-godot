class_name ScenarioFixture extends Node

# --- Constants ---

const FAST_TIME_SCALE: float = 40.0

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var tests: TestSuite = %Tests

# --- State ---

var safe: bool = false
var map: WorldMap
var map_ui: MapUI
var map_canvas: MapCanvas
var battle: BattleLevel
var battle_ui: BattleUI
var shop: ShopDialog
var last_result: BattleSimulationResult
var skill_activations: int = 0
var _output: String = ""
var _save_fixture: String = ""
var _original_time_scale: float = 1.0
var _test_time_scale: float = FAST_TIME_SCALE
var _original_data: RegistryData

# --- Lifecycle ---

func _ready() -> void:
	safe = tests.safe and not SD.enabled
	if not safe:
		printerr("Scenario requires -- --test-profile; refusing to touch real progress.")
		get_tree().quit(2)
		return
	_original_time_scale = Engine.time_scale
	_test_time_scale = 1.0 if OS.get_cmdline_user_args().has("--normal-speed") else FAST_TIME_SCALE
	Engine.time_scale = _test_time_scale
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	PD.restore({})
	PD.selected_level_id = ""
	SB.combat_started.connect(_on_combat_started)
	tests.timeout_seconds = 300.0 if _test_time_scale == 1.0 else 45.0
	tests.suite_name = str(get_parent().name)
	tests.before_each = reset
	tests.after_each = _cleanup_case
	tests.before_finish = _shutdown

# --- Handlers ---

func _on_combat_started(result: BattleSimulationResult) -> void:
	last_result = result
	for event: BattleSimulationResult.Event in result.events:
		if event is BattleSimulationResult.SkillUsed:
			var used: BattleSimulationResult.SkillUsed = event as BattleSimulationResult.SkillUsed
			if used.source_slot == Constants.BATTLE_PLAYER_SLOT and used.skill.slot != null:
				skill_activations += 1


# --- Public ---

func check(condition: bool, description: String) -> bool:
	return tests.check(condition, description)


func until(condition: Callable, description: String, seconds: float = 8.0) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return check(condition.call(), description)


func frames(count: int = 2) -> void:
	for frame: int in count:
		await get_tree().process_frame


func click(control: Control) -> void:
	press(control)
	await frames()


func press(control: Control) -> void:
	if not check(control.is_visible_in_tree(), "Control is visible: " + str(control.name)):
		return
	press_at(control.get_global_transform_with_canvas() * (control.size * 0.5))


func drag(source: Control, target: Control) -> void:
	var start: Vector2 = source.get_global_transform_with_canvas() * (source.size / 2)
	var finish: Vector2 = target.get_global_transform_with_canvas() * (target.size / 2)
	var mouse: InputEventMouseButton = InputEventMouseButton.new()
	mouse.position = start
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	get_viewport().push_input(mouse, true)
	for i: int in range(1, 7):
		var motion: InputEventMouseMotion = InputEventMouseMotion.new()
		motion.position = start.lerp(finish, i / 6.0)
		motion.relative = (finish - start) / 6
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(motion, true)
		await frames(1)
	mouse.position = finish
	mouse.pressed = false
	get_viewport().push_input(mouse, true)
	await frames()


func click_at(point: Vector2) -> void:
	press_at(point)
	await frames()


func press_at(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	get_viewport().push_input(motion, true)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		get_viewport().push_input(event, true)


func reset() -> void:
	await _clear_level()
	_restore_content()
	AM.set_voice_volume(0.0)
	check(not get_tree().paused and is_equal_approx(Engine.time_scale, _test_time_scale),
		"Previous case releases its pause and hit-stop")
	PD.restore({})
	PD.selected_level_id = ""
	last_result = null
	# Обычные сценарии начинают после обучения. Первую высадку проверяем с чистого профиля.
	PD.campaign.first_landing = false
	PD.player.skill_slot("card_1").skill = DR.skill_by_id("mage_fireball")
	PD.player.skill_slot("card_2").skill = DR.skill_by_id("common_heal")
	skill_activations = 0


func prepare_profile(money: int, ratings: Dictionary[String, Constants.LevelState]) -> void:
	PD.player.money = money
	PD.campaign.level_ratings.merge(ratings, true)
	for id: String in ratings:
		if ratings[id] == Constants.LevelState.GOLD:
			PD.campaign.unlock_reward(PD.campaign.level_by_id(id).reward)
	refresh_player()


func play_level(id: String) -> void:
	await select_level(id)
	await play_selected()


func buy_item(id: String) -> void:
	await open_shop()
	await select_item(id)
	await click(shop.item_action)
	await close_shop()


func open_skill_shop(slot_id: String) -> SkillLoadout:
	await open_shop(PandaCamp.Station.MAGIC)
	var loadout: SkillLoadout = shop.loadout
	await click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot(slot_id))])
	return loadout


func apply_skill(loadout: SkillLoadout) -> void:
	loadout.skill_scroll.ensure_control_visible(loadout.skill_action)
	await frames()
	await click(loadout.skill_action)


func refresh_player() -> void:
	PD.effective_stats = CampaignBalance.effective_stats(PD.player, PD.player.equipped_resources(DR.data.items))
	SB.player_changed.emit()


func prepare_single_wave(level_id: String, enemies: Array[EnemyData]) -> void:
	var original: CampaignLevelData = DR.level_by_id(level_id)
	# Replace only the test process's registry entry, never the shared authored Resource.
	var prepared: CampaignLevelData = original.duplicate() as CampaignLevelData
	StoryBattle.set_waves(prepared, [StoryBattle.wave(enemies)])
	_fixture_data().levels[prepared.id] = prepared


func prepare_item(item: ItemData) -> void:
	_fixture_data().items[item.id] = item


func prepare_skill(skill: SkillData) -> void:
	_fixture_data().skills[skill.id] = skill


func open_map(wait_for_reveal: bool = true) -> void:
	map = BaseLevel.map_scene.instantiate() as WorldMap
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	map_ui = map.map_ui
	map_canvas = map.map_canvas
	await frames()
	await finish_story()
	if wait_for_reveal:
		await until(func() -> bool: return map_ui.actions.visible, "Map finishes any pending island reveal")


func marker(id: String) -> LevelMarker:
	for island: Node in map_canvas.get_children():
		if island is not MapIsland:
			continue
		for child: Node in island.get_children():
			if child is LevelMarker and child.level.id == id:
				return child as LevelMarker
	return null


func use_compass(point: Vector2) -> void:
	var compass: IslandCompass = map_ui.compass
	await click(compass)
	check(compass.expanded, "Compass opens a larger local map")
	if point == IslandScenery.MERCHANT:
		capture("local-map")
	await click_at(compass.get_global_transform_with_canvas() * compass.project(point))


func finish_story() -> void:
	if map.dialog_manager.current_dialog is DialoguePanel:
		for i: int in 6:
			if not map.dialog_manager.current_dialog is DialoguePanel:
				break
			await click_at(Vector2(960, 900))
			if i % 2 == 0:
				capture("dialogue-" + map.walk.zone.id + "-" + str(i))


func board_ship() -> void:
	if map_ui.is_level_preview_visible():
		await click(map_ui.level_card.close_button)
	if map.walk.location.distance_to(IslandScenery.PORT) >= IslandWalk.REACH:
		await use_compass(IslandScenery.PORT)
		await until(func() -> bool: return map.walk.location.is_equal_approx(IslandScenery.PORT), "Panda reaches the ship")
	capture("pier")
	await click(map_ui.interact)
	if not await until(func() -> bool: return map.dialog_manager.current_dialog is ShopDialog, "Step aboard"):
		return
	shop = map.dialog_manager.current_dialog as ShopDialog
	if PD.campaign.ship_level == 0:
		await walk_to(shop.camp.area, WalkArea.Place.CAPTAIN)
		if not await until(func() -> bool: return shop.yard.visible, "Talk to the captain"):
			return
		await click(shop.yard.cargo)
		await click(shop.yard.breach)
		await click(shop.yard.back)
	await walk_to(shop.camp.area, WalkArea.Place.HELM)
	await until(func() -> bool: return map_canvas.visible and map_ui.actions.visible, "Boarding opens the chart")


func sail_to(zone: ZoneData) -> void:
	await board_ship()
	var island: MapIsland = map_canvas.island_for_zone(zone.id)
	var origin: Vector2 = map.ship.position
	await click_at(island.get_global_transform_with_canvas() * (island.size * Vector2(0.5, 0.72)))
	await until(func() -> bool: return map.ship.position.distance_to(origin) > 50, "The ship leaves with the panda")
	check(not map_ui.land.is_visible_in_tree(), "Landing is unavailable at sea")
	capture("sailing")
	await until(func() -> bool: return map_ui.land.is_visible_in_tree(), "Docking offers a landing")
	check(map_ui.island_name.text == zone.display_name and map.ship.position == map_canvas.harbor(island)
		and map.walk.zone != zone, "Arrival shows the destination before landing")
	capture("chart")
	await click(map_ui.land)
	await finish_story()


func select_level(id: String) -> void:
	var target: LevelMarker = marker(id)
	if not check(target != null, "Map contains the requested level: " + id):
		return
	if map_ui.is_level_preview_visible():
		await click(map_ui.level_card.close_button)
	var zone: ZoneData = PD.campaign.zone_for_level(id)
	if map.walk.zone != zone:
		await sail_to(zone)
		if not check(map.walk.zone == zone and map.walk.visible, "Arrived on the requested island"):
			return
	map.walk.visit(zone.levels.find(target.level))
	await until(func() -> bool: return map_ui.is_level_preview_visible(), "Selected level shows its card")


func play_selected() -> void:
	await click(map_ui.level_card.play_button)
	if not await until(func() -> bool: return get_tree().current_scene is BattleLevel, "Play opens the actual battle scene"):
		return
	battle = get_tree().current_scene as BattleLevel
	battle_ui = battle.ui as BattleUI
	await battle_idle()


func open_shop(station: WalkArea.Place = PandaCamp.Station.CHEST) -> void:
	await click(map_ui.shop_button)
	if not await until(func() -> bool: return map.dialog_manager.current_dialog is ShopDialog, "Walk to camp"):
		return
	shop = map.dialog_manager.current_dialog as ShopDialog
	await frames()
	await visit_station(station)


func walk_to(area: WalkArea, place: WalkArea.Place) -> void:
	await click(area.compass)
	check(area.compass.expanded, "Local compass expands")
	await click_at(area.compass.get_global_transform_with_canvas() * area.compass.project(area.places[place]))


func visit_station(station: WalkArea.Place) -> void:
	if shop.back.visible:
		await click(shop.back)
	var cabin: bool = station in [WalkArea.Place.CHEST, WalkArea.Place.MAGIC, WalkArea.Place.RECIPES]
	if cabin and not shop.camp.cabin.visible:
		await walk_to(shop.camp.area, WalkArea.Place.CABIN)
		if not await until(func() -> bool: return shop.camp.cabin.visible, "Enter the panda's cabin"):
			return
	elif not cabin and shop.camp.cabin.visible:
		await click(shop.close_button)
	await walk_to(shop.camp.cabin if cabin else shop.camp.area, station)
	if station == PandaCamp.Station.PETS:
		await until(func() -> bool: return shop.pen.visible, "Walk to the pet pen")
		await frames()
		return
	await until(func() -> bool: return shop.content_view.visible and shop.tabs.current_tab == station, "Visit camp station")
	await until(func() -> bool: return shop.content_view.scale == Vector2.ONE, "Finish opening")
	await frames()


func select_catalog_entry(groups: VBoxContainer, scroll: ScrollContainer, title: String) -> CatalogTile:
	# Let the slot's initial scroll finish before navigating to another element.
	await frames()
	for child: Node in groups.get_children():
		var group: CatalogGroup = child as CatalogGroup
		for entry: Node in group.entries.get_children():
			var tile: CatalogTile = entry as CatalogTile
			if tile.accessibility_name != title:
				continue
			scroll.ensure_control_visible(tile)
			await frames()
			await click(tile)
			return tile
	check(false, "Catalog contains: " + title)
	return null


func select_skill(loadout: SkillLoadout, title: String) -> CatalogTile:
	return await select_catalog_entry(loadout.skill_catalog, loadout.catalog_scroll, title)


func select_item(id: String) -> CatalogTile:
	if not shop.item_groups.has_entry(id) and not shop.browse.button_pressed:
		await click(shop.browse)
	return await select_catalog_entry(shop.item_groups, shop.catalog_scroll, DR.item_by_id(id).display_name)


func close_shop() -> void:
	if shop.back.visible:
		await click(shop.back)
	if shop.camp.cabin.visible:
		await click(shop.close_button)
	await click(shop.close_button)
	check(not map.dialog_manager.is_open and not get_tree().paused, "Closing the shop returns control to the map")


func start_battle(data: CampaignLevelData) -> void:
	battle = BaseLevel.battle_scene.instantiate() as BattleLevel
	battle.use_campaign_selection = false
	battle.record_rewards = false
	battle.record_learning = false
	battle.level_data = data
	get_tree().root.add_child(battle)
	get_tree().current_scene = battle
	battle_ui = battle.ui as BattleUI
	await battle_idle()


func battle_idle() -> bool:
	var idle: bool = await until(func() -> bool:
		return battle != null and battle.state in [Constants.BattleState.AWAITING_ANSWER,
			Constants.BattleState.VICTORY, Constants.BattleState.DEFEAT], "Actual battle presentation finishes")
	await frames()
	return idle


func answer(correct: bool = true) -> void:
	if not check(battle.state == Constants.BattleState.AWAITING_ANSWER, "Battle is accepting an answer"):
		return
	var slot: int = battle.correct_slot
	if not correct:
		slot = (slot + 1) % battle.options.size()
	var turns: int = battle.turns
	var combat_turns: int = battle.simulation.snapshot().turn_number
	press(battle_ui.answers.buttons[slot])
	if not check(battle.turns == turns + 1, "Answer button submits exactly one answer"):
		return
	check(last_result != null and last_result.state.turn_number == combat_turns + 1
		and battle.simulation.snapshot().turn_number == combat_turns + 1,
		"The real answer executes exactly one complete simulation turn before playback finishes")
	await battle_idle()


func skill_card(slot_id: String) -> BattleSkillCard:
	for card: BattleSkillCard in battle_ui.skill_hand.cards:
		if card.visible and battle.skill_slots[card.slot].id == slot_id:
			return card
	return null


func enemy_slot(id: String) -> int:
	for slot: int in battle.enemy_health.size():
		var enemy: EnemyData = battle.enemy_data(slot)
		if enemy != null and enemy.id == id:
			return slot
	return -1


func use_skill(slot_id: String) -> void:
	var card: BattleSkillCard = skill_card(slot_id)
	if not check(card != null and not card.disabled, "Chosen skill card is ready: " + slot_id):
		return
	var used: int = skill_activations
	var combat_turns: int = battle.simulation.snapshot().turn_number
	var light: int = battle.light
	press(card)
	check(skill_activations == used and battle.light == light, "Selecting a card only previews the effect")
	if battle.player.aim.visible:
		press_at(battle.skill_target_point(Constants.BATTLE_PLAYER_SLOT))
	else:
		for index: int in battle.enemies.size():
			if battle.enemies[index].aim.visible:
				press_at(battle.skill_target_point(index))
				break
	check(skill_activations == used + 1, "Skill card applies exactly one activation")
	check(last_result != null and last_result.state.turn_number == combat_turns
		and battle.simulation.snapshot().turn_number == combat_turns,
		"Using a card does not advance the answer round")
	await battle_idle()


func result_dialog() -> BattleResultDialog:
	return battle.dialog_manager.current_dialog as BattleResultDialog


func return_to_map(wait_for_reveal: bool = true) -> void:
	var dialog: BattleResultDialog = result_dialog()
	if not check(dialog != null, "Finished battle shows its result dialog"):
		return
	await click(dialog.continue_button)
	if not await until(func() -> bool:
		return get_tree().current_scene is BaseLevel and not (get_tree().current_scene as BaseLevel).in_battle,
		"Continue returns to the actual map"):
		return
	map = get_tree().current_scene as WorldMap
	map_ui = map.map_ui
	map_canvas = map.map_canvas
	await frames()
	await finish_story()
	if wait_for_reveal:
		await until(func() -> bool: return map_ui.actions.visible, "Map returns control after any island reveal")


func save_fixture() -> String:
	var directory: String = ProjectSettings.globalize_path("res://temp/ui-review/save-fixtures")
	if not check(directory.is_absolute_path() and not directory.begins_with("res://")
		and directory.simplify_path() == directory and directory.ends_with("/temp/ui-review/save-fixtures"),
		"Persistence fixture uses an absolute isolated review directory"):
		return ""
	DirAccess.make_dir_recursive_absolute(directory)
	_save_fixture = directory.path_join("story_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	if not check(not SD.enabled and not FileAccess.file_exists(_save_fixture)
		and not FileAccess.file_exists(_save_fixture + ".bak") and not FileAccess.file_exists(_save_fixture + ".tmp"),
		"Persistence fixture is new and isolated"):
		_save_fixture = ""
		return ""
	SD.save_path = _save_fixture
	SD.enabled = true
	return _save_fixture


func capture_portrait(label: String) -> void:
	if not _output.is_empty() and DisplayServer.get_name() != "headless":
		await get_tree().create_timer(0.4, true, false, true).timeout
		capture(label)


func capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_output)
	# Capture the asserted state without advancing accelerated animation timelines.
	RenderingServer.force_draw(false)
	check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK,
		"Screenshot saved: " + label)


# --- Private ---

func _shutdown() -> void:
	Engine.time_scale = _original_time_scale
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout


func _cleanup_case() -> void:
	SD.enabled = false
	SD.save_path = SD.SAVE_PATH
	if not _save_fixture.is_empty():
		for suffix: String in ["", ".bak", ".bak.copy", ".tmp"]:
			if FileAccess.file_exists(_save_fixture + suffix):
				check(DirAccess.remove_absolute(_save_fixture + suffix) == OK, "Remove only this story's persistence fixture")
		var archive: String = _save_fixture.get_base_dir().path_join(SD.BACKUP_DIRECTORY)
		if DirAccess.dir_exists_absolute(archive):
			for file: String in DirAccess.get_files_at(archive):
				if file.begins_with(_save_fixture.get_file() + "_"):
					check(DirAccess.remove_absolute(archive.path_join(file)) == OK, "Remove only this story's backup file")
		_save_fixture = ""
	await _clear_level()
	_restore_content()
	check(not get_tree().paused and is_equal_approx(Engine.time_scale, _test_time_scale),
		"Cleanup leaves no modal pause or hit-stop")


func _restore_content() -> void:
	if _original_data != null:
		DR.data = _original_data
		_original_data = null


func _fixture_data() -> RegistryData:
	if _original_data == null:
		_original_data = DR.data
		DR.data = _original_data.duplicate_deep(Resource.DEEP_DUPLICATE_NONE) as RegistryData
	return DR.data


func _clear_level() -> void:
	last_result = null
	var current: Node = get_tree().current_scene
	get_tree().current_scene = get_parent()
	if current != get_parent() and is_instance_valid(current):
		current.queue_free()
	await frames()
	map = null
	map_ui = null
	map_canvas = null
	battle = null
	battle_ui = null
	shop = null
	AM.stop_battle_sfx()
