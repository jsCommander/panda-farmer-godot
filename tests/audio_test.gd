extends Node

# --- Constants ---

const EXPECTED: Dictionary[int, String] = {
	Constants.Sfx.HIT: "hit", Constants.Sfx.COUNTER: "hit",
	Constants.Sfx.BLOCK: "incorrect", Constants.Sfx.LOSE: "incorrect",
	Constants.Sfx.CORRECT: "correct", Constants.Sfx.WIN: "complete", Constants.Sfx.COIN: "reward",
	Constants.Sfx.CLICK: "ui_click", Constants.Sfx.HOVER: "ui_hover",
	Constants.Sfx.PURCHASE: "ui_confirm", Constants.Sfx.EQUIP: "ui_confirm",
	Constants.Sfx.MENU_OPEN: "ui_open", Constants.Sfx.MENU_CLOSE: "ui_back",
	Constants.Sfx.DASH: "whoosh", Constants.Sfx.SPAWN: "landing",
	Constants.Sfx.FOOTSTEP: "footstep", Constants.Sfx.LANDING: "landing",
	Constants.Sfx.SKILL_ATTACK: "magic", Constants.Sfx.SKILL_SUPPORT: "magic",
	Constants.Sfx.ULTIMATE: "magic", Constants.Sfx.BURN: "magic",
	Constants.Sfx.POISON: "magic", Constants.Sfx.FREEZE: "magic",
}

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _steps: int = 0
var _landings: int = 0

# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile to protect real saves.")
		get_tree().quit(1)
		return
	_run.call_deferred()

# --- Handlers ---

func _on_map_step() -> void:
	_steps += 1
	_check(_playing(Constants.Sfx.FOOTSTEP), "A real map foot contact plays the selected grass step")


func _on_map_landing() -> void:
	_landings += 1
	_check(_playing(Constants.Sfx.LANDING) and not _playing(Constants.Sfx.FOOTSTEP),
		"Arrival replaces the final step with one soft landing")

# --- Private ---

func _run() -> void:
	_test_registry()
	_test_ui_and_volume()
	await _test_map()
	await _test_battle()
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	_check(AM._sfx_playing.is_empty() and AM._sfx_queue.is_empty(), "Shutdown clears every selected cue")
	print("Audio: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_registry() -> void:
	_check(EXPECTED.size() == Constants.Sfx.size(), "Every public SFX id has an approved mapping at startup, including map-only launches")
	var unique: Dictionary[String, bool] = {}
	for id: int in EXPECTED:
		var stream: AudioStreamWAV = AM._sfx_registry.get(id) as AudioStreamWAV
		var event: String = EXPECTED[id]
		_check(stream != null and stream.resource_path == "res://assets/audio/sfx/%s.wav" % event,
			"Approved mapping: %s → %s" % [Constants.Sfx.find_key(id), event])
		if stream != null:
			_check(stream.get_length() > 0.0 and stream.mix_rate == 44100
				and stream.format == AudioStreamWAV.FORMAT_16_BITS and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED,
				"Imported cue is nonempty 44.1 kHz / 16-bit, one-shot PCM: " + event)
		unique[event] = true
	_check(unique.size() == 14, "All 14 chosen sounds are used, without importing the other audition candidates")


func _test_ui_and_volume() -> void:
	var button: Button = Button.new()
	add_child(button)
	button.pressed.emit()
	_check(_playing(Constants.Sfx.CLICK), "The existing automatic button hook uses the chosen UI click")
	AM._last_hover = Time.get_ticks_msec() - 101
	button.focus_entered.emit()
	_check(_playing(Constants.Sfx.HOVER), "Keyboard focus uses the selected tick, not another copy of click")
	var count: int = AM._sfx_playing.size()
	button.mouse_entered.emit()
	_check(AM._sfx_playing.size() == count, "Mouse/focus events in the same hover window do not stack cues")
	for index: int in 100:
		for id: Constants.Sfx in [Constants.Sfx.CLICK, Constants.Sfx.EQUIP, Constants.Sfx.PURCHASE,
			Constants.Sfx.MENU_OPEN, Constants.Sfx.MENU_CLOSE]:
			AM.play_ui_sfx(id)
	_check(AM._sfx_queue.is_empty() and AM._sfx_playing.size() <= 6, "Rapid UI browsing never queues delayed copies")
	var original: float = SD.sfx_volume
	AM.set_sfx_volume(0.0)
	_check(AM.muted and AudioServer.is_bus_mute(AudioServer.get_bus_index("Sfx")),
		"The shared mute control silences UI, battle and movement together")
	AM.set_sfx_volume(original)
	_check(not AM.muted and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Sfx")), "SFX settings restore normally without real save writes")
	button.queue_free()
	_stop_all()


func _test_map() -> void:
	PD.profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	PD.selected_level_id = ""
	PD.profile.stars[DR.campaign.zones[0].levels[0].id] = 3
	var map: Node = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	var panda: MapPanda = map.get_node("%PandaAnchor")
	panda.stepped.connect(_on_map_step)
	panda.landed.connect(_on_map_landing)
	map._on_level_selected(DR.campaign.zones[0].levels[1].id)
	_check(await _wait_for(func() -> bool: return not map._travelling), "Map movement still finishes normally")
	_check(_steps >= 1 and _landings == 1, "Steps happen only while moving, followed by one landing")
	_check(_playing(Constants.Sfx.MENU_OPEN), "Arrival opens the inline level card with the selected expansion cue")
	var steps: int = _steps
	map._on_level_selected(DR.campaign.zones[0].levels[1].id)
	_check(_steps == steps and _landings == 1, "Selecting the current location does not invent footsteps or a landing")
	map._clear_selection()
	_check(_playing(Constants.Sfx.MENU_CLOSE), "Dismissing the inline card uses the selected minimize cue")
	map._on_level_selected(DR.campaign.zones[0].levels[0].id)
	map.open_pause()
	await get_tree().create_timer(0.3, true, false, true).timeout
	_check(_steps == steps, "Pausing the existing movement tween also pauses its foot-contact cues")
	map.dialog_manager.close_dialog()
	_check(await _wait_for(func() -> bool: return not map._travelling), "Movement resumes after the normal modal pause")
	map.queue_free()
	await get_tree().process_frame
	_check(not _playing(Constants.Sfx.FOOTSTEP) and not _playing(Constants.Sfx.LANDING), "Leaving the map clears movement sounds")
	_stop_all()


func _test_battle() -> void:
	var level: BattleLevel = load(Constants.BATTLE_SCENE).instantiate()
	level.use_campaign_selection = false
	level.use_profile_equipment = false
	level.record_rewards = false
	var config: BattleData = level.battle.duplicate()
	config.waves = null
	config.defeat_target = 0
	config.replenish_enemies = false
	config.enemies = []
	for source: CombatantData in level.battle.enemies:
		var enemy: CombatantData = source.duplicate()
		enemy.max_health = 50
		enemy.attack = 1
		enemy.skills = [DR.skills["basic_attack"]]
		config.enemies.append(enemy)
	level.battle = config
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	_stop_all()
	SB.answer_selected.emit(level.session.options.find(level.session.entry))
	_check(_playing(Constants.Sfx.CORRECT) and _playing(Constants.Sfx.DASH) and not _playing(Constants.Sfx.BLOCK),
		"A correct answer immediately plays confirmation and whoosh, without the error cue")
	_check(await _wait_for(func() -> bool: return _playing(Constants.Sfx.HIT)), "The approved punch plays at actual combat contact")
	_check(await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER), "Correct-answer presentation completes")
	_stop_all()
	SB.answer_selected.emit((level.session.options.find(level.session.entry) + 1) % 3)
	_check(_playing(Constants.Sfx.BLOCK) and not _playing(Constants.Sfx.CORRECT), "A wrong answer uses error B, never the success chime")
	_check(await _wait_for(func() -> bool: return _playing(Constants.Sfx.COUNTER)), "An enemy counterattack uses the selected physical impact")
	_check(await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER), "Wrong-answer presentation completes")
	_stop_all()
	level.session.charges[1] = level.session.slot_rules[1].threshold
	SB.skill_use_requested.emit(1)
	_check(await _wait_for(func() -> bool: return _playing(Constants.Sfx.SKILL_SUPPORT)), "A manual healing cast uses the selected teleport/magic cue")
	_check(await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER), "Healing presentation completes")
	_check(not _playing(Constants.Sfx.HIT) and not _playing(Constants.Sfx.CORRECT), "Healing does not add an unrelated punch or correct-answer chime")
	_stop_all()
	var result: BattleSession = BattleSession.new()
	result.state = Constants.BattleState.VICTORY
	SB.battle_finished.emit(result)
	_check(_playing(Constants.Sfx.WIN) and not _playing(Constants.Sfx.COIN), "Victory uses the steel-drum completion jingle, not the coin pickup")
	AM.stop_battle_sfx()
	result.state = Constants.BattleState.DEFEAT
	SB.battle_finished.emit(result)
	_check(_playing(Constants.Sfx.LOSE) and not _playing(Constants.Sfx.WIN), "Defeat never plays the victory jingle")
	level.queue_free()
	await get_tree().process_frame


func _playing(id: Constants.Sfx) -> bool:
	return id in AM._sfx_playing.values()


func _stop_all() -> void:
	for id: int in Constants.Sfx.values():
		AM.stop_sfx(id)


func _wait_for(predicate: Callable, seconds: float = 3.0) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return predicate.call()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
