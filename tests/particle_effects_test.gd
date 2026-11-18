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
	arena.enemies[0].show_statuses(0, 0, 0, 0, 3, 0)
	arena.enemies[1].show_statuses(0, 0, 0, 0, 0, 3)
	arena.enemies[2].show_statuses(0, 3)
	await get_tree().create_timer(0.2).timeout
	await _capture("persistent-fire-poison-freeze")
	for index: int in 3:
		_check(arena.enemies[index].ailment_effect.visible and arena.enemies[index].ailment_effect.is_processing(),
			"Each active status renders its own PNG particles")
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
		"Existing modal pause freezes spell, persistent status and combat particle motion together")
	level.dialog_manager.close_dialog()
	await _layout()
	_check(effect._elapsed > clock and ailment._time > status_clock, "Resuming uses the same effect clocks")
	for enemy: BattleFighter in arena.enemies:
		enemy.show_statuses()
		_check(not enemy.ailment_effect.visible and not enemy.ailment_effect.is_processing(),
			"Clearing a status hides its sprites and stops its visual clock")
	SB.restart_requested.emit()
	_check(not effect.visible and combat._bursts.is_empty() and combat._trails.is_empty(),
		"Restart cancels all spell and combat particles through the existing presenter")


func _test_real_casts(level: BattleLevel, arena: Node) -> void:
	var skills: Array[SkillData] = [DR.skills["fireball"], DR.skills["heal"], DR.skills["ice"]]
	level.start(level.battle, skills, DR.campaign.skill_slots)
	var slots: Array[int] = [0, 0, 2]
	for index: int in 3:
		var slot: int = slots[index]
		if index == 1:
			skills[0] = DR.skills["poison"]
			level.start(level.battle, skills, DR.campaign.skill_slots)
		level.session.charges[slot] = level.session.slot_rules[slot].threshold
		var turns: int = level.session.turns
		var entry: LearningEntry = level.session.entry
		SB.skill_use_requested.emit(slot)
		_check(await _wait_for(func() -> bool: return arena.skill_effect.visible), "A real manual cast starts the textured skill effect")
		_check(await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER),
			"Textured cast completes through the unchanged presentation pipeline")
		_check(level.session.turns == turns and level.session.entry == entry,
			"New particle art cannot answer or advance the current question")
		if index == 0:
			_check(arena.enemies[0].ailment_effect._burning, "Real fireball activates the generated burning body visuals")
			await _capture("live-fireball-burn")
		elif index == 1:
			_check(arena.enemies[0].ailment_effect._poisoned, "Real poison activates the generated poison body visuals")
		else:
			_check(arena.enemies[0].ailment_effect._frozen, "Real freeze activates the generated ice/snow particles")
			await _capture("live-manual-poison-and-freeze")
	# Keep periodic damage semantics and art selection separate from direct hits.
	SB.answer_selected.emit(level.session.options.find(level.session.entry))
	_check(await _wait_for(func() -> bool: return _poison_burst_present(arena.combat_effect)),
		"A real periodic poison tick uses the poison PNG, not a generic colored burst")
	_check(await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER),
		"Periodic effects complete normally with textured particles")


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
	for source: CombatantData in DR.battles["meadow"].enemies:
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
