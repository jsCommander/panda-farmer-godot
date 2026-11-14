extends Node

var _output: String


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


func _run() -> void:
	var level: Node2D = load("res://levels/battle/battle_level.tscn").instantiate()
	var config: BattleData = level.battle.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	level.battle = config
	level.record_rewards = false
	level.use_campaign_selection = false
	get_tree().root.add_child(level)
	await get_tree().create_timer(0.2).timeout
	var controller: BattleController = level.get_node("BattleController")
	await _capture("01-battle")
	_press_escape()
	await get_tree().process_frame
	assert(get_tree().paused, "Escape must pause the battle")
	await _capture("01-pause")
	_press_escape()
	await get_tree().process_frame
	assert(not get_tree().paused, "A second Escape must resume the battle")
	var slot: int = controller.session.options.find(controller.session.entry)
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_1 + slot
	key.pressed = true
	var hit_started: int = Time.get_ticks_msec()
	Input.parse_input_event(key)
	await get_tree().create_timer(0.12).timeout
	assert(controller.session.turns == 1, "Number shortcut must select an enemy")
	SB.answer_selected.emit(slot)
	assert(controller.session.turns == 1, "Fast animation must still lock repeat input")
	await _capture("02-hit")
	await SB.turn_presented
	print("Measured normal hit: %d ms" % (Time.get_ticks_msec() - hit_started))
	var miss_started: int = Time.get_ticks_msec()
	for index: int in controller.session.options.size():
		if controller.session.options[index] != controller.session.entry:
			SB.answer_selected.emit(index)
			break
	await get_tree().create_timer(0.12).timeout
	await _capture("03-block")
	await SB.turn_presented
	print("Measured normal mistake: %d ms" % (Time.get_ticks_msec() - miss_started))
	while not controller.session.is_finished():
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await SB.turn_presented
	await _capture("04-victory")
	level.queue_free()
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
