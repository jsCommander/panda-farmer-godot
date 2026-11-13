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
	config.approach_duration = 0.15
	config.impact_duration = 0.2
	config.return_duration = 0.15
	config.feedback_duration = 0.25
	level.battle = config
	get_tree().root.add_child(level)
	await get_tree().create_timer(0.2).timeout
	var controller: BattleController = level.get_node("BattleController")
	await _capture("01-battle")
	var slot: int = controller.session.options.find(controller.session.entry)
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_1 + slot
	key.pressed = true
	Input.parse_input_event(key)
	await get_tree().create_timer(0.22).timeout
	assert(controller.session.turns == 1, "Number shortcut must select an enemy")
	await _capture("02-hit")
	await get_tree().create_timer(1.0).timeout
	for index: int in controller.session.options.size():
		if controller.session.options[index] != controller.session.entry:
			SB.answer_selected.emit(index)
			break
	await get_tree().create_timer(0.22).timeout
	await _capture("03-block")
	await get_tree().create_timer(1.2).timeout
	while not controller.session.is_finished():
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await get_tree().create_timer(0.9).timeout
	await _capture("04-victory")
	level.queue_free()
	await get_tree().process_frame
	AM.stop_battle_sfx()
	await get_tree().create_timer(0.1).timeout
	print("Visual smoke test passed; screenshots: %s" % _output)
	get_tree().quit()


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path: String = _output.path_join(label + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("Screenshot: %s" % path)
