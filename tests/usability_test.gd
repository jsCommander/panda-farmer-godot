extends Node

var _checks: int = 0
var _failures: int = 0
var _output: String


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


func _run() -> void:
	PD.profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	PD.selected_level_id = ""
	var map: Node = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await _layout()
	var view: Control = map.get_node("UI/MapCanvas")
	for button: Button in [view.get_node("Actions/SkillsButton"), view.get_node("Actions/CodexButton")]:
		for state: String in ["font_focus_color", "font_hover_pressed_color", "font_pressed_color", "font_hover_color"]:
			_check(button.get_theme_color(state) == button.get_theme_color("font_color"),
				"Map action text keeps its dark contrast in every state: %s / %s" % [button.name, state])
	var markers: Array[LevelMarker] = map._markers
	for marker: LevelMarker in markers:
		_check(marker.size == Vector2(120, 120), "Large map touch target: " + marker.level.id)
		_check(marker._has_point(Vector2(6, 60)) and not marker._has_point(Vector2.ZERO),
			"Circular hit area includes padded edges but not corners: " + marker.level.id)
		for other: LevelMarker in markers:
			if markers.find(marker) < markers.find(other):
				_check(marker.center_in(map.map_canvas).distance_to(other.center_in(map.map_canvas)) >= 128.0,
					"Map touch targets never overlap: %s / %s" % [marker.level.id, other.level.id])
	await _capture("01-larger-map-targets")
	# Press outside the old 72px square, through the GUI rather than emitting a signal.
	await _click(markers[0], Vector2(6, 60))
	_check(await _wait_for(func() -> bool: return view.get_node("LevelCard").visible),
		"Padded edge tap opens the description after travel")
	_check(get_tree().current_scene == map, "Selecting a point does not automatically start battle")
	await _click(view.get_node("LevelCard/Content/LevelDescription"))
	_check(view.get_node("LevelCard").visible and get_tree().current_scene == map,
		"Touching description text keeps the card open and does not start a battle")
	await _click(view.get_node("LevelCard/Content/Heading/CloseButton"))
	_check(not view.get_node("LevelCard").visible, "Large close button closes the card")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = resolution
		await _layout()
		for lesson: CampaignLevelData in DR.campaign.all_levels():
			map._selected = lesson
			map._show_card()
			await _layout()
			var card: Control = view.get_node("LevelCard")
			var play: Button = card.get_node("Content/PlayButton")
			var close: Button = card.get_node("Content/Heading/CloseButton")
			var bounds: Rect2 = Rect2(Vector2.ZERO, view.size)
			_check(bounds.encloses(card.get_global_rect()), "Full card stays on screen at %s: %s (card %s, bounds %s)" % [resolution, lesson.id, card.get_global_rect(), bounds])
			_check(not play.visible or (card.get_global_rect().encloses(play.get_global_rect()) and play.size.y >= 112),
				"Large Play button stays inside the card: " + lesson.id)
			_check(close.size.x >= 96 and close.size.y >= 96, "Large close target: " + lesson.id)
			_check(card.get_node("Content/LevelDescription").get_theme_font_size("font_size") >= 32,
				"Readable description text: " + lesson.id)
			if lesson.id in ["meadow", "forest_adjectives", "pastures", "space_gaps", "numbers_boss"] and resolution.x == 960:
				await _capture("02-small-screen-" + lesson.id)
		map._close_card()
	get_window().size = Vector2i(1280, 720)
	await _layout()
	map._selected = DR.campaign.zones[0].levels[0]
	map._show_card()
	await _layout()
	# The Play button must still be the explicit way to enter the encounter.
	await _click(view.get_node("LevelCard/Content/PlayButton"))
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
	var hud: Control = level.get_node("UI/BattleHud")
	var progress: Control = hud.get_node("BattleProgress")
	var question: Control = hud.get_node("QuestionPanel")
	_check(progress.get_global_rect().position.y > question.get_global_rect().end.y
		and is_equal_approx(progress.get_global_rect().get_center().x, hud.get_global_rect().get_center().x)
		and hud.get_global_rect().end.y - progress.get_global_rect().end.y <= 24.0,
		"Progress stays at the bottom center with a small screen-edge margin")
	_check(not progress.get_global_rect().intersects(hud.get_node("PlayerPanel").get_global_rect())
		and not progress.get_global_rect().intersects(level.menu_button.get_global_rect()),
		"Bottom progress does not overlap health or the touch menu")
	for correct: bool in [true, false]:
		var slot: int = controller.session.options.find(controller.session.entry)
		if not correct:
			slot = (slot + 1) % 3
		var button: Button = level.get_node("UI/BattleHud/Answers").get_child(slot)
		_check(button.size.y >= 112, "Answer is large enough for a finger")
		await _click(button)
		_check(controller.session.state == Constants.BattleState.RESOLVING, "Pointer press selects an answer")
		_check(await _wait_for(func() -> bool: return controller.session.state == Constants.BattleState.AWAITING_ANSWER),
			"Next question becomes available")
		for index: int in 3:
			var answer: Button = level.get_node("UI/BattleHud/Answers").get_child(index)
			_check(answer.modulate == Color.WHITE and not answer.button_pressed and not answer.has_focus(),
				"No selection or previous feedback remains on the next question")
			_check(answer.get_theme_stylebox("hover") == answer.get_theme_stylebox("normal"),
				"A pointer left over an answer cannot look like a hint")
		await _capture("03-after-correct" if correct else "04-after-mistake")
	# Genuine hints from the purchased support skill must still work, not hover states.
	controller.start(controller.session.config, [DR.skills["fireball"], DR.skills["renewal"], DR.skills["meteor"]], DR.campaign.skill_slots)
	for mistake: int in 3:
		var wrong: int = (controller.session.options.find(controller.session.entry) + 1) % 3
		SB.answer_selected.emit(wrong)
		await _wait_for(func() -> bool: return controller.session.state == Constants.BattleState.AWAITING_ANSWER)
	var marked: int = 0
	for index: int in 3:
		if level.get_node("UI/BattleHud/Answers").get_child(index).modulate != Color.WHITE:
			marked += 1
	_check(controller.session.hint_visible and marked == 1, "Only the explicit Good Advice skill intentionally marks a future answer")
	SB.restart_requested.emit()
	for index: int in 3:
		_check(level.get_node("UI/BattleHud/Answers").get_child(index).modulate == Color.WHITE,
			"Restart clears even an intentional hint")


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
	await RenderingServer.frame_post_draw
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK, "Capture " + label)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + description)
