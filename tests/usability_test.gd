extends Node

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _output: String


# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile to protect real saves.")
		get_tree().quit(1)
		return
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	if not _output.is_empty():
		DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


# --- Private ---

func _run() -> void:
	PD.profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	PD.selected_level_id = ""
	var shared_ui: LevelUI = preload("res://components/ui/level_ui.tscn").instantiate()
	_check(shared_ui.get_child_count() == 2 and shared_ui.has_node("Actions/MenuButton")
		and shared_ui.has_node("DialogManager"), "The shared UI scene owns only menu controls and DialogManager")
	_check(not shared_ui.has_node("Header") and not shared_ui.has_node("CoinFlight")
		and shared_ui.get("panda_data") == null, "The shared base has no map/battle HUD, status snapshot or coin effect")
	shared_ui.free()
	var map: Node = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await _layout()
	var view: Control = map.get_node("UI/MapCanvas")
	var manager: DialogManager = map.dialog_manager
	for button: Button in map.ui.actions.get_children():
		_check(button.visible and button.text.is_empty() and button.icon != null
			and button.size == Vector2(96, 96), "Compact icon-only map action: " + button.name)
		_check(map.map_ui.contains_pointer(button.get_global_transform_with_canvas() * (button.size * 0.5)),
			"Shared action presses are excluded from map travel input: " + button.name)
	_check(map.ui.get_node("%Header") is HBoxContainer and not map.ui.has_node("CoinFlight")
		and not map.ui.has_node("Header/QuestionSlot") and not map.ui.has_node("Header/AnswersSlot")
		and not map.ui.has_node("Header/PlayerDetailsSlot"), "Map layout contains no battle slots or effects")
	_check_header_top(map.ui, map.map_ui.panda_status)
	_capture("00-map-header-top")
	await _click(map.menu_button)
	_check(manager.is_open and get_tree().paused, "The map menu opens with a real pointer tap")
	await _click(manager.current_dialog.get_node("Panel/Content/ResumeButton"))
	_check(not manager.is_open and not get_tree().paused, "Map menu resumes with a pointer tap")
	var markers: Array[LevelMarker] = []
	for island: MapIsland in map.map_canvas._islands:
		markers.append_array(island._markers)
	for marker: LevelMarker in markers:
		_check(marker.size == Vector2(120, 120), "Large map touch target: " + marker.level.id)
		_check(marker._has_point(Vector2(6, 60)) and not marker._has_point(Vector2.ZERO),
			"Circular hit area includes padded edges but not corners: " + marker.level.id)
		for other: LevelMarker in markers:
			if markers.find(marker) < markers.find(other):
				_check(map._points[markers.find(marker)].position.distance_to(map._points[markers.find(other)].position) >= 128.0,
					"Map touch targets never overlap: %s / %s" % [marker.level.id, other.level.id])
	_capture("01-larger-map-targets")
	# Press outside the old 72px square, through the GUI rather than emitting a signal.
	await _click(markers[0], Vector2(6, 60))
	_check(await _wait_for(func() -> bool: return map.map_ui.is_level_preview_visible() and not map._travelling),
		"Padded edge tap opens the description after travel")
	_check(get_tree().current_scene == map and not manager.is_open and not get_tree().paused,
		"Selecting a point shows a nonmodal preview without automatically starting battle")
	var preview: MapLevelCard = map.map_ui.level_card
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1024, 768), Vector2i(1280, 720)]:
		get_window().size = resolution
		await _layout()
		var composition: Rect2 = preview.get_global_rect().merge(map.map_ui.panda_slot.get_global_rect())
		_check(absf(composition.get_center().x - get_viewport().get_visible_rect().get_center().x) <= 1.0,
			"The panda and open level preview stay centered together when resizing: " + str(resolution))
	await _click(preview.level_description)
	_check(map.map_ui.is_level_preview_visible() and get_tree().current_scene == map,
		"Touching description text keeps the card open and does not start a battle")
	await _click(preview.close_button)
	_check(not map.map_ui.is_level_preview_visible() and manager.dialog_root.get_child_count() == 0,
		"Large close button hides the preview without involving the modal manager")
	map._selected = markers[0].level
	map._show_card()
	await _layout()
	await _click(view, Vector2(8, view.size.y - 8))
	_check(not map.map_ui.is_level_preview_visible() and not get_tree().paused and not map._travelling,
		"Clicking empty map dismisses the preview without moving the panda")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = resolution
		await _layout()
		await _test_status_layout(map.ui, map.map_ui.panda_status)
		for lesson: CampaignLevelData in DR.campaign.all_levels():
			map._selected = lesson
			map._show_card()
			await _layout()
			var card: Control = preview.get_node("LevelCard")
			var play: Button = card.get_node("Content/PlayButton")
			var close: Button = card.get_node("Content/Heading/CloseButton")
			var bounds: Rect2 = Rect2(Vector2.ZERO, view.size)
			_check(bounds.encloses(card.get_global_rect()), "Full card stays on screen at %s: %s (card %s, bounds %s)" % [resolution, lesson.id, card.get_global_rect(), bounds])
			var composition: Rect2 = card.get_global_rect().merge(map.map_ui.panda_slot.get_global_rect())
			_check(absf(composition.get_center().x - bounds.get_center().x) <= 1.0
				and card.get_global_rect().position.x > map.map_ui.panda_slot.get_global_rect().end.x
				and not manager.is_open and not get_tree().paused,
				"Descriptions and gates sit to the panda's right in one centered, nonmodal composition: " + lesson.id)
			_check(not play.visible or (card.get_global_rect().encloses(play.get_global_rect()) and play.size.y >= 112),
				"Large Play button stays inside the card: " + lesson.id)
			_check(close.size.x >= 96 and close.size.y >= 96, "Large close target: " + lesson.id)
			_check(card.get_node("Content/LevelDescription").get_theme_font_size("font_size") >= 32,
				"Readable description text: " + lesson.id)
			if lesson.id in ["meadow", "forest_adjectives", "pastures", "space_gaps", "numbers_boss"] and resolution.x == 960:
				_capture("02-small-screen-" + lesson.id)
			preview.close_button.pressed.emit()
	get_window().size = Vector2i(1280, 720)
	await _layout()
	map._selected = DR.campaign.zones[0].levels[0]
	map._show_card()
	await _layout()
	# The Play button must still be the explicit way to enter the encounter.
	await _click(preview.play_button)
	var entered: bool = await _wait_for(func() -> bool: return get_tree().current_scene != null and get_tree().current_scene.name == "BattleLevel")
	_check(entered, "Large Play button enters the selected battle")
	if entered:
		await _test_answers(get_tree().current_scene)
	get_tree().current_scene.queue_free()
	await get_tree().process_frame
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Usability tests: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_answers(level: Node) -> void:
	var controller: BattleController = level.get_node("BattleController")
	var hud: BattleUI = level.ui
	_check(not hud.has_node("Actions/ShopButton") and not hud.has_node("Actions/CodexButton")
		and hud.has_node("CoinFlight") and hud.get_node("%Header") is GridContainer
		and hud.get_node("%Header").columns == 1,
		"Battle owns its centered question/answer column and coin effects without hidden map buttons")
	var progress: Control = hud.battle_progress
	var question: Control = hud.question_panel
	var viewport_rect: Rect2 = hud.get_viewport().get_visible_rect()
	_check_header_top(hud, hud.panda_status)
	_capture("00-battle-header-top")
	_check(progress.get_global_rect().end.y < question.get_global_rect().position.y
		and is_equal_approx(progress.get_global_rect().get_center().x, viewport_rect.get_center().x)
		and progress.get_global_rect().position.y <= 24.0,
		"Progress stays at the top center, above the question")
	_check(not progress.get_global_rect().intersects(level.ui.panda_status.get_global_rect())
		and not progress.get_global_rect().intersects(level.menu_button.get_global_rect()),
		"Top progress does not overlap health or the touch menu")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1024, 768), Vector2i(2160, 1080)]:
		get_window().size = resolution
		await _layout()
		await _test_status_layout(hud, hud.panda_status, hud)
		_check_battle_header(hud)
		if resolution == Vector2i(960, 540):
			_capture("00-battle-header-960x540")
	get_window().size = Vector2i(1280, 720)
	await _layout()
	await _click(level.menu_button)
	_check(level.dialog_manager.is_open and get_tree().paused, "The container-aligned battle menu accepts a real pointer tap")
	await _click(level.dialog_manager.current_dialog.get_node("Panel/Content/ResumeButton"))
	for correct: bool in [true, false]:
		var slot: int = controller.session.options.find(controller.session.entry)
		if not correct:
			slot = (slot + 1) % 3
		var button: Button = hud.answers.buttons[slot]
		_check(button.size.y >= 112, "Answer is large enough for a finger")
		await _click(button)
		_check(controller.session.state == Constants.BattleState.RESOLVING, "Pointer press selects an answer")
		_check(await _wait_for(func() -> bool: return controller.session.state == Constants.BattleState.AWAITING_ANSWER),
			"Next question becomes available")
		_check(level.ui.panda_data.health == controller.session.player_health
			and level.ui.panda_data.max_health == controller.session.config.player.max_health
			and level.ui.panda_data.defense == controller.session.config.player.defense + controller.session.armor,
			"Shared panda values match presented battle health and permanent defense")
		for index: int in 3:
			var answer: Button = hud.answers.buttons[index]
			_check(answer.modulate == Color.WHITE and not answer.button_pressed and not answer.has_focus(),
				"No selection or previous feedback remains on the next question")
			_check(answer.get_theme_stylebox("hover") == answer.get_theme_stylebox("normal"),
				"A pointer left over an answer cannot look like a hint")
		_capture("03-after-correct" if correct else "04-after-mistake")
	# Genuine hints from the purchased support skill must still work, not hover states.
	controller.start(controller.session.config, [DR.skills["fireball"], DR.skills["renewal"], DR.skills["meteor"]], DR.campaign.skill_slots)
	for mistake: int in 3:
		var wrong: int = (controller.session.options.find(controller.session.entry) + 1) % 3
		SB.answer_selected.emit(wrong)
		await _wait_for(func() -> bool: return controller.session.state == Constants.BattleState.AWAITING_ANSWER)
	_check(not controller.session.hint_visible and controller.session.is_skill_ready(1),
		"Good Advice is stored instead of revealing an answer automatically")
	SB.skill_use_requested.emit(1)
	await _wait_for(func() -> bool: return controller.session.state == Constants.BattleState.AWAITING_ANSWER)
	var marked: int = 0
	for index: int in 3:
		if hud.answers.buttons[index].modulate != Color.WHITE:
			marked += 1
	_check(controller.session.hint_visible and marked == 1, "Only the explicit Good Advice skill intentionally marks a future answer")
	SB.restart_requested.emit()
	for index: int in 3:
		_check(hud.answers.buttons[index].modulate == Color.WHITE,
			"Restart clears even an intentional hint")


func _test_status_layout(ui: LevelUI, status: PandaStatus, battle_ui: BattleUI = null) -> void:
	_check_header_top(ui, status)
	var original: PandaStatusData = status.data
	var large: PandaStatusData = PandaStatusData.new()
	large.health = 19
	large.max_health = 19
	large.attack = 10
	large.defense = 7
	large.coins = 2_000_000_000
	large.stars = 105
	status.data = large
	await _layout()
	var rect: Rect2 = status.get_global_rect()
	if battle_ui != null:
		_check(not status.stats_panel.visible and not status.show_combat_stats,
			"Battle hides HP/attack/defense in the header and shows only the wallet")
		_check(rect.size.x < 500 and not rect.intersects(battle_ui.battle_progress.get_global_rect())
			and not rect.intersects(ui.actions.get_global_rect()),
			"Even a maximum battle wallet fits left of progress and pause")
		await _test_header_height_independence(ui, status, battle_ui.question_panel)
		_check_battle_header(battle_ui)
		status.data = original
		await _layout()
		return
	_check(rect.size.x <= 768 and rect.size.y <= 80,
		"Even the maximum wallet fits the single-row stats and resources layout")
	var stats: Backplate = status.get_node("StatsPanel")
	var wallet: Backplate = status.get_node("WalletPanel")
	_check(stats.get_global_rect().end.x < wallet.get_global_rect().position.x
		and is_equal_approx(stats.get_global_rect().get_center().y, wallet.get_global_rect().get_center().y),
		"Separate stats and resource surfaces stay side by side on one line")
	var stats_style: StyleBoxFlat = stats.get_theme_stylebox("panel") as StyleBoxFlat
	var wallet_style: StyleBoxFlat = wallet.get_theme_stylebox("panel") as StyleBoxFlat
	_check(stats_style != null and wallet_style != null
		and stats_style.shadow_size > 0 and wallet_style.shadow_size > 0,
		"Only the two outer backplates cast shadows, with no enclosing surface")
	_check(not rect.intersects(ui.actions.get_global_rect()), "Panda values do not overlap common action icons")
	_check_header_top(ui, status)
	await _test_header_height_independence(ui, status, battle_ui.question_panel if battle_ui != null else null)
	if battle_ui != null:
		_check(not rect.intersects(battle_ui.question_panel.get_global_rect())
			and not rect.intersects(battle_ui.skill_hand.get_global_rect()),
			"The common block fits beside questions and above battle-only skills")
		_check_battle_header(battle_ui)
	status.data = original
	await _layout()
	_check_header_top(ui, status)


func _check_header_top(ui: LevelUI, status: PandaStatus) -> void:
	var header: Control = ui.get_node("%Header")
	var panda: Control = status
	var stats: Control = panda.get_node("StatsPanel")
	var wallet: Control = panda.get_node("WalletPanel")
	if ui is BattleUI:
		_check(is_equal_approx(panda.get_global_rect().position.y, 16.0)
			and is_equal_approx(wallet.get_global_rect().position.y, 16.0)
			and is_equal_approx(ui.actions.get_global_rect().position.y, 16.0),
			"Battle wallet and pause occupy the top edge independently of the question grid")
		_check(not stats.visible and wallet.visible, "Only coins and stars remain in the battle's upper-left corner")
		return
	var top: float = header.get_global_rect().position.y
	_check(is_equal_approx(top, 32.0)
		and is_equal_approx(panda.get_global_rect().position.y, top)
		and is_equal_approx(ui.actions.get_global_rect().position.y, top)
		and is_equal_approx(stats.get_global_rect().position.y, top)
		and is_equal_approx(wallet.get_global_rect().position.y, top),
		"Stats, wallet and actions share the fixed top inset on " + ui.name)
	_check(is_equal_approx(panda.size.y, ceilf(panda.get_combined_minimum_size().y)),
		"The compact status keeps its natural height instead of stretching to buttons or questions")
	for panel: Control in [stats, wallet]:
		var style: StyleBox = panel.get_theme_stylebox("panel")
		_check(style.content_margin_left == 18.0 and style.content_margin_right == 18.0
			and style.content_margin_top == 12.0 and style.content_margin_bottom == 12.0,
			"The status panel's content insets remain independent of the header row: " + panel.name)
	for button: Button in ui.actions.get_children():
		if button.visible:
			_check(is_equal_approx(button.get_global_rect().position.y, top) and button.size.x >= 96 and button.size.y >= 96,
				"Top alignment preserves the action's touch target: " + button.name)


func _test_header_height_independence(ui: LevelUI, status: PandaStatus, question: Control = null) -> void:
	var panda: Rect2 = status.get_global_rect()
	var stats: Rect2 = status.get_node("StatsPanel").get_global_rect()
	var wallet: Rect2 = status.get_node("WalletPanel").get_global_rect()
	var menu_minimum: Vector2 = ui.menu_button.custom_minimum_size
	var question_height: float = question.size.y if question != null else 0.0
	ui.menu_button.custom_minimum_size = Vector2(menu_minimum.x, 256)
	await _layout()
	_check(status.get_global_rect() == panda
		and status.get_node("StatsPanel").get_global_rect() == stats
		and status.get_node("WalletPanel").get_global_rect() == wallet,
		"Even a 256px-tall menu cannot move or enlarge stats and wallet on " + ui.name)
	_check_header_top(ui, status)
	if question != null:
		_check(is_equal_approx(question.size.y, question_height),
			"A taller action does not stretch the question panel either")
	ui.menu_button.custom_minimum_size = menu_minimum
	if question != null:
		var question_minimum: Vector2 = question.custom_minimum_size
		question.custom_minimum_size = Vector2(question_minimum.x, 320)
		await _layout()
		_check(status.get_global_rect() == panda
			and status.get_node("StatsPanel").get_global_rect() == stats
			and status.get_node("WalletPanel").get_global_rect() == wallet
			and is_equal_approx(ui.menu_button.size.y, menu_minimum.y),
			"A taller question cannot shift stats, wallet or menu away from the top edge")
		_check_header_top(ui, status)
		question.custom_minimum_size = question_minimum
	await _layout()


func _check_battle_header(ui: BattleUI) -> void:
	var panda: Rect2 = ui.panda_status.get_global_rect()
	var question: Rect2 = ui.question_panel.get_global_rect()
	var menu: Rect2 = ui.menu_button.get_global_rect()
	var answers: Rect2 = ui.answers.get_global_rect()
	_check(not menu.intersects(question) and not menu.intersects(panda) and not menu.intersects(answers),
		"Menu has its own header column and never covers the question, HP or answers")
	_check(panda.end.y < question.position.y and ui.battle_progress.get_global_rect().end.y < question.position.y
		and menu.position.y < question.position.y,
		"Wallet, progress and pause sit above the question block")
	_check(is_equal_approx(answers.position.x, question.position.x)
		and is_equal_approx(answers.size.x, question.size.x)
		and answers.position.y > question.end.y,
		"Answers follow the question in the same centered column, with a separate row")
	var center_x: float = ui.get_viewport().get_visible_rect().get_center().x
	_check(is_equal_approx(question.get_center().x, center_x)
		and is_equal_approx(answers.get_center().x, center_x)
		and is_equal_approx(question.size.x, 1080.0),
		"Question and answers share a compact, screen-centered 1080px column at every aspect ratio")
	_check(ui.get_viewport().get_visible_rect().encloses(menu)
		and ui.get_viewport().get_visible_rect().encloses(question),
		"Question and menu stay within the viewport")


func _layout() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _click(control: Control, local_point: Vector2 = Vector2(-1, -1)) -> void:
	var point: Vector2 = control.size * 0.5 if local_point.x < 0 else local_point
	var position_in_viewport: Vector2 = control.get_global_transform_with_canvas() * point
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = position_in_viewport
	get_viewport().push_input(motion, true)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = position_in_viewport
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	get_viewport().push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _wait_for(condition: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + 5000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return condition.call()


func _capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK, "Capture " + label)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + description)
