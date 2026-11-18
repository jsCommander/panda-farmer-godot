extends Node

# --- State ---

var _output: String


# --- Lifecycle ---

func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Use a graphical Godot run with -- --output=/absolute/screenshot/directory")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


# --- Private ---

func _run() -> void:
	var level: Node2D = load("res://levels/battle/battle_level.tscn").instantiate()
	var config: BattleData = level.battle.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	level.battle = config
	level.record_rewards = false
	level.use_campaign_selection = false
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await get_tree().create_timer(0.2).timeout
	var controller: BattleLevel = level
	var menu: Button = level.menu_button
	var manager: DialogManager = level.dialog_manager
	await _capture("01-battle")
	await _click(menu)
	assert(get_tree().paused and manager.is_open, "On-screen menu must open pause without a keyboard")
	await _capture("01-touch-menu")
	await _click(manager.dialog_root.get_child(0).get_node("Panel/Content/ResumeButton"))
	assert(not get_tree().paused, "On-screen resume must unpause")
	_press_escape()
	await get_tree().process_frame
	assert(get_tree().paused, "Escape must pause the battle")
	await _capture("01-pause")
	_press_escape()
	await get_tree().process_frame
	assert(not get_tree().paused, "A second Escape must resume the battle")
	var slot: int = controller.session.options.find(controller.session.entry)
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = (KEY_1 + slot) as Key
	key.pressed = true
	var hit_started: int = Time.get_ticks_msec()
	Input.parse_input_event(key)
	await get_tree().create_timer(0.12).timeout
	assert(controller.session.turns == 1, "Number shortcut must select an enemy")
	SB.answer_selected.emit(slot)
	assert(controller.session.turns == 1, "Fast animation must still lock repeat input")
	await _capture("02-hit")
	await _click(menu)
	assert(get_tree().paused, "On-screen pause also works during an attack")
	var stopped: Vector2 = level.get_node("Arena/Player").position
	await get_tree().create_timer(0.2).timeout
	assert(level.get_node("Arena/Player").position == stopped, "Pause freezes the attack animation")
	await _click(manager.dialog_root.get_child(0).get_node("Panel/Content/ResumeButton"))
	await SB.turn_presented
	print("Hit including on-screen pause: %d ms" % (Time.get_ticks_msec() - hit_started))
	var miss_started: int = Time.get_ticks_msec()
	for index: int in controller.session.options.size():
		if controller.session.options[index] != controller.session.entry:
			SB.answer_selected.emit(index)
			break
	await get_tree().create_timer(0.12).timeout
	await _capture("03-block")
	await SB.turn_presented
	print("Measured normal mistake: %d ms" % (Time.get_ticks_msec() - miss_started))
	await _click(menu)
	await _click(manager.dialog_root.get_child(0).get_node("Panel/Content/RestartButton"))
	assert(not get_tree().paused and controller.session.turns == 0, "On-screen restart begins a fresh battle")
	assert(level.ui.battle_progress.completed == 0, "Restart clears victory progress")
	while not controller.session.is_finished():
		if controller.session.state == Constants.BattleState.CHOOSING_CHALLENGE:
			level.dialog_manager.close_dialog({"accepted": true})
			continue
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
	await _capture("04-victory")
	await _click(manager.current_dialog.get_node("%PauseButton"))
	assert(get_tree().paused, "Menu remains available over the victory overlay")
	await _click(manager.dialog_root.get_child(0).get_node("Panel/Content/MapButton"))
	await get_tree().process_frame
	await get_tree().process_frame
	assert(get_tree().current_scene.name == "WorldMap" and not get_tree().paused, "On-screen map exit returns to an unpaused map")
	await _capture("05-map-after-menu-exit")
	get_tree().current_scene.queue_free()
	await get_tree().process_frame
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Visual smoke test passed; screenshots: %s" % _output)
	get_tree().quit()


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path: String = _output.path_join(label + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("Screenshot: %s" % path)


func _press_escape() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.physical_keycode = KEY_ESCAPE
	key.pressed = true
	Input.parse_input_event(key)
	var released: InputEventKey = key.duplicate()
	released.pressed = false
	Input.parse_input_event(released)


func _click(button: Button) -> void:
	var position_in_viewport: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	var pressed: InputEventMouseButton = InputEventMouseButton.new()
	pressed.position = position_in_viewport
	pressed.button_index = MOUSE_BUTTON_LEFT
	pressed.pressed = true
	get_viewport().push_input(pressed, true)
	var released: InputEventMouseButton = pressed.duplicate()
	released.pressed = false
	get_viewport().push_input(released, true)
	await get_tree().process_frame
