extends Node

# --- Constants ---

const LEVEL: PackedScene = preload("res://levels/battle/battle_level.tscn")
const BOSS: int = Constants.BOSS_SLOT

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _output: String = ""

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
	_test_content_and_logic()
	await _test_presentation()
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Forest boss: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _config() -> BattleData:
	return DR.level_by_id("forest_boss").create_encounter()


func _session() -> BattleSession:
	var session: BattleSession = BattleSession.new()
	session.start(_config(), 1, 42, [DR.skills["fireball"], DR.skills["heal"], DR.skills["meteor"]], DR.player_template.skill_slots)
	session.finish_boss_entry()
	return session


func _test_content_and_logic() -> void:
	var config: BattleData = _config()
	_check(config.validate().is_empty() and config.boss_phases.size() == 3 and config.waves == null,
		"Forest boss uses three authored phases instead of nine ordinary packs")
	_check(config.victory_target() == 3 and config.enemy_goal() == 12, "Three phases contain one boss each and two/three/four helpers")
	for index: int in 3:
		var phase: BossPhaseData = config.boss_phases[index]
		_check(phase.helpers.size() == index + 2 and phase.boss.id == "forest_boss", "Every phase has helpers and the same codex identity")
		_check(phase.boss.texture.resource_path.ends_with(".png") and phase.boss.defeated_texture.resource_path.ends_with(".png")
			and phase.boss.texture != phase.boss.defeated_texture, "Each phase has distinct generated standing and weakened PNGs")
		_check(phase.attack_particle in [BattleParticleArt.HEAL_LEAF, BattleParticleArt.THORN]
			and phase.poison_particle == BattleParticleArt.HEAL_LEAF,
			"Every form attacks with nature artwork and uses leaves when applying poison")
		if index > 0:
			_check(phase.boss.attack > config.boss_phases[index - 1].boss.attack
				and phase.boss.max_health > config.boss_phases[index - 1].boss.max_health, "Authored forms grow stronger")
	var session: BattleSession = _session()
	_check(session.alive_count() == 3 and session.enemy_health[5] == 0 and session.target_slot() == 0,
		"The two-slot visual boss is one living actor, not two damage targets")
	var turn: BattleTurn = session.answer((session.options.find(session.entry) + 1) % 3)
	_check(turn.target_slot == 0 and turn.counter_slot == BOSS and turn.player_damage == config.boss_phases[0].boss.attack,
		"A mistake triggers one boss attack even while helpers stand in front")
	session.finish_turn()
	session = _session()
	session.enemy_health[BOSS] = 1
	session.charges[2] = session.slot_rules[2].threshold
	var previous: Array[int] = session.enemy_health.duplicate()
	turn = session.use_skill(2)
	var activation: SkillActivation = turn.skills[0]
	_check(activation.enemy_damage[BOSS] == 1 and session.enemy_health[BOSS] == 0
		and session.enemy_health[0] < previous[0] and session.enemy_health[1] < previous[1],
		"A real area skill reaches the boss once and also damages its guards")
	session.finish_turn()
	_check(session.state == Constants.BattleState.AWAITING_ANSWER and session.pack_index == 0 and session.reward == null,
		"Downing the boss alone cannot transform it or grant victory")
	turn = session.answer((session.options.find(session.entry) + 1) % 3)
	_check(turn.counter_slot == session.target_slot() and turn.counter_slot != BOSS,
		"A weakened boss cannot retaliate; one remaining helper can")
	session.finish_turn()
	session = _session()
	var turns: int = 0
	while not session.is_finished() and turns < 200:
		if session.state == Constants.BattleState.BOSS_TRANSITION:
			var old_health: int = session.player_health
			var old_charges: Array[int] = session.charges.duplicate()
			var old_combo: int = session.combo
			_check(session.answer(0) == null and session.use_skill(0) == null and session.reward == null,
				"Transformation rejects input and cannot award an intermediate victory")
			_check(session.advance_boss_phase(), "The presentation acknowledgement advances exactly one phase")
			_check(not session.advance_boss_phase(), "Duplicate transformation completion is rejected")
			_check(session.player_health == old_health and session.charges == old_charges and session.combo == old_combo,
				"New forms preserve panda health, card charges and combo")
			session.finish_boss_entry()
		else:
			turn = session.answer(session.options.find(session.entry))
			session.finish_turn()
		turns += 1
	_check(session.state == Constants.BattleState.VICTORY and session.packs_completed == 3 and session.reward.stars == 3,
		"All three real forms and helper groups can be beaten with normal answers")
	_check(session.kill_coins_earned == 10 * config.coins_per_enemy,
		"Nine helpers and the final boss pay bounties, not three duplicate boss kills")
	_check(config.boss_phases[0].boss.max_health == 14 and config.boss_phases[2].boss.max_health == 22,
		"Completing a boss never mutates the shared phase resources")
	# A skill ending the stage must retain the current question through transformation.
	session = _session()
	session.enemy_health.fill(0)
	session.enemy_health[BOSS] = 1
	session.charges[0] = session.slot_rules[0].threshold
	var entry: LearningEntry = session.entry
	var options: Array[LearningEntry] = session.options.duplicate()
	session.use_skill(0)
	session.finish_turn()
	session.advance_boss_phase()
	session.finish_boss_entry()
	_check(session.entry == entry and session.options == options and session.turns == 0,
		"A manual cast finishing a phase does not answer or shuffle the question")
	# Later forms use the shared status resolver, still one retaliation per mistake.
	for phase_index: int in [1, 2]:
		session = _session()
		session.pack_index = phase_index
		session._spawn_pack()
		turn = session.answer((session.options.find(session.entry) + 1) % 3)
		_check(turn.counter_slot == BOSS and turn.player_damage == phase_index + 1
			and session.player_poison_turns == phase_index + 1, "Later forms have stronger poisoning counterattacks")
		session = _session()
		session._activate_skill(DR.skills["ice"], 2, 0)
		turn = session.answer((session.options.find(session.entry) + 1) % 3)
		_check(turn.counter_frozen and turn.player_damage == 0, "Existing freeze also stops the boss behind its guards")


func _test_presentation() -> void:
	var level: BattleLevel = LEVEL.instantiate()
	level.use_campaign_selection = false
	level.use_profile_skills = true
	level.use_profile_equipment = false
	level.record_rewards = false
	level.battle = _config()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	get_window().size = Vector2i(1280, 720)
	var arena: Node = level.get_node("Arena")
	var boss: BattleFighter = arena.enemies[BOSS]
	_check(level.session.state == Constants.BattleState.BOSS_SUMMONING and level.session.answer(0) == null,
		"Opening summon locks actions until the creatures have appeared")
	_check(await _wait_for(func() -> bool: return _has_burst(arena.combat_effect, BattleParticleArt.HEAL_LEAF)),
		"Helpers appear in a burst of leaves, not poison smoke or impact stars")
	await _capture("00-nature-summon")
	_check(await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER), "Opening summon completes")
	_check(not arena.boss_body.visible and boss.visible and boss.home_position == Vector2(1600, 890)
		and not arena.enemies[5].visible, "One large fighter occupies the right column, without a legacy background body")
	_check(level.ui.battle_progress.total == 3 and level.ui.battle_progress.choices_after.is_empty(), "HUD shows three boss stages without ordinary pack decisions")
	await _capture("01-phase-one")
	var standing_art: Sprite2D = boss.visual.get_child(0).get_node("Artwork")
	var silhouette: Rect2i = standing_art.texture.get_image().get_used_rect()
	_check(standing_art.scale.is_equal_approx(Vector2(0.92, 0.92)) and boss.scale == Vector2.ONE
		and silhouette.size.y * standing_art.scale.y > 520.0,
		"Raising the boss preserves its enlarged two-row size without rescaling the rig or fighter")
	# Actually knock down the boss with an area card while its guards survive.
	level.start(_config(), [DR.skills["fireball"], DR.skills["heal"], DR.skills["meteor"]], DR.player_template.skill_slots)
	await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER)
	level.session.enemy_health[BOSS] = 1
	level.session.charges[2] = level.session.slot_rules[2].threshold
	SB.skill_use_requested.emit(2)
	await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER)
	var artwork: Sprite2D = boss.visual.get_child(0).get_node("Artwork")
	_check(boss.visible and artwork.texture == level.session.enemy_data(BOSS).defeated_texture
		and boss.visual.modulate.a > 0.95 and level.session.alive_count() > 0,
		"A defeated form remains fully visible in its actual generated weakened pose while guards survive")
	await _capture("02-weakened-with-helpers")
	# Finish the helpers using actual answer actions, not a premature phase signal.
	while level.session.state == Constants.BattleState.AWAITING_ANSWER:
		SB.answer_selected.emit(level.session.options.find(level.session.entry))
		await _wait_for(func() -> bool: return level.session.state != Constants.BattleState.RESOLVING)
	_check(level.session.state == Constants.BattleState.BOSS_TRANSITION and boss.visible, "The final guard starts a transition only after its hit presentation")
	SB.boss_phase_presented.emit(level.session.battle_id, 0, Constants.BattleState.BOSS_SUMMONING)
	_check(level.session.state == Constants.BattleState.BOSS_TRANSITION and level.session.pack_index == 0,
		"A late opening-summon acknowledgement cannot skip the transformation in the same phase")
	await get_tree().create_timer(0.65).timeout
	await _capture("03-transformation-aura")
	level.open_pause()
	var elapsed: float = arena.boss_phase_effect._elapsed
	await get_tree().create_timer(0.15, true, false, true).timeout
	_check(arena.boss_phase_effect._elapsed == elapsed and level.session.pack_index == 0, "Managed pause freezes the aura and phase sequence")
	level.dialog_manager.close_dialog()
	_check(await _wait_for(func() -> bool: return level.session.pack_index == 1 and level.session.state == Constants.BattleState.AWAITING_ANSWER), "Second form rises and summons three helpers")
	await _capture("04-phase-two")
	var stage: int = level.session.pack_index
	SB.boss_phase_presented.emit(level.session.battle_id, stage - 1, Constants.BattleState.BOSS_TRANSITION)
	_check(level.session.pack_index == stage, "Old phase callbacks cannot skip a live stage")
	# Record the later form's real counterattack, then play through to victory.
	SB.answer_selected.emit((level.session.options.find(level.session.entry) + 1) % 3)
	_check(await _wait_for(func() -> bool: return arena.boss_phase_effect.visible and arena.boss_phase_effect._attacking),
		"The actual counterattack starts the nature projectile effect")
	_check(arena.boss_phase_effect._particle == BattleParticleArt.HEAL_LEAF, "The second form launches leaves instead of poison bubbles")
	await get_tree().create_timer(0.08).timeout
	await _capture("05-phase-two-attack")
	_check(await _wait_for(func() -> bool: return _has_burst(arena.combat_effect, BattleParticleArt.HEAL_LEAF)),
		"The boss's contact hit also bursts into nature particles")
	_check(arena.player.ailment_effect._poisoned and arena.player.ailment_effect._poison_particle == BattleParticleArt.HEAL_LEAF
		and arena.player.ailment_effect._poison_ambient == BattleParticleArt.HEAL_LEAF,
		"The treant briefly applies poison with leaves, not bubbles or toxic clouds")
	await _capture("05b-nature-poison-application")
	await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER)
	_check(await _wait_for(func() -> bool: return not arena.player.ailment_effect.visible)
		and level.session.player_poison_turns > 0 and not arena.player.status_effects._timed_badges.is_empty(),
		"The nature application ends; poison remains represented by its debuff badge")
	var poisoned_health: int = level.session.player_health
	var replayed: Array[bool] = [false]
	SB.answer_selected.emit(level.session.options.find(level.session.entry))
	_check(await _wait_for(func() -> bool:
		replayed[0] = replayed[0] or arena.player.ailment_effect._poisoned \
			or _has_burst(arena.combat_effect, BattleParticleArt.HEAL_LEAF)
		return level.session.state == Constants.BattleState.AWAITING_ANSWER),
		"The next answer finishes with the treant's ordinary periodic poison damage")
	_check(not replayed[0] and level.session.player_health < poisoned_health,
		"Nature poison still damages the player without repeating leaf particles")
	# Restart a fresh perfect run to review phase three and final defeat safely.
	level.start(_config(), StateFixture.default_skills(), DR.player_template.skill_slots)
	var captured_three: bool = false
	var safety: int = 0
	while not level.session.is_finished() and safety < 100:
		await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER or level.session.is_finished())
		if level.session.is_finished():
			break
		if level.session.pack_index == 2 and not captured_three:
			await _capture("06-phase-three")
			captured_three = true
		SB.answer_selected.emit(level.session.options.find(level.session.entry))
		await _wait_for(func() -> bool: return level.session.state != Constants.BattleState.RESOLVING)
		safety += 1
	_check(captured_three and level.session.state == Constants.BattleState.VICTORY and boss.visible,
		"The third helper group and boss can be defeated through the real animated battle")
	level.dialog_manager.close_dialog()
	await _capture("07-final-defeat")
	# Restart and destroy during transformation: no stale completion may survive.
	level.start(_config())
	await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER)
	level.session.enemy_health.fill(0)
	level.session.enemy_health[BOSS] = 1
	SB.answer_selected.emit(level.session.options.find(level.session.entry))
	await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.BOSS_TRANSITION)
	var old_id: int = level.session.battle_id
	SB.restart_requested.emit()
	SB.boss_phase_presented.emit(old_id, 0, Constants.BattleState.BOSS_TRANSITION)
	_check(level.session.pack_index == 0 and level.session.battle_id != old_id, "Restart invalidates the previous transformation")
	await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER)
	_check(not arena.boss_phase_effect.visible and level.session.pack_index == 0, "Restart leaves no old aura or pending phase advance")
	level.start(DR.level_by_id("meadow").create_encounter())
	_check(arena.player.ailment_effect._poison_particle == BattleParticleArt.POISON_BUBBLE
		and arena.player.ailment_effect._poison_ambient == BattleParticleArt.TOXIC_PUFF,
		"Starting an ordinary battle restores its original poison art; the nature override never leaks")
	level.queue_free()
	await get_tree().process_frame
	_check(not get_tree().paused and is_equal_approx(Engine.time_scale, 1.0), "Removing the boss restores pause/time and frees visual sequences")


func _wait_for(predicate: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + 6000
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return predicate.call()


func _has_burst(effect: CombatEffect, texture: Texture2D) -> bool:
	for burst: Dictionary in effect._bursts:
		if burst.texture == texture:
			return true
	return false


func _capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	await get_tree().process_frame
	RenderingServer.force_draw(false)
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK, "Capture " + label)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
