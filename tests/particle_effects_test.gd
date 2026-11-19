extends Node

# --- Constants ---

const LEVEL: PackedScene = preload("res://levels/battle/battle_level.tscn")
const SKILLS: Array[String] = ["lightning", "fireball", "shield", "heal", "ice", "drain", "meteor", "renewal", "thorns", "chain", "poison"]
const TEXTURES: Array[Texture2D] = [BattleParticleArt.FLAME, BattleParticleArt.EMBER, BattleParticleArt.SMOKE,
	BattleParticleArt.IMPACT, BattleParticleArt.POISON_DROP, BattleParticleArt.POISON_BUBBLE,
	BattleParticleArt.TOXIC_PUFF, BattleParticleArt.THORN, BattleParticleArt.ICE_SHARD,
	BattleParticleArt.SNOWFLAKE, BattleParticleArt.FROST_PUFF, BattleParticleArt.LIGHTNING,
	BattleParticleArt.HEAL_SPARKLE, BattleParticleArt.HEAL_LEAF, BattleParticleArt.DRAIN_MOTE, BattleParticleArt.SPEED_STREAK]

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
	_test_textures()
	var level: BattleLevel = LEVEL.instantiate()
	level.use_campaign_selection = false
	level.use_profile_skills = false
	level.use_profile_equipment = false
	level.record_rewards = false
	level.battle = _config()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	get_window().size = Vector2i(1280, 720)
	var arena: Node = level.get_node("Arena")
	await _layout()
	await _test_skill_sprites(arena)
	_test_combat_lifetimes(arena.combat_effect)
	await _test_ailments_and_pause(level, arena)
	_test_timed_applications(arena.enemies[0].ailment_effect)
	await _test_real_casts(level, arena)
	level.queue_free()
	await _layout()
	_check(is_equal_approx(Engine.time_scale, 1.0) and not get_tree().paused,
		"Removing an active textured effect leaves no pause or slowed time")
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Particle effects: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_textures() -> void:
	for texture: Texture2D in TEXTURES:
		_check(texture.resource_path.begins_with("res://assets/battle/effects/particles/") and texture.resource_path.ends_with(".png"),
			"A particle uses installed PNG artwork, not SVG or a generated primitive")
		_check(texture.get_size() == Vector2(256, 256), "Particle is imported at its full prepared size")
		var image: Image = texture.get_image()
		var used: Rect2i = image.get_used_rect()
		_check(image.get_pixel(0, 0).a == 0.0 and Rect2i(20, 20, 216, 216).encloses(used),
			"PNG retains transparent margins without its old exterior haze")


func _test_skill_sprites(arena: Node) -> void:
	var effect: SkillEffect = arena.skill_effect
	for id: String in SKILLS:
		var skill: SkillData = DR.skills[id]
		var origin: Vector2 = arena.player.home_effect_position()
		if skill.visual in [Constants.SkillVisual.SHIELD, Constants.SkillVisual.THORNS]:
			origin = arena.player.home_status_position()
		var targets: Array[Vector2] = [arena.enemies[0].home_effect_position()]
		var target_copy: Array[Vector2] = targets.duplicate()
		effect.play(skill, origin, targets, 0.4)
		effect._process(0.24)
		effect.set_process(false)
		_check(effect.visible and effect._skill == skill and targets == target_copy,
			"Textured skill keeps its caller's immutable targets: " + id)
		_check(BattleParticleArt.for_visual(skill.visual) in TEXTURES, "Every skill visual maps to generated particle art: " + id)
		await _layout()
		await _capture("skill-" + id)
		effect._process(0.17)
		_check(not effect.visible and not effect.is_processing() and effect._targets.is_empty(),
			"The existing effect lifetime clears its texture/targets and stops processing: " + id)


func _test_combat_lifetimes(effect: CombatEffect) -> void:
	_check(not effect.is_processing(), "Idle combat particles do not redraw every frame")
	effect.burst(Vector2(900, 550), Color.ORANGE, 0.2, 1.0, BattleParticleArt.FLAME)
	effect.burst(Vector2(1100, 550), Color.GREEN, 0.5, 1.0, BattleParticleArt.POISON_BUBBLE)
	effect.dash(Vector2(500, 550), Vector2(900, 550), 0.3, Color.WHITE)
	_check(effect.is_processing() and effect._bursts.size() == 2 and effect._trails.size() == 1,
		"Overlapping generated bursts and the speed-streak trail keep independent lifetimes")
	effect._process(0.25)
	_check(effect._bursts.size() == 1 and effect._bursts[0].texture == BattleParticleArt.POISON_BUBBLE,
		"Expiring fire does not remove a still-live poison particle burst")
	effect._process(0.3)
	_check(effect._bursts.is_empty() and effect._trails.is_empty() and not effect.is_processing(),
		"The final particle expires without retaining an idle emitter or timer")


func _test_ailments_and_pause(level: BattleLevel, arena: Node) -> void:
	# Exercise the charge-total API separately from timed-instance rendering below.
	for enemy: BattleFighter in arena.enemies:
		enemy.status_effects.clear()
	arena.enemies[0].show_statuses(0, 0, 0, 0, 3, 0)
	arena.enemies[1].show_statuses(0, 0, 0, 0, 0, 3)
	arena.enemies[2].show_statuses(0, 3)
	await get_tree().create_timer(0.2).timeout
	await _capture("application-fire-poison-freeze")
	for index: int in 3:
		_check(arena.enemies[index].ailment_effect.visible and arena.enemies[index].ailment_effect.is_processing(),
			"Applying a status briefly renders its own PNG particles")
	var effect: SkillEffect = arena.skill_effect
	var combat: CombatEffect = arena.combat_effect
	var ailment: AilmentEffect = arena.enemies[0].ailment_effect
	effect.play(DR.skills["fireball"], arena.player.home_effect_position(), [arena.enemies[0].home_effect_position()], 1.0)
	combat.burst(arena.enemies[0].home_effect_position(), Color.WHITE, 1.0)
	await _layout()
	level.open_pause()
	var clock: float = effect._elapsed
	var status_clock: float = ailment._time
	var burst_clock: float = combat._bursts[0].time
	await get_tree().create_timer(0.15, true, false, true).timeout
	_check(effect._elapsed == clock and ailment._time == status_clock and combat._bursts[0].time == burst_clock,
		"Existing modal pause freezes spell, status application and combat particle motion together")
	level.dialog_manager.close_dialog()
	await _layout()
	_check(effect._elapsed > clock and ailment._time > status_clock, "Resuming uses the same effect clocks")
	await get_tree().create_timer(AilmentEffect.APPLICATION_DURATION).timeout
	for index: int in 3:
		var enemy: BattleFighter = arena.enemies[index]
		_check(not enemy.ailment_effect.visible and not enemy.ailment_effect.is_processing()
			and enemy.status_effects.visible,
			"The application expires while the status remains visible through its badge")
	arena.enemies[0].show_statuses(0, 0, 0, 0, 3, 0)
	arena.enemies[1].show_statuses(0, 0, 0, 0, 0, 2)
	arena.enemies[2].show_statuses(0, 2)
	for index: int in 3:
		_check(not arena.enemies[index].ailment_effect.visible,
			"Refreshing the UI or consuming a charge never replays the application")
	for enemy: BattleFighter in arena.enemies:
		enemy.show_statuses()
		_check(not enemy.ailment_effect.visible and not enemy.ailment_effect.is_processing(),
			"Clearing a status hides its sprites and stops its visual clock")
	SB.restart_requested.emit()
	_check(not effect.visible and combat._bursts.is_empty() and combat._trails.is_empty(),
		"Restart cancels all spell and combat particles through the existing presenter")


func _test_timed_applications(effect: AilmentEffect) -> void:
	for id: String in ["burn", "poison", "weakness", "pet_empowerment", "defense_down"]:
		effect.clear()
		var actor: BattleCombatantState = BattleCombatantState.new()
		var health: Array[int] = [100]
		actor.configure(BattlePlayerAdapter.create(DR.player_template), health, 0, 10)
		var data: SkillEffectData = DR.skill_effects[id]
		actor.apply_status(data, 0)
		var snapshot: Array[BattleStatusEffect] = actor.timed_statuses()
		effect.display_timed(snapshot)
		_check(effect.visible and effect.is_processing() and snapshot[0].application_revision == 1,
			"A new timed status starts one application pulse: " + id)
		effect._process(0.1)
		effect.display_timed(actor.timed_statuses())
		_check(is_equal_approx(effect._time, 0.1), "UI refresh does not extend an active application: " + id)
		effect._process(AilmentEffect.APPLICATION_DURATION)
		effect.display_timed(actor.timed_statuses())
		_check(not effect.visible and not effect.is_processing() and actor.timed_statuses()[0].remaining == data.duration,
			"The pulse ends without consuming or replaying the timed status: " + id)
		# A second manual application can happen during the same unanswered question.
		actor.apply_status(data, 0)
		effect.display_timed(actor.timed_statuses())
		_check(effect.visible and effect.is_processing() and snapshot[0].application_revision == 1,
			"A genuine new application plays again, even at unchanged duration/turn; old snapshots stay immutable: " + id)
		effect._process(AilmentEffect.APPLICATION_DURATION)
		var previous: Dictionary[int, BattleStatusEffect] = actor.snapshot_statuses()
		if data.kind == SkillEffectData.Kind.MODIFY_STAT:
			SkillEffectResolver.tick_modifiers(actor, previous, 1)
		else:
			SkillEffectResolver.tick(actor, data.kind, previous, 1)
		effect.display_timed(actor.timed_statuses())
		_check(not effect.visible and not effect.is_processing(), "Answer-based ticks never replay status particles: " + id)
	effect.clear()


func _test_real_casts(level: BattleLevel, arena: Node) -> void:
	var skills: Array[SkillData] = [DR.skills["fireball"], DR.skills["heal"], DR.skills["ice"]]
	level.start(level.battle, skills, DR.player_template.skill_slots)
	var slots: Array[int] = [0, 0, 2]
	for index: int in 3:
		var slot: int = slots[index]
		if index == 1:
			skills[0] = DR.skills["poison"]
			level.start(level.battle, skills, DR.player_template.skill_slots)
		level.session.charges[slot] = level.session.slot_rules[slot].threshold
		var turns: int = level.session.turns
		var entry: LearningEntry = level.session.entry
		SB.skill_use_requested.emit(slot)
		_check(await _wait_for(func() -> bool: return arena.skill_effect.visible), "A real manual cast starts the textured skill effect")
		var ailment: AilmentEffect = arena.enemies[0].ailment_effect
		if index == 0:
			_check(await _wait_for(func() -> bool: return ailment._burning), "Real fireball briefly shows burning at application")
			await _capture("live-fireball-application")
		elif index == 1:
			_check(await _wait_for(func() -> bool: return ailment._poisoned), "Real poison briefly shows bubbles at application")
		else:
			_check(await _wait_for(func() -> bool: return ailment._frozen), "Real freeze briefly shows ice at application")
			await _capture("live-freeze-application")
		_check(await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER),
			"Textured cast completes through the unchanged presentation pipeline")
		_check(level.session.turns == turns and level.session.entry == entry,
			"New particle art cannot answer or advance the current question")
		_check(await _wait_for(func() -> bool: return not ailment.visible), "Manual-cast application particles expire")
		SB.battle_changed.emit(level.session)
		_check(not ailment.visible and not ailment.is_processing() and arena.enemies[0].status_effects.visible,
			"Unchanged battle refresh keeps status badges without replaying body particles")
	# Periodic damage is still presented, but never repeats the poison application.
	var presented: Array[BattleTurn] = []
	var on_turn: Callable = func(turn: BattleTurn) -> void: presented.append(turn)
	SB.turn_started.connect(on_turn)
	SB.answer_selected.emit(level.session.options.find(level.session.entry))
	SB.turn_started.disconnect(on_turn)
	_check(presented.size() == 1 and presented[0].poison_damage.any(func(amount: int) -> bool: return amount > 0),
		"The real answer still applies periodic poison damage")
	var replayed: Array[bool] = [false]
	_check(await _wait_for(func() -> bool:
		replayed[0] = replayed[0] or _poison_burst_present(arena.combat_effect) \
			or arena.enemies.any(func(enemy: BattleFighter) -> bool: return enemy.ailment_effect._poisoned)
		return level.session.state == Constants.BattleState.AWAITING_ANSWER),
		"Periodic damage completes through the normal presentation pipeline")
	_check(not replayed[0], "Periodic poison damage never restarts its application particles")


func _poison_burst_present(effect: CombatEffect) -> bool:
	for particle: Dictionary in effect._bursts:
		if particle.texture == BattleParticleArt.POISON_BUBBLE:
			return true
	return false


func _config() -> BattleData:
	var config: BattleData = DR.campaign.zones[0].levels[0].create_encounter()
	config.waves = null
	config.defeat_target = 0
	config.replenish_enemies = false
	config.enemies = []
	for source: CombatantData in DR.level_by_id("meadow").encounter.enemies:
		var enemy: CombatantData = source.duplicate()
		enemy.max_health = 100
		enemy.defense = 0
		enemy.skills = [DR.skills["basic_attack"]]
		config.enemies.append(enemy)
	return config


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
