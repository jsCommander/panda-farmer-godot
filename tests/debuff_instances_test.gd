extends Node

# --- Constants ---

const LEVEL: PackedScene = preload("res://levels/battle/battle_level.tscn")
const BADGE: PackedScene = preload("res://components/fighter/status_badge.tscn")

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
	_test_independent_ticks()
	_test_modifiers_and_buffs()
	_test_shields_and_death()
	await _test_badge()
	await _test_battle()
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Debuff instances: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _actor() -> BattleCombatantState:
	var data: CombatantData = BattlePlayerAdapter.create(DR.player_template)
	data.max_health = 100
	data.attack = 7
	data.defense = 0
	var actor: BattleCombatantState = BattleCombatantState.new()
	var health: Array[int] = [100]
	actor.configure(data, health, 0, 10)
	return actor


func _poison(power: int = 1, duration: int = 3) -> SkillEffectData:
	var effect: SkillEffectData = DR.skill_effects["poison"].duplicate()
	effect.power = power
	effect.duration = duration
	return effect


func _test_independent_ticks() -> void:
	for kind: SkillEffectData.Kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN]:
		var actor: BattleCombatantState = _actor()
		var strong: SkillEffectData = _poison(3, 4)
		strong.kind = kind
		var weak: SkillEffectData = _poison(1, 2)
		weak.kind = kind
		actor.apply_status(strong, 0)
		var before: Dictionary[int, BattleStatusEffect] = actor.snapshot_statuses()
		actor.apply_status(weak, 1)
		var statuses: Array[BattleStatusEffect] = actor.timed_statuses()
		_check(statuses.size() == 2 and statuses[0].instance_id != statuses[1].instance_id,
			"Every harmful application owns a distinct, stable instance ID")
		_check(statuses[0].power == 3 and statuses[0].total_duration == 4
			and statuses[1].power == 1 and statuses[1].total_duration == 2,
			"Each instance keeps its own snapshotted strength and original duration")
		_check(SkillEffectResolver.tick(actor, kind, before, 1) == 3,
			"The new instance waits; only the poison/burn present before this answer ticks")
		statuses = actor.timed_statuses()
		_check(statuses[0].remaining == 3 and statuses[1].remaining == 2,
			"A new weak application neither refreshes nor extends a stronger older instance")
		_check(before.values()[0].remaining == 4 and before.values()[0].total_duration == 4,
			"Presentation snapshots remain immutable while the live instance ticks")
		for turn: int in [2, 3]:
			_check(SkillEffectResolver.tick(actor, kind, actor.snapshot_statuses(), turn) == 4,
				"Both independent instances contribute their own actual damage")
		statuses = actor.timed_statuses()
		_check(statuses.size() == 1 and statuses[0].power == 3 and statuses[0].remaining == 1,
			"Only the shorter instance expires; the original one keeps its original deadline")
		_check(SkillEffectResolver.tick(actor, kind, actor.snapshot_statuses(), 4) == 3
			and actor.timed_statuses().is_empty() and actor.health == 86,
			"The last tick occurs exactly once, then all instances disappear")
		_check(strong.power == 3 and strong.duration == 4 and weak.power == 1 and weak.duration == 2,
			"Stacking and ticking never change shared content")
		actor.apply_status(strong, 4)
		actor.apply_status(weak, 4)
		_check(actor.debuff_count() == 1, "The existing damage bonus still counts debuff families, not poison copies")


func _test_modifiers_and_buffs() -> void:
	var actor: BattleCombatantState = _actor()
	var weaken: SkillEffectData = DR.skill_effects["weakness"].duplicate()
	actor.apply_status(weaken, 0)
	actor.apply_status(weaken, 1)
	_check(actor.timed_statuses().size() == 2 and actor.attack_power() == 5,
		"Repeated old-style weakness has independent instances and both affect strength")
	SkillEffectResolver.tick(actor, weaken.kind, actor.snapshot_statuses(), 1)
	_check(actor.timed_statuses()[0].remaining == 1 and actor.timed_statuses()[1].remaining == 2,
		"New weakness retains its whole duration while the older instance ages")
	var shred: SkillEffectData = DR.skill_effects["defense_down"].duplicate()
	actor.data.defense = 5
	actor.apply_status(shred, 1)
	actor.apply_status(shred, 1)
	_check(actor.stat_value(Constants.CombatStat.DEFENSE) == 3,
		"Independent stat debuffs combine without replacing one another")
	var guard: SkillEffectData = DR.skill_effects["pet_empowerment"].duplicate()
	actor.apply_status(guard, 1, 4)
	var buff_id: int = actor.timed_statuses().back().instance_id
	var before: Dictionary[int, BattleStatusEffect] = actor.snapshot_statuses()
	actor.apply_status(guard, 2, 2)
	SkillEffectResolver.tick_modifiers(actor, before, 2)
	_check(actor.timed_statuses().size() == 5 and actor.statuses[buff_id].power == 4
		and actor.statuses[buff_id].remaining == 4,
		"Helpful pet buffs retain their strongest/refresh semantics instead of stacking")
	var freeze: SkillEffectData = DR.skill_effects["freeze"]
	actor.apply_status(freeze, 2)
	actor.apply_status(freeze, 2)
	actor.consume_status(SkillEffectData.Kind.FREEZE)
	_check(actor.status_turns(SkillEffectData.Kind.FREEZE) == 3,
		"Freeze still consumes one of its normal charges, not an answer-based timer")


func _test_shields_and_death() -> void:
	var actor: BattleCombatantState = _actor()
	var poison: SkillEffectData = _poison()
	actor.shield = 1
	actor.apply_status(poison, 0)
	actor.apply_status(poison, 0)
	_check(SkillEffectResolver.tick(actor, poison.kind, actor.snapshot_statuses(), 1) == 1
		and actor.shield == 0 and actor.health == 99,
		"Each poison independently hits the normal consumable shield before HP")
	_check(actor.timed_statuses()[0].remaining == 2 and actor.timed_statuses()[1].remaining == 2,
		"Absorbed periodic damage still ages the corresponding instance")
	actor.health = 1
	_check(SkillEffectResolver.tick(actor, poison.kind, actor.snapshot_statuses(), 2) == 1
		and actor.health == 0 and actor.timed_statuses().is_empty(),
		"A lethal first tick prevents extra damage or visible debuffs on a dead actor")
	var other: BattleCombatantState = _actor()
	_check(other.health == 100 and other.timed_statuses().is_empty(), "No lethal overflow or status transfers to another actor")


func _test_badge() -> void:
	var left: StatusBadge = BADGE.instantiate()
	var right: StatusBadge = BADGE.instantiate()
	add_child(left)
	add_child(right)
	left.configure(SkillText.EFFECT_ICONS[SkillEffectData.Kind.POISON])
	right.configure(SkillText.EFFECT_ICONS[SkillEffectData.Kind.POISON])
	left.display_duration(4, 4)
	right.display_duration(4, 4)
	_check(left.duration_material != right.duration_material, "Each icon has its own independent radial material")
	for remaining: int in [3, 2, 1]:
		left.display_duration(remaining, 4)
		_check(await _wait_for(func() -> bool:
			return is_equal_approx(float(left.duration_material.get_shader_parameter("progress")), remaining / 4.0)),
			"A radial tick finishes its actual transition before its settled fill is inspected")
		_check(is_equal_approx(float(left.duration_material.get_shader_parameter("progress")), remaining / 4.0)
			and is_equal_approx(float(right.duration_material.get_shader_parameter("progress")), 1.0),
			"Only the ticking instance changes its radial fill")
		_check(left.find_children("*", "Label", true, false).is_empty() and left.tooltip_text.is_empty(),
			"A duration badge contains no visible digits, fractions, percentages or captions")
	var frozen: float = float(left.duration_material.get_shader_parameter("progress"))
	await _settle()
	_check(is_equal_approx(float(left.duration_material.get_shader_parameter("progress")), frozen),
		"An unanswered question never makes the duration circle count down in real time")
	left.queue_free()
	right.queue_free()
	await get_tree().process_frame


func _config() -> BattleData:
	var config: BattleData = DR.campaign.zones[0].levels[0].create_encounter()
	config.waves = null
	config.replenish_enemies = false
	config.defeat_target = 0
	config.hit_damage = 1
	config.player = config.player.duplicate()
	config.player.max_health = 100
	config.player.skills = [DR.skills["poison_needle"]]
	config.enemies = []
	for source: CombatantData in DR.campaign.zones[0].levels[0].encounter.enemies:
		var enemy: CombatantData = source.duplicate()
		enemy.max_health = 100
		enemy.defense = 0
		enemy.attack = 1
		enemy.skills = [DR.skills["basic_attack"]]
		config.enemies.append(enemy)
	return config


func _test_battle() -> void:
	var level: BattleLevel = LEVEL.instantiate()
	level.use_campaign_selection = false
	level.use_profile_skills = false
	level.use_profile_equipment = false
	level.record_rewards = false
	level.battle = _config()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var skills: Array[SkillData] = [DR.skills["caustic_spores"], DR.skills["heal"], DR.skills["meteor"]]
	level.start(level.battle, skills, DR.player_template.skill_slots)
	var arena: Node = level.get_node("Arena")
	await _answer(level, true)
	_check_badges(arena.enemies[0].status_effects, level.session.timed_statuses(0))
	await _capture("01-first-poison-full")
	await _answer(level, true)
	var effects: Array[BattleStatusEffect] = level.session.timed_statuses(0)
	_check(effects.size() == 2 and effects[0].remaining == 1 and effects[1].remaining == 2,
		"Genuine consecutive correct answers create two separate ordinary-attack poisons")
	_check_badges(arena.enemies[0].status_effects, effects)
	await _capture("02-two-poisons-half-and-full")
	var turns: int = level.session.turns
	level.open_pause()
	SB.answer_selected.emit(level.session.options.find(level.session.entry))
	await get_tree().create_timer(0.25, true, false, true).timeout
	_check(level.session.turns == turns and get_tree().paused, "The normal pause dialog blocks answers and debuff ticks")
	level.dialog_manager.current_dialog.close_dialog({})
	await _settle()
	_check_badges(arena.enemies[0].status_effects, effects)
	level.session.player_health = 90
	level.session.charges[1] = 3
	SB.skill_use_requested.emit(1)
	_check(await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER),
		"A real manual support card finishes normally")
	await _settle()
	_check(level.session.turns == turns and level.session.timed_statuses(0)[0].remaining == 1,
		"Manual card clicks do not age, merge or refresh debuffs")
	_check_badges(arena.enemies[0].status_effects, effects)
	await _answer(level, false)
	_check(level.session.timed_statuses(0).size() == 1 and level.session.timed_statuses(0)[0].remaining == 1,
		"A wrong answer ticks both old poisons but only the first expires")
	_check_badges(arena.enemies[0].status_effects, level.session.timed_statuses(0))
	await _capture("03-first-expired-second-keeps-ticking")
	await _answer(level, true)
	await _answer(level, true)
	SB.skill_use_requested.emit(0)
	_check(await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER),
		"A genuinely charged debuffer card uses the normal manual-action flow")
	await _settle()
	_check(level.session.timed_statuses(1).size() == 2, "The uninfected second enemy receives poison and defense reduction")
	_check_badges(arena.enemies[1].status_effects, level.session.timed_statuses(1))
	await _capture("04-poison-and-defense-reduction")
	await _test_wrapped_layout(level, arena)
	SB.restart_requested.emit()
	await _settle()
	for enemy: BattleFighter in arena.enemies:
		_check(not enemy.status_effects.visible and enemy.status_effects._timed_badges.is_empty(),
			"Restart clears every old instance, radial animation and backing")
	await _test_pet_display(level, arena)
	level.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _test_wrapped_layout(level: BattleLevel, arena: Node) -> void:
	var actor: BattleCombatantState = level.session._enemies[3]
	for index: int in 8:
		actor.apply_status(_poison(), level.session.turns)
		actor.statuses.values().back().remaining = index % 3 + 1
	SB.battle_changed.emit(level.session)
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		await _settle()
		var display: FighterStatus = arena.enemies[3].status_effects
		_check_badges(display, actor.timed_statuses())
		_check(display.statuses.columns == 4 and display.statuses.size.x <= 360,
			"Multiple copies wrap into compact rows instead of spanning neighboring columns")
		var rect: Rect2 = display.statuses.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, display.statuses.size)
		_check(get_viewport().get_visible_rect().encloses(rect), "All eight independent icons fit the window: " + str(resolution))
		for enemy: BattleFighter in arena.enemies:
			var hp_rect: Rect2 = enemy.health_display.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, enemy.health_display.size)
			_check(not hp_rect.intersects(rect), "Wrapped lower-row icons do not overlap anyone's HP: %s, %s HP=%s statuses=%s" % [resolution, enemy.name, hp_rect, rect])
		await _capture("05-eight-instances-%dx%d" % [resolution.x, resolution.y])
	get_window().size = Vector2i(1280, 720)


func _test_pet_display(level: BattleLevel, arena: Node) -> void:
	var config: BattleData = _config()
	config.player.skills = [DR.skills["basic_attack"]]
	config.enemies[0].skills = [DR.skills["forest_spores"]]
	level.start(config)
	var pet: BattlePetState = BattlePetState.new()
	for index: int in 3:
		pet.summon(preload("res://game_data/pet/forest/grove.tres"), 1)
	level.session._player.pet = pet
	SB.battle_changed.emit(level.session)
	await _answer(level, false)
	await _answer(level, false)
	_check(pet.actor.health == 2 and pet.actor.timed_statuses().size() == 2 and level.session.player_health == 100,
		"Repeated enemy poisons stay independently on the pet, never on the panda")
	_check_badges(arena.pet.status_effects, pet.actor.timed_statuses())
	await _capture("06-pet-two-independent-poisons")
	await _answer(level, true)
	_check(level.session.pet == null and not arena.pet.visible and not arena.pet.status_effects.visible
		and level.session.player_health == 100,
		"The pet's final poison ticks remove its icons and never spill onto the panda")
	await _capture("07-pet-death-clears-icons")


func _check_badges(display: FighterStatus, effects: Array[BattleStatusEffect]) -> void:
	_check(display._timed_badges.size() == effects.size(), "The actual fighter has one radial icon per live instance")
	var materials: Array[ShaderMaterial] = []
	for effect: BattleStatusEffect in effects:
		_check(display._timed_badges.has(effect.instance_id), "The same instance ID keeps its own icon across updates")
		var badge: StatusBadge = display._timed_badges[effect.instance_id]
		_check(badge.visible and badge.find_children("*", "Label", true, false).is_empty(), "A live debuff icon has no numeric duration")
		_check(is_equal_approx(float(badge.duration_material.get_shader_parameter("progress")), float(effect.remaining) / effect.total_duration),
			"The visible circle matches this instance's own remaining/original duration")
		_check(not materials.has(badge.duration_material), "No radial fill is shared between independent instances")
		materials.append(badge.duration_material)
		_check(badge.get_class() == "Control" and badge.background.material == badge.duration_material
			and badge.background.size.x == badge.background.size.y,
			"Every independent effect has its own circular backing, without a rectangular plate or shared fill")


func _answer(level: BattleLevel, correct: bool) -> void:
	var slot: int = level.session.options.find(level.session.entry)
	SB.answer_selected.emit(slot if correct else (slot + 1) % level.session.options.size())
	_check(await _wait_for(func() -> bool: return level.session.state == Constants.BattleState.AWAITING_ANSWER),
		"A genuine answer completes its normal attack, status ticks and presentation")
	await _settle()


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().create_timer(0.22, true, false, true).timeout
	await get_tree().process_frame


func _wait_for(condition: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + 4000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return condition.call()


func _capture(name: String) -> void:
	if _output.is_empty():
		return
	RenderingServer.force_draw(false)
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(name + ".png")) == OK,
		"Capture actual graphical status rendering: " + name)
	await get_tree().process_frame


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + description)
