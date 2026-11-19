extends Node

# --- Constants ---

const LEVEL: PackedScene = preload("res://levels/battle/battle_level.tscn")
const STOP: PackedScene = preload("res://components/effects/hit_stop.tscn")
const HEART: Texture2D = preload("res://assets/battle/icons/rough/heart.png")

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
	await _test_recovery()
	PD.profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	PD.selected_level_id = ""
	var level: Node = LEVEL.instantiate()
	level.use_campaign_selection = false
	level.use_profile_skills = false
	level.use_profile_equipment = false
	level.record_rewards = false
	var config: BattleData = level.battle.duplicate()
	config.waves = null
	config.defeat_target = 0
	config.replenish_enemies = false
	config.hit_damage = 1
	config.enemies = []
	for source: CombatantData in level.battle.enemies:
		var enemy: CombatantData = source.duplicate()
		enemy.max_health = 20
		enemy.skills = [DR.skills["basic_attack"]]
		config.enemies.append(enemy)
	level.battle = config
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var arena: Node = level.get_node("Arena")
	var controller: BattleLevel = level
	var player: BattleFighter = arena.player
	var target: BattleFighter = arena.enemies[3]
	await _layout()
	await _test_health_and_statuses(arena)
	await _test_impacts(level, arena, controller)
	_test_skill_feedback(arena, controller.session)
	arena.hit_stop.play()
	target.impact("−1", Color.RED, 0.12, false, null, true)
	SB.restart_requested.emit()
	_check(not arena.hit_stop.active and is_equal_approx(Engine.time_scale, 1.0)
		and is_zero_approx(float(target.visual.flash_material.get_shader_parameter("amount"))),
		"Restart restores normal time and clears the previous fighter's white flash")
	_check(player.visual.flash_material != target.visual.flash_material,
		"Each fighter owns a separate flash material; hits never whiten another fighter")
	_check_material_inheritance(player.visual.get_child(0))
	arena.hit_stop.play()
	level.queue_free()
	await get_tree().process_frame
	_check(is_equal_approx(Engine.time_scale, 1.0), "Leaving battle during hit-stop never slows the next scene")
	AM.shutdown()
	await get_tree().create_timer(0.1, true, false, true).timeout
	print("Battle feedback: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_recovery() -> void:
	var stop: HitStop = STOP.instantiate()
	add_child(stop)
	await _layout()
	Engine.time_scale = 1.25
	var started: int = Time.get_ticks_msec()
	stop.play()
	_check(stop.active and is_equal_approx(Engine.time_scale, 1.25 * stop.slowdown),
		"Hit-stop applies its slowdown relative to the existing game speed")
	stop.play()
	_check(is_equal_approx(Engine.time_scale, 1.25 * stop.slowdown),
		"Overlapping impacts restart one window without multiplying time scales")
	_check(await _wait_for(func() -> bool: return not stop.active, 0.3),
		"Hit-stop recovers on real time, not on its own slowed game clock")
	var elapsed: int = Time.get_ticks_msec() - started
	_check(elapsed >= 40 and elapsed < 250 and is_equal_approx(Engine.time_scale, 1.25),
		"The short recovery restores the exact prior speed (%d ms, scale %.3f)" % [elapsed, Engine.time_scale])
	stop.play()
	stop.cancel()
	_check(not stop.active and is_equal_approx(Engine.time_scale, 1.25), "Explicit cancellation restores time immediately")
	stop.play()
	get_tree().paused = true
	await get_tree().create_timer(0.12, true, false, true).timeout
	_check(not stop.active and is_equal_approx(Engine.time_scale, 1.25), "Recovery cannot get stuck when a pause dialog opens")
	get_tree().paused = false
	stop.play()
	stop.free()
	_check(is_equal_approx(Engine.time_scale, 1.25), "Freeing the component restores its captured time scale")
	Engine.time_scale = 1.0


func _test_health_and_statuses(arena: Node) -> void:
	_check(arena.player.health_display.visible and arena.player.health_display.position.y > 0,
		"Panda HP is visible below the panda, using the same heart and number component")
	for enemy: BattleFighter in arena.enemies:
		if not enemy.visible:
			continue
		var display: HealthDisplay = enemy.health_display
		_check(display.value_label.text == "20" and display.position.y > 0,
			"Each live enemy shows only remaining HP below its feet")
		_check(display.find_children("*", "ProgressBar", true, false).is_empty()
			and display.get_node("Content/Heart").texture == HEART,
			"Enemy HP is a generated heart and number, with no progress bar")
		_check_white_plate(display, "HP")
		_check(display.value_label.get_theme_font_size("font_size") >= 56 and display.size.x < 220,
			"The number is large and the backing is compact, rather than the former long bar")
		_check(not enemy.status_effects.visible, "No empty status backing remains above an unaffected enemy")
	var target: BattleFighter = arena.enemies[3]
	for health: int in [1, 23, 100]:
		target.show_health(health)
		await _layout()
		_check(target.health_display.value_label.text == str(health)
			and is_zero_approx(target.health_display.position.x + target.health_display.size.x * 0.5),
			"The heart/number card remains centered as its digit count changes: " + str(health))
	target.show_health(20)
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		await _layout()
		for enemy: BattleFighter in arena.enemies:
			if not enemy.visible:
				continue
			var rect: Rect2 = enemy.health_display.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, enemy.health_display.size)
			_check(get_viewport().get_visible_rect().encloses(rect), "HP stays on-screen at " + str(resolution))
		if resolution == Vector2i(960, 540):
			await _capture("00-enemy-hp-960x540")
	get_window().size = Vector2i(1280, 720)
	target.status_effects.clear()
	target.show_statuses(0, 2, 0, 0, 3, 4)
	await _layout()
	var visible_badges: int = 0
	for badge: StatusBadge in target.status_effects._badges:
		if badge.visible:
			visible_badges += 1
			_check(badge.get_class() == "Control" and badge.background.material == badge.duration_material,
				"Each status uses only its own radial circle, not the shared rectangular backing")
			_check(badge.background.size.is_equal_approx(Vector2(64, 64))
				and badge.find_children("*", "Label", true, false).is_empty(),
				"Buffs and debuffs share a square circular surface without visible counters or captions")
			var rect: Rect2 = badge.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, badge.size)
			_check(rect.end.y < target.get_global_transform_with_canvas().origin.y,
				"Active circular status icons stay above the enemy, separate from bottom HP")
	_check(target.status_effects.visible and visible_badges == 3, "Only active freeze/burn/poison badges appear, each on white")
	var status_rect: Rect2 = target.status_effects.statuses.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, target.status_effects.statuses.size)
	for enemy: BattleFighter in arena.enemies:
		var hp_rect: Rect2 = enemy.health_display.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, enemy.health_display.size)
		_check(not hp_rect.intersects(status_rect), "Lower-row statuses never overlap any enemy's HP backing")
	await _capture("01-enemy-hp-and-statuses")
	target.show_statuses()
	_check(not target.status_effects.visible, "Clearing the last status removes its backing too")


func _test_impacts(level: Node, arena: Node, controller: BattleLevel) -> void:
	var slot: int = controller.session.options.find(controller.session.entry)
	var target_slot: int = controller.session.target_slot()
	var target: BattleFighter = arena.enemies[target_slot]
	SB.answer_selected.emit(slot)
	_check(await _wait_for(func() -> bool: return arena.hit_stop.active), "A real correct answer triggers hit-stop at contact")
	_check(is_equal_approx(Engine.time_scale, 0.05)
		and float(target.visual.flash_material.get_shader_parameter("amount")) > 0.0,
		"Panda contact combines the short slowdown with a white flash on its target")
	_check(is_zero_approx(float(arena.player.visual.flash_material.get_shader_parameter("amount"))),
		"The attacker does not flash as if it had taken damage")
	_check(target.health_display.value_label.text == str(controller.session.enemy_health[target_slot]),
		"The remaining HP number updates at impact, not only at the next question")
	SB.answer_selected.emit(slot)
	_check(controller.session.turns == 1, "Extra input during hit-stop cannot resolve another turn")
	await _capture("02-panda-hit-white-flash")
	_check(await _wait_for(func() -> bool: return controller.session.state == Constants.BattleState.AWAITING_ANSWER),
		"The attack completes normally and unlocks the next question")
	_check(is_equal_approx(Engine.time_scale, 1.0)
		and is_zero_approx(float(target.visual.flash_material.get_shader_parameter("amount"))),
		"Normal speed and original artwork are restored after the hit")
	var wrong: int = (controller.session.options.find(controller.session.entry) + 1) % 3
	SB.answer_selected.emit(wrong)
	_check(await _wait_for(func() -> bool:
		return float(arena.player.visual.flash_material.get_shader_parameter("amount")) > 0.0),
		"A real enemy counterattack flashes the panda white")
	_check(not arena.hit_stop.active and is_equal_approx(Engine.time_scale, 1.0),
		"Enemy attacks never trigger the player's hit-stop")
	await _capture("03-counter-white-flash-without-hitstop")
	_check(await _wait_for(func() -> bool: return controller.session.state == Constants.BattleState.AWAITING_ANSWER),
		"The enemy counterattack completes without an added freeze")
	# A menu may open at the exact contact frame, then restart without leaking slow time.
	arena.hit_stop.play()
	level.open_pause()
	await get_tree().create_timer(0.12, true, false, true).timeout
	_check(get_tree().paused and is_equal_approx(Engine.time_scale, 1.0),
		"A real pause dialog does not prevent hit-stop recovery")
	level.dialog_manager.current_dialog.close_dialog({})
	_check(not get_tree().paused, "The existing dialog manager still owns pause and resume")


func _test_skill_feedback(arena: Node, session: BattleSession) -> void:
	var skill: SkillActivation = session._activate_skill(DR.skills["lightning"], 1, 0)
	arena._skill_impact(skill)
	_check(arena.hit_stop.active, "A direct damaging panda skill also gets one impact freeze")
	arena.hit_stop.cancel()
	var heal: SkillActivation = session._activate_skill(DR.skills["heal"], 1, 0)
	arena._skill_impact(heal)
	_check(not arena.hit_stop.active and is_equal_approx(Engine.time_scale, 1.0),
		"Healing and other non-damaging skills do not freeze the battle")
	var tick: BattleTurn = BattleTurn.new()
	tick.burn_damage.assign([1, 0, 0, 0, 0, 0])
	tick.after_burn_health = session.enemy_health.duplicate()
	tick.after_burn_turns.assign([2, 0, 0, 0, 0, 0])
	tick.action_poison_turns.assign([0, 0, 0, 0, 0, 0])
	arena._present_ailment_tick(tick, true)
	_check(not arena.hit_stop.active and is_equal_approx(Engine.time_scale, 1.0),
		"Periodic burn damage is not mistaken for a new panda strike")


func _check_white_plate(plate: Backplate, context: String) -> void:
	var style: StyleBoxFlat = plate.get_theme_stylebox("panel") as StyleBoxFlat
	_check(style != null and style.bg_color == Color.WHITE and style.shadow_size == 0,
		context + " uses the shared opaque white world backing without a shadow")


func _check_material_inheritance(node: Node) -> void:
	if node is CanvasItem:
		_check((node as CanvasItem).use_parent_material, "Every composed rig part inherits the same white-hit shader: " + node.name)
	for child: Node in node.get_children():
		_check_material_inheritance(child)


func _layout() -> void:
	for frame: int in 3:
		await get_tree().process_frame


func _wait_for(predicate: Callable, seconds: float = 3.0) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return predicate.call()


func _capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	# Match the catalog runner: macOS may stop presenting an occluded test window.
	RenderingServer.force_draw(false)
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK,
		"Capture " + label)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
