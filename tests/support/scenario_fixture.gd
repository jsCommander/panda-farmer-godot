class_name ScenarioFixture extends Node

# --- State ---

var safe: bool = false
var checks: int = 0
var failures: int = 0
var map: BaseLevel
var map_ui: MapUI
var map_canvas: MapCanvas
var battle: BattleLevel
var battle_ui: BattleUI
var shop: BaseDialog
var last_turn: BattleTurn
var _output: String = ""
var _save_fixture: String = ""
var _finishing: bool = false

# --- Lifecycle ---

func _ready() -> void:
	safe = OS.get_cmdline_user_args().has("--test-profile") and not SD.enabled
	if not safe:
		printerr("Scenario requires -- --test-profile; refusing to touch real progress.")
		get_tree().quit(2)
		return
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	PD.restore({})
	PD.selected_level_id = ""
	PD.selected_zone_id = ""
	SB.turn_started.connect(_on_turn_started)
	get_tree().create_timer(120.0, true, false, true).timeout.connect(_on_timeout)
	print("SCENARIO " + get_parent().name)

# --- Handlers ---

func _on_turn_started(turn: BattleTurn) -> void:
	last_turn = turn


func _on_timeout() -> void:
	if _finishing:
		return
	check(false, "Scenario exceeded its 120-second deadline")
	finish()

# --- Public ---

func check(condition: bool, description: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)
	return condition


func until(condition: Callable, description: String, seconds: float = 8.0) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return check(condition.call(), description)


func frames(count: int = 3) -> void:
	for frame: int in count:
		await get_tree().process_frame


func click(control: Control) -> void:
	if not check(control.is_visible_in_tree(), "Control is visible: " + str(control.name)):
		return
	await click_at(control.get_global_transform_with_canvas() * (control.size * 0.5))


func click_at(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	get_viewport().push_input(motion, true)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		get_viewport().push_input(event, true)
	await frames()


func refresh_player() -> void:
	PD.campaign.refresh_unlocks(DR.items, DR.skills)
	PD.effective_stats = CampaignBalance.effective_stats(PD.player, DR.items)
	SB.player_changed.emit()


func open_map() -> void:
	map = load(Constants.MAP_SCENE).instantiate() as BaseLevel
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	map_ui = map.get_node("%UI") as MapUI
	map_canvas = map.get_node("%MapWorld") as MapCanvas
	await frames()


func marker(id: String) -> LevelMarker:
	for island: Node in map_canvas.get_children():
		if island is not MapIsland:
			continue
		for child: Node in island.get_children():
			if child is LevelMarker and child.level.id == id:
				return child as LevelMarker
	return null


func select_level(id: String) -> void:
	var target: LevelMarker = marker(id)
	if not check(target != null, "Map contains the requested level: " + id):
		return
	var camera: MapCamera = map.get_node("%MapCamera") as MapCamera
	var event: InputEventPanGesture = InputEventPanGesture.new()
	event.position = get_viewport().get_visible_rect().size * 0.5
	event.delta = (target.global_position + target.size * 0.5 - camera.get_screen_center_position()) * camera.zoom / camera.scroll_step
	get_viewport().push_input(event, true)
	await frames()
	await click(target)
	await until(func() -> bool: return map_ui.is_level_preview_visible(), "Selected level shows its card")


func play_selected() -> void:
	await click(map_ui.level_card.play_button)
	if not await until(func() -> bool: return get_tree().current_scene is BattleLevel, "Play opens the actual battle scene"):
		return
	battle = get_tree().current_scene as BattleLevel
	battle_ui = battle.ui as BattleUI
	await battle_idle()


func open_shop() -> void:
	await click(map_ui.shop_button)
	if not check(map.dialog_manager.is_open, "Map shop button opens a dialog"):
		return
	shop = map.dialog_manager.current_dialog
	await frames()


func select_catalog_entry(groups: VBoxContainer, scroll: ScrollContainer, title: String) -> CatalogTile:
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


func select_item(id: String) -> CatalogTile:
	return await select_catalog_entry(shop.get_node("%ItemGroups") as VBoxContainer,
		shop.get_node("%CatalogScroll") as ScrollContainer, DR.items[id].display_name)


func close_shop() -> void:
	await click(shop.get_node("%CloseButton") as Button)
	check(not map.dialog_manager.is_open and not get_tree().paused, "Closing the shop returns control to the map")


func start_battle(data: CampaignLevelData) -> void:
	battle = load(Constants.BATTLE_SCENE).instantiate() as BattleLevel
	battle.use_campaign_selection = false
	battle.record_rewards = false
	battle.level_data = data
	get_tree().root.add_child(battle)
	get_tree().current_scene = battle
	battle_ui = battle.ui as BattleUI
	await battle_idle()


func battle_idle() -> bool:
	var idle: bool = await until(func() -> bool:
		return battle.session != null and battle.session.state in [Constants.BattleState.AWAITING_ANSWER,
			Constants.BattleState.VICTORY, Constants.BattleState.DEFEAT], "Actual battle presentation finishes")
	await frames()
	return idle


func answer(correct: bool = true) -> void:
	if not check(battle.session.state == Constants.BattleState.AWAITING_ANSWER, "Battle is accepting an answer"):
		return
	var slot: int = battle.session.options.find(battle.session.entry)
	if not correct:
		slot = (slot + 1) % battle.session.options.size()
	var turns: int = battle.session.turns
	await click(battle_ui.answers.buttons[slot])
	if not check(battle.session.turns == turns + 1, "Answer button submits exactly one answer"):
		return
	await battle_idle()


func skill_card(slot_id: String) -> BattleSkillCard:
	for card: BattleSkillCard in battle_ui.skill_hand.cards:
		if battle.session.skill_slots[card.slot].id == slot_id:
			return card
	return null


func enemy_slot(id: String) -> int:
	for slot: int in battle.session.enemy_health.size():
		var enemy: EnemyData = battle.session.enemy_data(slot)
		if enemy != null and enemy.id == id:
			return slot
	return -1


func use_skill(slot_id: String) -> void:
	var card: BattleSkillCard = skill_card(slot_id)
	if not check(card != null and not card.disabled, "Chosen skill card is ready: " + slot_id):
		return
	var used: int = battle.session.skills_triggered
	await click(card)
	check(battle.session.skills_triggered == used + 1, "Skill card applies exactly one activation")
	await battle_idle()


func win_battle(use_attack: bool = false) -> void:
	var actions: int = 0
	while battle.session.state == Constants.BattleState.AWAITING_ANSWER and actions < 150:
		var card: BattleSkillCard = skill_card("attack")
		if use_attack and card != null and not card.disabled:
			await use_skill("attack")
		else:
			await answer()
		actions += 1
	check(battle.session.state == Constants.BattleState.VICTORY, "Player reaches victory by answering, without changing battle state")


func result_dialog() -> BattleResultDialog:
	return battle.dialog_manager.current_dialog as BattleResultDialog


func return_to_map() -> void:
	var dialog: BattleResultDialog = result_dialog()
	if not check(dialog != null, "Finished battle shows its result dialog"):
		return
	await click(dialog.continue_button)
	if not await until(func() -> bool:
		return get_tree().current_scene is BaseLevel and not (get_tree().current_scene as BaseLevel).in_battle,
		"Continue returns to the actual map"):
		return
	map = get_tree().current_scene as BaseLevel
	map_ui = map.get_node("%UI") as MapUI
	map_canvas = map.get_node("%MapWorld") as MapCanvas
	await frames()


func save_fixture() -> String:
	var directory: String = ProjectSettings.globalize_path("res://releases/ui-review/save-fixtures")
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fixture-root="):
			directory = argument.trim_prefix("--fixture-root=")
	if not check(directory.is_absolute_path() and not directory.begins_with("res://")
		and directory.simplify_path() == directory and directory.ends_with("/releases/ui-review/save-fixtures"),
		"Persistence fixture uses an absolute isolated review directory, including packaged launches"):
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


func capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_output)
	await frames()
	RenderingServer.force_draw(false)
	check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK,
		"Screenshot saved: " + label)


func finish() -> void:
	if _finishing:
		return
	_finishing = true
	if checks == 0:
		check(false, "Scenario made no assertions")
	SD.enabled = false
	SD.save_path = SD.SAVE_PATH
	if not _save_fixture.is_empty():
		for suffix: String in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(_save_fixture + suffix):
				check(DirAccess.remove_absolute(_save_fixture + suffix) == OK, "Remove only this story's persistence fixture")
	var current: Node = get_tree().current_scene
	if current != get_parent() and is_instance_valid(current):
		current.queue_free()
	await frames()
	check(not get_tree().paused and is_equal_approx(Engine.time_scale, 1.0), "Cleanup leaves no modal pause or hit-stop")
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("%s %s: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL", get_parent().name, checks, failures])
	get_tree().quit(0 if failures == 0 else 1)
