extends Node

# --- Constants ---

const LEVEL: PackedScene = preload("res://levels/battle/battle_level.tscn")
const CARD: PackedScene = preload("res://components/ui/battle_skill_card.tscn")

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
	_test_charging()
	_test_slot_layouts()
	_test_manual_effects()
	_test_pack_completion()
	await _test_charge_overlay()
	await _test_ui()
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Active skills: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _config() -> BattleData:
	var config: BattleData = DR.campaign.zones[0].levels[0].create_encounter()
	config.waves = null
	config.defeat_target = 0
	config.replenish_enemies = false
	config.hit_damage = 1
	config.enemies = []
	for source: CombatantData in DR.campaign.zones[0].levels[0].encounter.enemies:
		var enemy: CombatantData = source.duplicate()
		enemy.max_health = 50
		enemy.attack = 1
		enemy.defense = 0
		enemy.skills = [DR.skills["basic_attack"]]
		config.enemies.append(enemy)
	return config


func _session() -> BattleSession:
	var session: BattleSession = BattleSession.new()
	session.start(_config(), 1, 42, StateFixture.default_skills(), DR.player_template.skill_slots)
	return session


func _answer(session: BattleSession, correct: bool = true, count: int = 1) -> void:
	for index: int in count:
		var slot: int = session.options.find(session.entry)
		session.answer(slot if correct else (slot + 1) % 3)
		session.finish_turn()


func _test_charging() -> void:
	var session: BattleSession = _session()
	_check(session.charges == [0, 0, 0], "Every new battle starts with three empty cards")
	_check(session.use_skill(-1) == null and session.use_skill(3) == null and session.use_skill(0) == null,
		"Invalid and uncharged casts are rejected without changing state")
	_answer(session, true, 4)
	_check(session.charges == [4, 0, 4] and session.skills_triggered == 0 and session.enemy_burn_turns == [0, 0, 0, 0, 0, 0],
		"Four correct answers only charge the attack; there is no automatic cast")
	_answer(session, false)
	_check(session.charges == [4, 1, 0], "Mistakes preserve a ready attack but reset an unfinished ultimate")
	_answer(session, true, 12)
	_check(session.charges == [4, 1, 5] and session.skills_triggered == 0,
		"Held cards cap at one use and never auto-fire or accumulate extra copies")
	_answer(session, false)
	_check(session.charges == [4, 2, 5], "An earned ultimate survives a mistake")
	_answer(session, false)
	_check(session.charges == [4, 3, 5] and session.player_health == 2, "Support becomes ready after surviving the third error")
	var prompt: LearningEntry = session.entry
	var options: Array[LearningEntry] = session.options.duplicate()
	var turns: int = session.turns
	var combo: int = session.combo
	var action: BattleTurn = session.use_skill(1)
	_check(action != null and action.is_skill_action and action.skills[0].healing == 2 and session.player_health == 4,
		"The stored support is applied only by an explicit request")
	_check(session.charges == [4, 0, 5] and session.turns == turns and session.combo == combo,
		"Using support consumes only its own card, not an answer or streak")
	_check(session.answer(0) == null and session.use_skill(0) == null,
		"Answers and other casts are locked until the current animation finishes")
	session.finish_turn()
	_check(session.entry == prompt and session.options == options, "Manual actions preserve the exact current question and option order")
	_check(session.use_skill(0) != null, "A different stored card can be used after presentation")
	session.finish_turn()
	_check(session.charges == [0, 0, 5] and session.skills_triggered == 2, "Only actually applied cards count toward skill statistics")
	session.start(session.config, 2, 42, session.skills, session.slot_rules)
	_check(session.charges == [0, 0, 0] and session.action_id == 0 and session.turns == 0, "Restart clears cards and action sequence")
	session.charges[1] = 3
	_check(session.use_skill(1) == null and session.charges[1] == 3, "A full-health panda cannot waste a pure healing card")
	session.player_health = 1
	session.charges[1] = 2
	_answer(session, false)
	_check(session.state == Constants.BattleState.DEFEAT and session.use_skill(1) == null,
		"A lethal error is not secretly rescued by a newly charged support card")


func _test_slot_layouts() -> void:
	var session: BattleSession = BattleSession.new()
	session.start(_config(), 1, 42)
	_answer(session)
	_answer(session, false)
	_check(session.turns == 2 and session.charges.is_empty(), "A battle without charged slots safely accepts correct and wrong answers")
	var extra: SkillSlotData = DR.player_template.skill_slot("attack").duplicate()
	extra.id = "extra_attack"
	var rules: Array[SkillSlotData] = [DR.player_template.skill_slot("ultimate"),
		DR.player_template.skill_slot("attack"), DR.player_template.skill_slot("support"), extra]
	var skills: Array[SkillData] = [DR.skills["meteor"], DR.skills["fireball"], DR.skills["heal"], null]
	session.start(_config(), 2, 42, skills, rules)
	_answer(session, true, 2)
	_check(session.charges == [2, 2, 0, 0], "Charge routing follows each slot's rule, not the slot's array position")
	_answer(session, false)
	_check(session.charges == [0, 2, 1, 0] and not session.is_skill_ready(3)
		and session.use_skill(3) == null, "A mistake resets only unfinished ultimates; an empty assignment remains inactive")
	_answer(session, true, 5)
	_answer(session, false)
	_check(session.charges == [5, 4, 2, 0], "Reordered slots retain ready cards and the existing charge thresholds")


func _test_manual_effects() -> void:
	for skill: SkillData in DR.loadout_skills():
		var session: BattleSession = _session()
		var slot: int = skill.slot.kind
		session.skills[slot] = skill
		session.charges[slot] = session.slot_rules[slot].threshold
		session.player_health = 3
		for effect: SkillEffectData in skill.effects:
			if effect.target == SkillEffectData.Target.PET:
				session._player.pet = BattlePetState.new()
				session._player.pet.summon(preload("res://game_data/pet/forest/grove.tres"), 1)
		var prompt: LearningEntry = session.entry
		var action: BattleTurn = session.use_skill(slot)
		_check(action != null and action.skills.size() == 1 and action.skills[0].skill == skill,
			"Each equipped skill supports explicit activation: " + skill.id)
		_check(session.turns == 0 and session.correct_answers == 0 and session.combo == 0,
			"Applying a card does not fabricate quiz progress: " + skill.id)
		session.finish_turn()
		_check(session.entry == prompt and session.state == Constants.BattleState.AWAITING_ANSWER,
			"Each skill returns to the same unanswered question: " + skill.id)
		if skill.has_effect(SkillEffectData.Kind.HINT):
			_check(session.hint_visible and session.hint_charges == 1, "Good Advice reveals the current question and stores one more hint")
			_answer(session)
			_check(session.hint_visible and session.hint_charges == 0, "The second hint is consumed by the next question, not a card click")
			_answer(session)
			_check(not session.hint_visible, "Good Advice still lasts exactly two questions")
	var session: BattleSession = _session()
	session.charges.assign([4, 3, 5])
	session.player_health = 3
	session.use_skill(0)
	session.finish_turn()
	var durations: Array[int] = session.enemy_burn_turns.duplicate()
	var health: Array[int] = session.enemy_health.duplicate()
	session.use_skill(1)
	session.finish_turn()
	_check(session.enemy_burn_turns == durations and session.enemy_health == health,
		"Using another card does not tick existing periodic damage")
	_answer(session)
	_check(session.enemy_burn_turns[0] == durations[0] - 1, "The next actual answer ticks the fireball once")


func _test_pack_completion() -> void:
	var session: BattleSession = _session()
	var config: BattleData = DR.campaign.zones[0].levels[0].create_encounter()
	session.start(config, 1, 42, StateFixture.default_skills(), DR.player_template.skill_slots)
	session.charges.assign([4, 0, 5])
	session.enemy_health[0] = 1
	var question: LearningEntry = session.entry
	var action: BattleTurn = session.use_skill(0)
	_check(action.defeated_slots == [0] and session.kill_coins_earned == config.coins_per_enemy,
		"A manual skill kill awards the ordinary bounty exactly once")
	session.finish_turn()
	_check(session.packs_completed == 1 and session.charges[2] == 5 and session.entry == question,
		"A skill-cleared pack advances normally and preserves the question and saved ultimate")
	session.packs_completed = config.waves.sizes.size() - 1
	session.charges[2] = 5
	for index: int in session.enemy_health.size():
		session.enemy_health[index] = 1 if index < 3 else 0
	session.use_skill(2)
	session.finish_turn()
	_check(session.state == Constants.BattleState.VICTORY and session.reward != null and session.turns == 0,
		"A manually cast ultimate can end the final pack without inventing answers")


func _test_ui() -> void:
	var original_state: Dictionary = PD.serialize()
	PD.restore({})
	PD.player.money = 1000
	PD.campaign.owned_item_ids.append_array(["sword", "bottle"])
	PD.player.equipment_slot("hand").item_id = "sword"
	PD.campaign.owned_skill_ids.append("lightning")
	StateFixture.refresh_live()
	var level: Node = LEVEL.instantiate()
	level.use_campaign_selection = false
	level.use_profile_skills = false
	level.use_profile_equipment = false
	level.record_rewards = false
	level.battle = _config()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var controller: BattleLevel = level
	controller.start(level.battle, StateFixture.default_skills(), DR.player_template.skill_slots)
	var saved_player: Dictionary = PD.serialize()
	var cached_stat: StatData = PD.player.stats.values[0]
	SB.item_equip_requested.emit("bottle", "hand")
	SB.item_unequip_requested.emit("hand")
	SB.item_purchase_requested.emit("farmer_hat", "head")
	SB.skill_equip_requested.emit("", "weakening_strike")
	SB.skill_equip_requested.emit("attack", "lightning")
	SB.skill_purchase_requested.emit("shield", "support")
	_check(PD.serialize() == saved_player and PD.player.stats.values[0] == cached_stat,
		"Battle rejects equipment, ordinary-attack and skill changes without updating persistent stats")
	PD.restore(original_state)
	StateFixture.refresh_live()
	var hud: BattleUI = level.ui
	var hand: BattleSkillHand = hud.skill_hand
	await _layout()
	_check(not hud.panda_status.show_combat_stats and not hud.panda_status.stats_panel.visible,
		"Battle header contains only the wallet, without panda combat stats")
	var arena: Node = level.get_node("Arena")
	_check(arena.player.health_display.visible and arena.player.health_display.position.y > 0,
		"Panda health is rendered below the panda")
	_check(hand.get_global_rect().position.x < 200.0 and hand.get_global_rect().end.x < 700.0,
		"The skill fan is in the lower-left corner beneath the panda")
	_check(is_equal_approx(hand.offset_top, -244.0), "The fan sits slightly lower, at the bottom screen edge")
	for index: int in arena.enemies.size():
		_check(arena.enemies[index].home_position == Vector2(950 + floori(index / 2.0) * 350, 642 + (index % 2) * 290),
			"Monster slots fill each vertical column top-to-bottom, then the next column: " + str(index))
	for index: int in hand.cards.size():
		var card: BattleSkillCard = hand.cards[index]
		_check(card.slot == index and card.skill_icon.texture == controller.session.skills[index].icon_texture,
			"Visual reordering preserves each card's actual skill slot and icon: " + str(index))
		_check(card.disabled and is_zero_approx(float(card.card_material.get_shader_parameter("progress"))),
			"An empty card starts covered by its translucent curtain: " + str(index))
		_check(card.get_node("Artwork").get_child_count() == 3 and card.tooltip_text.is_empty(),
			"A battle card contains only generated backing, icon and one overlay, with no details or tooltip")
		_check(card.find_children("*", "Label", true, false).is_empty() and card.get_node_or_null("Artwork/Countdown") == null,
			"The countdown node is removed, not hidden; no visible digits or text remain")
		_check(card.charge_overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and card.charge_overlay.texture == card.frame.texture and card.charge_overlay.get_index() > card.skill_icon.get_index(),
			"One non-interactive PNG-masked curtain is drawn over both the icon and the card")
	_check(hand.cards[0].rotation < 0.0 and hand.cards[1].rotation > 0.0 and hand.cards[2].rotation == 0.0,
		"Three small cards rest as a fan with support last")
	_check(hand.cards[0].position.x < hand.cards[2].position.x and hand.cards[2].position.x < hand.cards[1].position.x
		and hand.cards[0].z_index < hand.cards[2].z_index and hand.cards[2].z_index < hand.cards[1].z_index,
		"Cards and their resting layers follow Skill, Ultimate, Support from left to right")
	_check(hand.cards[0].card_material != hand.cards[1].card_material
		and hand.cards[1].card_material != hand.cards[2].card_material,
		"Each card owns its curtain material, so charging cannot change a neighbor")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		await _layout()
		_check(hud.battle_progress.get_global_rect().end.y < hud.question_panel.get_global_rect().position.y,
			"Progress is above the question at " + str(resolution))
		_check(is_equal_approx(hud.battle_progress.size.y, 64.0)
			and not hud.battle_progress.get_global_rect().intersects(hud.panda_status.get_global_rect()),
			"Progress regains its original top-strip height without overlapping the wallet")
		for card: BattleSkillCard in hand.cards:
			var rect: Rect2 = card.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, card.size)
			var viewport: Rect2 = get_viewport().get_visible_rect()
			# Only the blank lower rim may tuck past the screen edge, never the live content.
			_check(viewport.grow_individual(0, 0, 0, 16).encloses(rect), "Only the bottom card rim may extend past the screen at " + str(resolution))
			_check(viewport.encloses(card.skill_icon.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, card.skill_icon.size)),
				"The full skill icon remains on-screen without reserving space for a number at " + str(resolution))
			_check(card.charge_overlay.get_global_rect() == card.frame.get_global_rect(),
				"The charge curtain follows the complete card at " + str(resolution))
		await _capture("00-empty-" + str(resolution.x))
	get_window().size = Vector2i(1280, 720)
	await _test_long_questions(hud, arena)
	SB.question_changed.emit(controller.session)
	await _layout()
	SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
	_check(await _wait_for(func() -> bool: return controller.session.state == Constants.BattleState.AWAITING_ANSWER),
		"A normal answer completes before card input")
	_check(is_equal_approx(float(hand.cards[0].card_material.get_shader_parameter("progress")), 0.25)
		and is_equal_approx(float(hand.cards[2].card_material.get_shader_parameter("progress")), 0.2)
		and controller.session.skills_triggered == 0, "A real answer fills each curtain by its own threshold without numbers or automatic casting")
	await _capture("03-one-correct-answer")
	SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
	_check(await _wait_for(func() -> bool: return controller.session.state == Constants.BattleState.AWAITING_ANSWER),
		"The next actual answer advances the visible curtain")
	_check(is_equal_approx(float(hand.cards[0].card_material.get_shader_parameter("progress")), 0.5)
		and is_equal_approx(float(hand.cards[2].card_material.get_shader_parameter("progress")), 0.4),
		"Half the skill card and two-fifths of the ultimate are uncovered after two real correct answers")
	await _capture("04-two-correct-answers")
	SB.answer_selected.emit((controller.session.options.find(controller.session.entry) + 1) % controller.session.options.size())
	_check(await _wait_for(func() -> bool: return controller.session.state == Constants.BattleState.AWAITING_ANSWER),
		"A real mistake resolves before checking support and ultimate fill")
	_check(is_equal_approx(float(hand.cards[0].card_material.get_shader_parameter("progress")), 0.5)
		and is_equal_approx(float(hand.cards[1].card_material.get_shader_parameter("progress")), 1.0 / 3.0)
		and is_zero_approx(float(hand.cards[2].card_material.get_shader_parameter("progress"))),
		"A mistake preserves accumulated skill fill, fills support and closes the unfinished ultimate curtain")
	await _capture("05-mistake-support-charge")
	controller.session.charges.assign([4, 0, 0])
	SB.battle_changed.emit(controller.session)
	var curtain_settled: Callable = func() -> bool:
		return is_equal_approx(float(hand.cards[0].card_material.get_shader_parameter("progress")), 1.0) \
			and is_zero_approx(float(hand.cards[1].card_material.get_shader_parameter("progress")))
	_check(await _wait_for(curtain_settled),
		"One ready card has no curtain while its uncharged neighbors remain covered")
	controller.session.charges.assign([4, 3, 5])
	controller.session.player_health = 3
	SB.battle_changed.emit(controller.session)
	await _layout()
	var card: BattleSkillCard = hand.cards[0]
	var point: Vector2 = card.get_global_transform_with_canvas() * (card.size * 0.5)
	_move_pointer(point)
	await get_tree().create_timer(0.25).timeout
	_check(card.raised and card.artwork.position.y < -20.0 and card.z_index > hand.cards[1].z_index,
		"Real pointer hover lifts the card forward above its neighbors")
	_check(not card.disabled and is_equal_approx(float(card.card_material.get_shader_parameter("progress")), 1.0)
		and card.find_children("*", "Label", true, false).is_empty(),
		"A charged card is fully uncovered and clickable, without digits or extra text")
	await _capture("01-ready-hover")
	var turns: int = controller.session.turns
	var prompt: String = hud.prompt_label.text
	_press(point)
	_check(controller.session.state == Constants.BattleState.RESOLVING and controller.session.skills_triggered == 1,
		"A real pointer click applies the raised card")
	var action_id: int = controller.session.action_id
	SB.skill_use_requested.emit(0)
	SB.answer_selected.emit(0)
	SB.turn_presented.emit(controller.session.battle_id, action_id - 1)
	_check(controller.session.action_id == action_id and controller.session.state == Constants.BattleState.RESOLVING,
		"Double clicks, answers and stale completions cannot interrupt a card animation")
	_check(await _wait_for(func() -> bool: return controller.session.state == Constants.BattleState.AWAITING_ANSWER),
		"Manual skill presentation completes through the normal battle pipeline")
	_check(controller.session.turns == turns and hud.prompt_label.text == prompt
		and is_zero_approx(float(card.card_material.get_shader_parameter("progress"))),
		"After casting, the curtain fully closes and the current question stays unchanged")
	await _capture("06-after-cast")
	level.open_pause()
	SB.skill_use_requested.emit(2)
	_check(controller.session.action_id == action_id and controller.session.charges[2] == 5,
		"Pause rejects skill requests without spending stored cards")
	level.dialog_manager.current_dialog.close_dialog({})
	SB.skill_use_requested.emit(2)
	var old_id: int = controller.session.battle_id
	var old_action: int = controller.session.action_id
	SB.restart_requested.emit()
	SB.turn_presented.emit(old_id, old_action)
	_check(controller.session.charges == [0, 0, 0] and controller.session.action_id == 0,
		"Restart during a card animation clears the hand and rejects the old completion")
	_move_pointer(Vector2(10, 300))
	await get_tree().create_timer(0.2).timeout
	_check(not card.raised and card.artwork.position.is_equal_approx(Vector2.ZERO), "Leaving the card returns it to the resting fan")
	level.queue_free()
	await get_tree().process_frame
	_check(is_equal_approx(Engine.time_scale, 1.0), "Scene cleanup restores normal time after card VFX")


func _test_charge_overlay() -> void:
	var card: BattleSkillCard = CARD.instantiate()
	get_tree().root.add_child(card)
	var skill: SkillData = StateFixture.default_skills()[0]
	var rule: SkillSlotData = DR.player_template.skill_slots[0]
	card.configure(skill, rule, 0, false)
	await _layout()
	var icon_rect: Rect2 = card.skill_icon.get_rect()
	for charge: int in range(rule.threshold + 1):
		card.configure(skill, rule, charge, charge == rule.threshold)
		# Step the real tween deterministically; headless frames may run faster than wall time.
		card._charge_motion.pause()
		card._charge_motion.custom_step(0.2)
		_check(is_equal_approx(float(card.card_material.get_shader_parameter("progress")), float(charge) / rule.threshold),
			"The curtain represents every exact charge step, including empty and ready")
		_check(card.skill_icon.get_rect() == icon_rect and card.charge_overlay.get_rect() == card.frame.get_rect(),
			"The icon never resizes and the curtain never drifts as charge changes")
		_check(card.disabled == (charge < rule.threshold) and card.find_children("*", "Label", true, false).is_empty(),
			"Only a fully charged card is usable, without any numeric UI")
	card.lock(0)
	card._charge_motion.pause()
	card._charge_motion.custom_step(0.2)
	_check(card.disabled and is_zero_approx(float(card.card_material.get_shader_parameter("progress"))),
		"Spending a card closes its curtain even while answer input is locked")
	card.configure(skill, rule, rule.threshold, false)
	card._charge_motion.pause()
	card._charge_motion.custom_step(0.2)
	_check(card.disabled and card.ready_to_use and is_equal_approx(float(card.card_material.get_shader_parameter("progress")), 1.0),
		"A stored charge remains fully visible even when the current action cannot be used")
	for charge: int in [-10, 100]:
		card.lock(charge)
		card._charge_motion.pause()
		card._charge_motion.custom_step(0.2)
		_check(is_equal_approx(float(card.card_material.get_shader_parameter("progress")), 0.0 if charge < 0 else 1.0),
			"Curtain progress is safely clamped to the artwork bounds")
	card.queue_free()
	await _layout()


func _test_long_questions(hud: BattleUI, arena: Node) -> void:
	var samples: Array[LearningEntry] = [null, null, null]
	var entries: Array[LearningEntry] = []
	for lesson: CampaignLevelData in DR.campaign.all_levels():
		for tier: int in 3:
			for entry: LearningEntry in lesson.deck.difficulty(tier).question_entries():
				entries.append(entry)
				var bucket: int = 2 if entry.prompt.length() > 30 else (1 if entry.prompt.length() > 16 else 0)
				if samples[bucket] == null or samples[bucket].prompt.length() < entry.prompt.length():
					samples[bucket] = entry
	entries.sort_custom(func(a: LearningEntry, b: LearningEntry) -> bool: return a.answer.length() > b.answer.length())
	var preview: BattleSession = _session()
	preview.options.assign(entries.slice(0, 3))
	for index: int in samples.size():
		preview.entry = samples[index]
		SB.question_changed.emit(preview)
		await _layout()
		var question: Rect2 = hud.question_panel.get_global_rect()
		var answers: Rect2 = hud.answers.get_global_rect()
		_check(is_equal_approx(question.size.x, 1080.0)
			and is_equal_approx(question.get_center().x, get_viewport().get_visible_rect().get_center().x),
			"The compact question block stays centered even with the longest course text")
		_check(hud.prompt_label.get_line_count() * hud.prompt_label.get_line_height() <= hud.prompt_label.size.y + 1.0,
			"The longest question in each font-size tier is fully readable")
		for enemy: BattleFighter in arena.enemies:
			var overhead: Vector2 = enemy.overhead.get_global_transform_with_canvas().origin
			_check(answers.end.y < overhead.y, "Long questions and answers remain above the monsters and their status row")
		await _capture("02-long-question-" + str(index))


func _move_pointer(point: Vector2) -> void:
	if DisplayServer.get_name() != "headless":
		Input.warp_mouse(get_viewport().get_final_transform() * point)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	get_viewport().push_input(motion, true)


func _press(point: Vector2) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	get_viewport().push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	get_viewport().push_input(event, true)


func _layout() -> void:
	for frame: int in 3:
		await get_tree().process_frame


func _wait_for(predicate: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + 4000
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return predicate.call()


func _capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK, "Capture " + label)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
