extends Node

# --- Constants ---

const IMPACT: Texture2D = preload("res://assets/battle/effects/particles/impact.png")
const SPEED_STREAK: Texture2D = preload("res://assets/battle/effects/particles/speed_streak.png")
const FLAME: Texture2D = preload("res://assets/battle/effects/particles/flame.png")
const LIGHTNING: Texture2D = preload("res://assets/battle/effects/particles/lightning.png")
const POISON_BUBBLE: Texture2D = preload("res://assets/battle/effects/particles/poison_bubble.png")
const HEAL_LEAF: Texture2D = preload("res://assets/battle/effects/particles/heal_leaf.png")
const HEAL_SPARKLE: Texture2D = preload("res://assets/battle/effects/particles/heal_sparkle.png")
const THORN: Texture2D = preload("res://assets/battle/effects/particles/thorn.png")
const ICE_SHARD: Texture2D = preload("res://assets/battle/effects/particles/ice_shard.png")
const BLOOD_DROP: Texture2D = preload("res://assets/battle/effects/particles/blood_drop.png")
const WATER_SPLASH: Texture2D = preload("res://assets/battle/effects/particles/water_splash.png")
const ARCANE_SPARK: Texture2D = preload("res://assets/battle/effects/particles/arcane_spark.png")
const VOID_MOTE: Texture2D = preload("res://assets/battle/effects/particles/void_mote.png")
const SOUND_WAVE: Texture2D = preload("res://assets/battle/effects/particles/sound_wave.png")
const BARRIER_SPARK: Texture2D = preload("res://assets/battle/effects/particles/barrier_spark.png")

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- State ---

var _particle_spawns: Array[Dictionary] = []
var _review_texture: Texture2D
var _review_label: String
var _review_motion: String
var _review_complete: bool = true

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Handlers ---

func _on_particle_spawned(child: Node) -> void:
	if child is ParticleEffect:
		var particles: ParticleEffect = child as ParticleEffect
		particles.visibility_changed.connect(_on_particle_visibility_changed.bind(particles))


func _on_particle_visibility_changed(particles: ParticleEffect) -> void:
	if not particles.visible:
		return
	var emitter: GPUParticles2D = particles.emitter
	var flight: ShaderMaterial = emitter.process_material as ShaderMaterial
	var spawn: Dictionary = {"scene": particles.scene_file_path, "texture": emitter.texture,
		"parent": particles.get_parent(), "position": story.battle.to_local(emitter.global_position),
		"instance": weakref(particles), "gpu": emitter is GPUParticles2D, "material": emitter.process_material,
		"count": emitter.amount, "duration": emitter.lifetime, "one_shot": emitter.one_shot,
		"rotation": emitter.rotation, "local_coords": emitter.local_coords,
		"shader_origin": flight.get_shader_parameter("origin") if flight != null else null,
		"shader_target": flight.get_shader_parameter("target") if flight != null else null,
		"presented_enemy_health": int(story.battle.enemies[0].health_display.value_label.text),
		"player_impact": story.battle.player.effect_position(),
		"enemy_impact": story.battle.enemies[0].effect_position(),
		"player_level_impact": story.battle.to_local(story.battle.arena.to_global(story.battle.player.effect_position())),
		"enemy_level_impact": story.battle.to_local(story.battle.arena.to_global(story.battle.enemies[0].effect_position()))}
	_particle_spawns.append(spawn)
	if emitter.texture == _review_texture and particles.scene_file_path.ends_with("/" + _review_motion + "_particles.tscn"):
		_review_texture = null
		_capture_particle_review.call_deferred(_review_label)

# --- Private ---

func _run() -> void:
	if OS.get_cmdline_user_args().has("--vfx-review-only"):
		await _check_damage_particle_identity()
		_particle_spawns.clear()
		await story.finish()
		return
	if OS.get_cmdline_user_args().has("--particles-only"):
		await _check_damage_particle_identity()
		await story.reset_case("status_uses_authored_particles")
		await _check_status_uses_authored_particles()
		await story.reset_case("particle_refresh_and_restart")
		await _check_particle_refresh_and_restart()
		await story.reset_case("gpu_attack_and_form_effects")
		await _check_gpu_attack_and_form_effects()
		await story.reset_case("authored_form_and_summon_particles")
		await _check_phase_particle_scenes()
		await story.reset_case("skill_particle_stages")
		await _check_skill_particle_stages()
		await story.reset_case("lightning_particle_path")
		await _check_lightning_particle_path()
		await story.reset_case("freeze_particle_targets")
		await _check_freeze_particle_targets()
		await story.reset_case("independent_particle_settings")
		await _check_independent_particle_settings()
		await story.reset_case("disabled_particle_stages")
		await _check_disabled_particle_stages()
		await story.reset_case("residual_outlives_action")
		await _check_residual_outlives_action()
		await story.reset_case("enemy_poison")
		await _check_enemy_poison()
		_particle_spawns.clear()
		await story.finish()
		return
	await _check_damage_particle_identity()
	await story.reset_case("correct_answer")
	await _check_correct_answer()
	await story.reset_case("wrong_answer")
	await _check_wrong_answer()
	await story.reset_case("six_monsters_keep_statuses_readable")
	await _check_six_monsters_keep_statuses_readable()
	await story.reset_case("defeated_enemy_remains")
	await _check_defeated_enemy_remains()
	await story.reset_case("use_charged_skill")
	await _check_use_charged_skill()
	await story.reset_case("charge_tactic")
	await _check_charge_tactic()
	await story.reset_case("summon_pet")
	await _check_summon_pet()
	await story.reset_case("pet_takes_hit")
	await _check_pet_takes_hit()
	await story.reset_case("pet_survives_late_hit")
	await _check_pet_survives_late_hit()
	await story.reset_case("pet_lifecycle_and_statuses")
	await _check_pet_lifecycle_and_statuses()
	await story.reset_case("mixed_attack_without_pet")
	await _check_mixed_attack_without_pet()
	await story.reset_case("final_form_pet_empowerment")
	await _check_final_form_pet_empowerment()
	await story.reset_case("enemy_poison")
	await _check_enemy_poison()
	await story.reset_case("status_uses_authored_particles")
	await _check_status_uses_authored_particles()
	await story.reset_case("particle_refresh_and_restart")
	await _check_particle_refresh_and_restart()
	await story.reset_case("gpu_attack_and_form_effects")
	await _check_gpu_attack_and_form_effects()
	await story.reset_case("authored_form_and_summon_particles")
	await _check_phase_particle_scenes()
	await story.reset_case("skill_particle_stages")
	await _check_skill_particle_stages()
	await story.reset_case("lightning_particle_path")
	await _check_lightning_particle_path()
	await story.reset_case("freeze_particle_targets")
	await _check_freeze_particle_targets()
	await story.reset_case("independent_particle_settings")
	await _check_independent_particle_settings()
	await story.reset_case("disabled_particle_stages")
	await _check_disabled_particle_stages()
	await story.reset_case("residual_outlives_action")
	await _check_residual_outlives_action()
	await story.reset_case("shield_absorbs_hit")
	await _check_shield_absorbs_hit()
	await story.reset_case("freeze_stops_enemy")
	await _check_freeze_stops_enemy()
	await story.reset_case("next_wave_keeps_health")
	await _check_next_wave_keeps_health()
	await story.reset_case("boss_changes_form")
	await _check_boss_changes_form()
	await story.reset_case("boss_party_keeps_statuses_readable")
	await _check_boss_party_keeps_statuses_readable()
	await story.reset_case("defeat_and_retry")
	await _check_defeat_and_retry()
	await story.reset_case("skill_preserves_status_timers")
	await _check_skill_preserves_status_timers()
	await story.reset_case("hint_one_question")
	await _check_hint_one_question()
	await story.reset_case("restart_during_action")
	await _check_restart_during_action()
	_particle_spawns.clear()
	await story.finish()


func _check_damage_particle_identity() -> void:
	await story.reset_case("bleeding_uses_red_drops")
	await _prepare_particle_skill(DR.skills["warrior_blade_whirlwind"], "ultimate")
	await story.use_skill("ultimate")
	story.check(_spawns_with_texture(BLOOD_DROP).size() == 1 and _spawns_with_texture(POISON_BUBBLE).is_empty(),
		"Applying real blade-whirlwind bleeding uses red drops, not poison bubbles")
	_particle_spawns.clear()
	_arm_particle_review(BLOOD_DROP, "01-bleeding", "droplet")
	await story.answer()
	story.check(_spawns_with_texture(BLOOD_DROP).size() == 1 and _spawns_with_texture(POISON_BUBBLE).is_empty(),
		"The following real answer ticks bleeding with its own red-drop artwork")
	var blood: Array[Dictionary] = _spawns_with_texture(BLOOD_DROP)
	if not blood.is_empty():
		story.check((blood[0]["material"] as ParticleProcessMaterial).gravity.y > 0.0,
			"Blood droplets fall instead of rising like poison bubbles")
	await _finish_particle_review()

	await story.reset_case("water_stays_water_on_ticks")
	PD.player.skill_slot("basic_attack").skill = DR.skills["mage_coral_surge"]
	await story.start_battle(StoryBattle.training())
	_observe_particles()
	await story.answer()
	_particle_spawns.clear()
	_arm_particle_review(WATER_SPLASH, "02-water", "droplet")
	await story.answer()
	story.check(_spawns_with_texture(WATER_SPLASH).size() == 4 and _spawns_with_texture(FLAME).is_empty(),
		"Coral surge presents its water flight, splash, new current and previous current's water tick without fire")
	await _finish_particle_review()

	await story.reset_case("collapse_uses_gravity_not_poison")
	await _prepare_particle_skill(DR.skills["mage_collapse"], "ultimate")
	_arm_particle_review(VOID_MOTE, "03-gravity", "implosion")
	await story.use_skill("ultimate")
	story.check(_spawns_with_texture(VOID_MOTE).size() == 2 and _spawns_with_texture(POISON_BUBBLE).is_empty()
		and DR.skills["mage_collapse"].effect_type != Constants.SkillEffectType.POISON,
		"Collapse uses gravity flight and implosion without poison artwork, rising bubbles or poison audio")
	var gravity: Array[Dictionary] = _spawns_with_texture(VOID_MOTE)
	if gravity.size() == 2:
		story.check((gravity[1]["material"] as ParticleProcessMaterial).radial_accel_max < 0.0,
			"Gravity fragments accelerate inward toward the victim")
	await _finish_particle_review()

	await story.reset_case("magic_projectile_has_arcane_artwork")
	var mage: EnemyData = StoryBattle.enemy()
	mage.skills = [DR.skills["monster_magic_projectile"]]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([mage])]))
	_observe_particles()
	_arm_particle_review(ARCANE_SPARK, "04-arcane")
	await story.answer(false)
	story.check(_spawns_with_texture(ARCANE_SPARK).size() == 2 and _spawns_with_texture(SPEED_STREAK).is_empty(),
		"A real incoming magic projectile flies and hits with arcane sparks rather than melee streaks")
	await _finish_particle_review()

	await story.reset_case("ringing_uses_sound_waves")
	await _prepare_particle_skill(DR.skills["dinosaurs_fern_spores"])
	_arm_particle_review(SOUND_WAVE, "05-sound", "pulse")
	await story.use_skill("attack")
	story.check(_spawns_with_texture(SOUND_WAVE).size() == 3 and _spawns_with_texture(POISON_BUBBLE).is_empty(),
		"The coach's whistle and ringing application use sound-wave artwork")
	await _finish_particle_review()
	_particle_spawns.clear()
	await story.answer()
	story.check(_spawns_with_texture(SOUND_WAVE).size() == 1 and _spawns_with_texture(POISON_BUBBLE).is_empty(),
		"The ringing tick remains sound-themed without changing its magical damage")

	await story.reset_case("shield_uses_barrier_not_thorns")
	await _prepare_particle_skill(DR.skills["common_shield"], "support")
	_arm_particle_review(BARRIER_SPARK, "06-barrier")
	await story.use_skill("support")
	story.check(_spawns_with_texture(BARRIER_SPARK).size() == 3 and _spawns_with_texture(THORN).is_empty()
		and story.battle.shield == 1, "The shield's cast, hit and application use barrier fragments while retaining its one block")
	await _finish_particle_review()

	await story.reset_case("instant_heal_uses_effect_particles")
	await _prepare_particle_skill(DR.skills["district_thermos_tea"], "support")
	await story.use_skill("support")
	story.check(_spawns_with_texture(HEAL_SPARKLE).size() == 1 and story.battle.player_health == 5,
		"Thermos tea presents its authored healing particles even without skill-stage emitters")

	await story.reset_case("mixed_periodic_particles_remain_distinct")
	var mixed: SkillData = DR.skills["poison_spines"].duplicate() as SkillData
	mixed.effects = [mixed.effects[0], DR.skill_effects["monster_poison"], DR.skill_effects["monster_bleeding"]]
	var poisoner: EnemyData = StoryBattle.enemy()
	poisoner.skills = [mixed]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([poisoner])]))
	_observe_particles()
	await story.answer(false)
	_particle_spawns.clear()
	await story.answer()
	story.check(_spawns_with_texture(BLOOD_DROP).size() == 1 and _spawns_with_texture(POISON_BUBBLE).size() == 1,
		"Coexisting poison and bleeding each present their own tick instead of borrowing the first status's visual")

	await story.reset_case("pet_buffs_do_not_heal_enemies_visually")
	PD.player.skill_slot("tactic").skill = DR.skills["summoner_first_helper"]
	PD.player.skill_slot("tactic").threshold = 1
	PD.player.skill_slot("attack").skill = DR.skills["summoner_pet_strength"]
	PD.player.skill_slot("attack").threshold = 1
	await story.start_battle(StoryBattle.training())
	await story.answer()
	await story.use_skill("tactic")
	_observe_particles()
	await story.use_skill("attack")
	var hits: Array[Dictionary] = _spawns_with_texture(IMPACT)
	var buffs: Array[Dictionary] = _spawns_with_texture(ARCANE_SPARK)
	story.check(hits.size() == 1 and buffs.size() == 1 and _spawns_with_texture(HEAL_LEAF).is_empty()
		and _spawns_with_texture(HEAL_SPARKLE).is_empty(),
		"A damaging pet enhancement uses an impact on the enemy and a separate arcane buff, never healing leaves")
	if hits.size() == 1 and buffs.size() == 1:
		story.check((hits[0]["position"] as Vector2).is_equal_approx(hits[0]["enemy_level_impact"])
			and not (buffs[0]["position"] as Vector2).is_equal_approx(hits[0]["enemy_level_impact"]),
			"The common action's damaging stages never spill onto its allied buff recipient")

	await story.reset_case("pet_arrival_matches_its_element")
	await _prepare_particle_skill(DR.skills["lava_coal_helper"], "tactic")
	await story.use_skill("tactic")
	story.check(_spawns_with_texture(FLAME).size() == 2 and _spawns_with_texture(HEAL_LEAF).is_empty()
		and story.battle.pet != null, "The coal pet's real cast and arrival both use fire, not the universal green leaf")


func _arm_particle_review(texture: Texture2D, label: String, motion: String = "radial") -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("--normal-speed"):
		return
	_review_texture = texture
	_review_label = label
	_review_motion = motion
	_review_complete = false


func _capture_particle_review(label: String) -> void:
	await get_tree().create_timer(0.12, true, false, true).timeout
	# An unfocused macOS window may stop automatic GPU frames. Advance rendering
	# without changing the battle clock, particle resources or event playback.
	RenderingServer.force_draw(false, 0.06)
	await story.frames(1)
	RenderingServer.force_draw(false, 0.06)
	await story.capture(label)
	_review_complete = true


func _finish_particle_review() -> void:
	await story.until(func() -> bool: return _review_complete, "Particle review capture completes during real playback")
	story.check(_review_texture == null, "The requested particle actually appeared in the live battle")


func _check_correct_answer() -> void:
	await story.start_battle(StoryBattle.training())
	await story.answer()
	story.check(story.battle.enemy_health[0] == 45, "Correct answer deals the player's five damage to the 50-HP enemy")
	story.check(story.battle.player_health == 5 and story.battle.correct_answers == 1, "A correct answer does not cause an enemy counterattack")
	story.check(not story.battle_ui.answers.buttons[0].disabled, "Answer controls unlock for the next question")
	await story.capture("after-correct-answer")


func _check_wrong_answer() -> void:
	await story.start_battle(StoryBattle.training())
	await story.answer(false)
	story.check(story.battle.player_health == 4, "Enemy answers a mistake with one damage")
	story.check(story.battle.enemy_health[0] == 50 and story.battle.correct_answers == 0, "An incorrect answer does not hurt the enemy or count as correct")
	story.check(not story.battle_ui.answers.buttons[0].disabled, "Player can continue answering after the counterattack")


func _check_six_monsters_keep_statuses_readable() -> void:
	var authored: Array[EnemyData] = [DR.enemies["forest_goblin"], DR.enemies["forest_goblin"],
		DR.enemies["district_gopnik"], DR.enemies["district_gopnik"],
		DR.enemies["ocean_crab"], DR.enemies["ocean_crab"]]
	var pack: Array[EnemyData] = []
	for source: EnemyData in authored:
		var actor: EnemyData = source.duplicate() as EnemyData
		actor.skills = [_party_status_skill(pack.size() == 1)]
		pack.append(actor)
	await story.start_battle(StoryBattle.level([StoryBattle.wave(pack)]))
	await story.answer(false)
	_check_status_panels(4)
	await story.capture("six-monsters-four-statuses")
	await story.answer(false)
	_check_status_panels(6)
	await story.capture("six-monsters-six-statuses")
	await story.click(story.battle_ui.menu_button)
	var pause: BaseDialog = story.battle.dialog_manager.current_dialog
	await story.click(pause.get_node("%RestartButton") as Button)
	await story.battle_idle()
	for fighter: BattleFighter in story.battle.enemies:
		story.check(not fighter.status_effects.visible, "Restart clears the previous battle's status panels")


func _party_status_skill(periodic: bool) -> SkillData:
	var skill: SkillData = DR.skills["warrior_strike"].duplicate() as SkillData
	skill.id = "fixture_party_periodic" if periodic else "fixture_party_modifiers"
	skill.ordinary_attack = false
	skill.ranged = true
	skill.effects = []
	if periodic:
		for kind: SkillEffectData.Kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN]:
			var effect: SkillEffectData = SkillEffectData.new()
			effect.id = "fixture_periodic_%d" % kind
			effect.display_name = "Periodic status"
			effect.kind = kind
			effect.target = SkillEffectData.Target.ALL_ALLIES
			effect.magnitude = 0.1
			effect.duration = 4
			skill.effects.append(effect)
	else:
		var stats: Array[Constants.CombatStat] = [Constants.CombatStat.STRENGTH,
			Constants.CombatStat.PHYSICAL_DEFENSE, Constants.CombatStat.MAGIC,
			Constants.CombatStat.MAGIC_DEFENSE]
		for index: int in stats.size():
			var effect: SkillEffectData = SkillEffectData.new()
			effect.id = "fixture_modifier_%d" % index
			effect.display_name = "Stat modifier"
			effect.kind = SkillEffectData.Kind.MODIFY_STAT
			effect.target = SkillEffectData.Target.ALL_ALLIES
			effect.magnitude = 0.3
			effect.duration = 4
			effect.modified_stat = stats[index]
			effect.modifier_sign = 1 if index < 2 else -1
			skill.effects.append(effect)
	return skill


func _check_status_panels(count: int) -> void:
	var snapshot: BattleSimulationState = story.battle.simulation.snapshot()
	for index: int in story.battle.enemies.size():
		var fighter: BattleFighter = story.battle.enemies[index]
		if not fighter.is_visible_in_tree():
			continue
		var grid: GridContainer = fighter.status_effects.statuses
		var badges: int = 0
		for child: Node in grid.get_children():
			var badge: StatusBadge = child as StatusBadge
			if not badge.visible:
				continue
			badges += 1
		story.check(badges == count and snapshot.enemies[index].timed_statuses().size() == count,
			"Every living enemy shows the actual timed effects from real counterattack playback")
		var panel: Rect2 = grid.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, grid.size)
		for other: BattleFighter in story.battle.enemies:
			var hp: HealthDisplay = other.health_display
			if not hp.is_visible_in_tree():
				continue
			var health: Rect2 = hp.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, hp.size)
			story.check(not panel.intersects(health), "A status panel overlaps no fighter's HP card")
		for button: Button in story.battle_ui.answers.buttons:
			var answer_bounds: Rect2 = button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size)
			story.check(not panel.intersects(answer_bounds), "The six-enemy formation keeps status rows below the answer controls")


func _check_boss_party_keeps_statuses_readable() -> void:
	var authored: CampaignLevelData = DR.level_by_id("forest_boss")
	story.check(authored.waves.size() == 3 and authored.waves[0].enemies.size() == 3,
		"The authored boss encounter has three phases and opens with two ordinary guards")
	var pack: Array[EnemyData] = []
	var guards: int = 0
	for source: EnemyData in authored.waves[2].enemies:
		var actor: EnemyData = source.duplicate() as EnemyData
		actor.skills = [_party_status_skill(actor.role != Constants.EnemyRole.BOSS and guards == 1)]
		if actor.role != Constants.EnemyRole.BOSS:
			guards += 1
		pack.append(actor)
	await story.start_battle(StoryBattle.level([StoryBattle.wave(pack)]))
	var goblin: int = story.enemy_slot("forest_goblin")
	var boss: int = story.enemy_slot("forest_phase_3")
	if not story.check(story.battle.alive_count() == 5 and goblin >= 0
		and story.enemy_slot("forest_mushroom_round") >= 0 and boss == 4,
		"One focused wave displays the authored boss with four ordinary zone guards"):
		return
	var before: int = story.battle.enemy_health[goblin]
	await story.answer()
	var attack: BattleSimulationResult.SkillUsed = story.last_result.events[0] as BattleSimulationResult.SkillUsed
	story.check(story.battle.enemy_health[goblin] < before and story.battle.enemy_health[boss] == 22
		and attack != null and attack.target_slots == [goblin],
		"The real answer targets and damages the ordinary guard independently of the boss")
	await story.answer(false)
	_check_status_panels(4)
	await story.answer(false)
	_check_status_panels(6)
	await story.capture("boss-party-six-statuses")


func _check_defeated_enemy_remains() -> void:
	var glowing: EnemyData = StoryBattle.enemy(5)
	glowing.aura = DR.enemies["district_phase_3"].aura
	await story.start_battle(StoryBattle.level([
		StoryBattle.wave([glowing, StoryBattle.enemy(10)])]))
	var first: BattleFighter = story.battle.get_node("%Enemy1") as BattleFighter
	var second: BattleFighter = story.battle.get_node("%Enemy2") as BattleFighter
	story.check(first.aura.is_visible_in_tree() and first.aura.shape.texture == glowing.aura.texture
		and not second.aura.visible, "An ordinary mob displays its data-selected aura without giving it to its neighbour")
	await story.capture("ordinary-mob-aura")
	await story.answer()
	story.check(story.battle.enemy_health[0] == 0 and story.battle.enemy_health[1] == 10
		and story.battle.state == Constants.BattleState.AWAITING_ANSWER,
		"One enemy is defeated while the other keeps the same wave running")
	var rig: IllustratedRig = first.visual.get_child(0) as IllustratedRig
	story.check(first.is_visible_in_tree() and not first.health_display.is_visible_in_tree()
		and not first.clickable.input_pickable and is_equal_approx(first.visual.modulate.a, 1.0)
		and rig.artwork.texture == DR.enemies["forest_goblin"].defeated_texture,
		"A defeated enemy remains opaque in its authored resting pose, with no HP or input")
	story.check(not first.aura.visible, "Defeating a glowing mob removes its aura with its HP display")
	story.check(second.is_visible_in_tree() and is_equal_approx(second.visual.modulate.a, 1.0),
		"The living enemy stays fully visible")
	await story.answer()
	story.check(story.battle.enemy_health[1] == 5 and first.is_visible_in_tree()
		and rig.artwork.texture == DR.enemies["forest_goblin"].defeated_texture,
		"The next attack targets the survivor without restoring the defeated enemy's live pose")
	await story.answer()
	story.check(story.battle.state == Constants.BattleState.VICTORY
		and first.is_visible_in_tree() and second.is_visible_in_tree(),
		"Both defeated poses remain behind the victory dialog")
	await story.capture("defeated-monsters-remain")
	await story.click(story.result_dialog().retry_button)
	await story.battle_idle()
	story.check(story.battle.enemy_health[0] == 5 and story.battle.enemy_health[1] == 10
		and first.is_visible_in_tree() and second.is_visible_in_tree()
		and is_equal_approx(first.visual.modulate.a, 1.0) and is_equal_approx(second.visual.modulate.a, 1.0),
		"Retry restores both enemy slots with full opacity")
	story.check(first.aura.is_visible_in_tree() and not second.aura.visible,
		"Retry restores only the aura selected by each mob's data")


func _check_use_charged_skill() -> void:
	await story.start_battle(StoryBattle.training())
	var card: BattleSkillCard = story.skill_card("attack")
	var skill: SkillData = story.battle.skill_slots[card.slot].skill
	story.check(skill.effect_type == Constants.SkillEffectType.FIREBALL
		and skill.cast_texture == FLAME,
		"The assigned fireball retains its audio category and resource-selected flame particles")
	story.check(card.disabled, "A fresh attack card cannot be used before charging")
	await story.click(card)
	story.check(story.skill_activations == 0, "Clicking an uncharged skill does nothing")
	for answer: int in 3:
		await story.answer()
	story.check(not card.disabled and story.skill_activations == 0, "Three correct answers ready the skill without automatically casting it")
	await story.capture("charged-fireball")
	var question: LearningQuestion = story.battle.question
	await story.use_skill("attack")
	story.check(story.battle.enemy_health[0] == 29 and story.battle.enemy_burn_turns[0] == 2, "Fireball deals 1.2 times five magic damage and applies its burn")
	story.check(card.disabled and story.battle.charges[card.slot] == 0, "Using the skill spends its charge")
	story.check(story.battle.turns == 3 and story.battle.question == question, "Skill use does not answer or replace the current question")


func _check_summon_pet() -> void:
	PD.player.skill_slot("tactic").skill = DR.skills["summoner_first_helper"]
	story.check(DR.skills["summoner_first_helper"].effect_type == Constants.SkillEffectType.RENEWAL,
		"The summon Resource retains its renewal effect type")
	story.check(DR.skills["summoner_first_helper"].pet.actor.skills.size() == 1
		and DR.skills["summoner_first_helper"].pet.actor.skills[0].point_cost() == 100.0,
		"The summon has exactly one separately priced pet attack at 100 points")
	await story.start_battle(StoryBattle.training())
	for answer: int in 3:
		await story.answer()
	story.check(story.skill_card("tactic").disabled and not story.skill_card("attack").disabled,
		"Three correct answers ready the attacking card but leave summoning in support one answer short")
	await story.answer()
	story.check(not story.skill_card("tactic").disabled, "The fourth correct answer readies the support summon")
	await story.use_skill("tactic")
	story.check(story.battle.pet != null and story.battle.pet.health == 8
		and story.battle.pet.stat_value(Constants.CombatStat.STRENGTH) == 6.0
		and story.battle.pet.stat_value(Constants.CombatStat.MAGIC) == 6.0,
		"Summon creates an eight-HP pet whose health, strength and magic include the owner's five magic")
	var visual: BattleFighter = story.battle.get_node("%Pet") as BattleFighter
	story.check(visual.visible, "Summoned pet is actually displayed on the battlefield")
	await story.capture("summoned-pet")
	_observe_particles()
	await story.answer()
	var pet_hit: BattleSimulationResult.HealthChanged = story.last_result.events[3] as BattleSimulationResult.HealthChanged
	story.check(pet_hit != null and pet_hit.previous_health - pet_hit.health == 4 and story.battle.enemy_health[0] == 21,
		"Next correct answer deals five player damage plus four pet damage scaled from owner magic and applies bleeding")
	if story.check(_particle_spawns.size() == 7, "The pet presents its contact flash, fragments and actual bleeding application"):
		story.check(_particle_spawns[4]["texture"] == IMPACT
			and cos(_particle_spawns[5]["rotation"]) > 0.0,
			"The pet's ordinary attack also ejects fragments away from its source without lightning")


func _check_charge_tactic() -> void:
	await story.start_battle(StoryBattle.training())
	story.check(story.battle_ui.skill_hand.cards.size() == 4, "The hand contains all four skill cards")
	for card: BattleSkillCard in story.battle_ui.skill_hand.cards:
		var screen: Rect2 = get_viewport().get_visible_rect()
		for corner: Vector2 in [Vector2.ZERO, Vector2(card.size.x, 0), card.size, Vector2(0, card.size.y)]:
			story.check(screen.has_point(card.get_global_transform_with_canvas() * corner),
				"All four rotated card corners remain inside the viewport: " + card.name)
	var tactic: BattleSkillCard = story.skill_card("tactic")
	var attack: BattleSkillCard = story.skill_card("attack")
	var ultimate: BattleSkillCard = story.skill_card("ultimate")
	var support: BattleSkillCard = story.skill_card("support")
	story.check(attack.global_position.x < ultimate.global_position.x
		and ultimate.global_position.x < tactic.global_position.x
		and tactic.global_position.x < support.global_position.x,
		"The hand displays attack, ultimate, buff/debuff and defensive support from left to right")
	for answer: int in 3:
		await story.answer()
	story.check(tactic.disabled and story.battle.charges[tactic.slot] == 3, "Three correct answers leave the tactic one answer short")
	await story.answer(false)
	story.check(story.battle.charges[tactic.slot] == 3, "A mistake keeps the tactic's accumulated correct answers")
	await story.answer()
	story.check(not tactic.disabled, "The fourth correct answer makes the actual tactic control usable")
	await story.capture("four-skill-cards")
	await story.use_skill("tactic")
	story.check(tactic.disabled and story.battle.charges[tactic.slot] == 0
		and is_equal_approx(story.battle.simulation.snapshot().player.stat_value(Constants.CombatStat.MAGIC), 6.0),
		"Using the tactic consumes its charge and raises the caster's magic stat")


func _check_pet_takes_hit() -> void:
	PD.player.skill_slot("tactic").skill = DR.skills["summoner_first_helper"]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(50, 2)])]))
	for answer: int in 4:
		await story.answer()
	await story.use_skill("tactic")
	await story.answer(false)
	story.check(story.battle.pet.health == 7 and story.battle.player_health == 5,
		"Living pet takes one damage from strength 2 minus its physical defense 1 instead of the player")
	var hit: BattleSimulationResult.HealthChanged = story.last_result.events[1] as BattleSimulationResult.HealthChanged
	story.check(hit != null and hit.slot == Constants.BATTLE_PET_SLOT and hit.previous_health - hit.health == 1,
		"The simulation's health event identifies the pet as the victim")


func _check_pet_survives_late_hit() -> void:
	PD.player.magic = 10
	PD.player.skill_slot("tactic").skill = DR.skills["district_yard_pigeon"]
	story.refresh_player()
	var level: CampaignLevelData = preload("res://game_data/campaign/levels/district_nouns.tres").duplicate() as CampaignLevelData
	level.waves = [StoryBattle.wave([preload("res://game_data/enemy/district/gopnik.tres")])]
	await story.start_battle(level)
	for answer: int in 4:
		await story.answer()
	await story.use_skill("tactic")
	var visual: BattleFighter = story.battle.pet_visual
	story.check(story.battle.pet.health == 13 and visual.health_display.value_label.text == "13"
		and visual.health_display.tooltip_text == "Здоровье: 13 из 13",
		"The real summon control and health display use thirteen HP for a ten-intellect pigeon")
	await story.capture("pigeon-scaled-health")
	await story.answer(false)
	story.check(story.battle.pet != null and story.battle.pet.health == 6 and story.battle.player_health == 5
		and visual.is_visible_in_tree() and visual.health_display.value_label.text == "6"
		and visual.health_display.tooltip_text == "Здоровье: 6 из 13",
		"The pigeon remains alive and visible after a real late-zone hit, with its runtime maximum in the health tooltip")
	await story.capture("pigeon-survives-district-hit")


func _check_pet_lifecycle_and_statuses() -> void:
	var summon: SkillSlotData = PD.player.skill_slot("tactic").duplicate() as SkillSlotData
	summon.skill = DR.skills["summoner_first_helper"]
	summon.threshold = 1
	PD.player.skill_slots[4] = summon
	var boost: SkillSlotData = PD.player.skill_slot("attack").duplicate() as SkillSlotData
	boost.skill = DR.skills["summoner_pet_strength"]
	boost.threshold = 1
	PD.player.skill_slots[1] = boost
	await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(200, 4)])]))
	await story.answer()
	await story.use_skill("tactic")
	var visual: BattleFighter = story.battle.get_node("%Pet") as BattleFighter
	var rig: IllustratedRig = visual.visual.get_child(0) as IllustratedRig
	story.check(visual.scene_file_path == "res://components/fighter/battle_fighter.tscn"
		and visual.health_display.value_label.text == "8" and rig.artwork.texture == summon.skill.pet.actor.texture,
		"The summoned actor uses the shared fighter scene, health display and resource-selected rig")
	story.check(story.battle.pet.statuses.size() == 2 and story.battle.pet.timed_statuses().is_empty()
		and not visual.status_effects.is_visible_in_tree(),
		"The summoned pet uses hidden permanent summoning buffs without displaying status badges")
	await story.use_skill("attack")
	story.check(is_equal_approx(story.battle.pet.stat_value(Constants.CombatStat.STRENGTH), 9.0)
		and visual.status_effects.is_visible_in_tree(),
		"The pet-strength attack raises pet strength by 50% and shows its paid buff alongside hidden summoning bonuses")
	await story.answer(false)
	story.check(story.battle.pet.health == 5 and visual.health_display.value_label.text == "5",
		"The scaled pet immediately loses three HP from strength four minus its defense one")
	await story.answer(false)
	story.check(story.battle.pet.health == 2 and visual.health_display.value_label.text == "2"
		and story.battle.player_health == 5,
		"Pet damage updates the same health display while leaving the protected player untouched")
	await story.answer()
	story.check(not story.skill_card("tactic").disabled and story.battle.pet.health == 2,
		"Recharging the summon offers an upgrade even while the first form is wounded")
	await story.use_skill("tactic")
	rig = visual.visual.get_child(0) as IllustratedRig
	story.check(story.battle.pet.form == 1 and story.battle.pet.health == 3
		and visual.health_display.value_label.text == "3"
		and visual.health_display.tooltip_text == "Здоровье: 3 из 9"
		and rig.artwork.texture == summon.skill.pet.upgrades[0].texture
		and visual.status_effects.is_visible_in_tree()
		and is_equal_approx(story.battle.pet.stat_value(Constants.CombatStat.STRENGTH), 10.5),
		"The real upgrade control changes artwork and HP maximum while preserving wounds and the visible strength buff")
	await story.capture("pet-second-form-with-buff")
	story.check(story.skill_card("tactic").disabled and story.battle.charges[story.skill_card("tactic").slot] == 0,
		"Upgrading spends the summon charge instead of offering another immediate form")
	await story.answer()
	await story.answer(false)
	story.check(story.battle.pet == null and not visual.is_visible_in_tree()
		and story.battle.player_health == 5,
		"The common actor-defeat path hides the pet without transferring excess damage")
	await story.use_skill("tactic")
	rig = visual.visual.get_child(0) as IllustratedRig
	story.check(story.battle.pet.health == 8 and rig.artwork.texture == summon.skill.pet.actor.texture
		and visual.is_visible_in_tree(), "After defeat, the charged summon creates a new pet with the same authored artwork")
	for hit: int in 3:
		await story.answer(false)
	await story.answer(false)
	story.check(story.battle.player_health == 1 and not visual.is_visible_in_tree(),
		"The next enemy action targets the remaining player without reviving the pet visual")


func _check_mixed_attack_without_pet() -> void:
	PD.player.skill_slot("attack").skill = DR.skills["summoner_grove_bond"]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(200)])]))
	for answer: int in 3:
		await story.answer()
	story.check(story.battle.pet == null and not story.skill_card("attack").disabled,
		"The real damaging pet-enhancement card is enabled without a summoned pet")
	await story.use_skill("attack")
	story.check(story.battle.enemy_health[0] == 181 and story.battle.pet == null
		and not story.battle.pet_visual.is_visible_in_tree()
		and (story.last_result.events[0] as BattleSimulationResult.SkillUsed).target_slots == [0],
		"Clicking the mixed card deals its four damage and completes playback without a phantom pet")
	await story.capture("mixed-attack-without-pet")


func _check_final_form_pet_empowerment() -> void:
	var summon: SkillSlotData = PD.player.skill_slot("tactic").duplicate() as SkillSlotData
	summon.skill = DR.skills["summoner_first_helper"]
	summon.threshold = 1
	PD.player.skill_slots[4] = summon
	await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(500, 2)])]))
	for form: int in 3:
		await story.answer()
		await story.use_skill("tactic")
	await story.answer(false)
	await story.answer()
	story.check(story.battle.pet.form == 2 and story.battle.pet.health == 9
		and not story.skill_card("tactic").disabled,
		"A wounded third-form pet keeps its recharged real summon control enabled")
	await story.use_skill("tactic")
	var visual: BattleFighter = story.battle.pet_visual
	var rig: IllustratedRig = visual.visual.get_child(0) as IllustratedRig
	story.check(story.battle.pet.form == 2 and story.battle.pet.health == 9
		and visual.health_display.value_label.text == "9"
		and rig.artwork.texture == summon.skill.pet.upgrades[1].texture
		and story.battle.pet.stat_value(Constants.CombatStat.STRENGTH) == 12.0
		and story.battle.pet.stat_value(Constants.CombatStat.MAGIC) == 12.0
		and story.battle.pet.timed_statuses().size() == 2 and visual.status_effects.is_visible_in_tree(),
		"Final-form playback keeps the same wounded pet and artwork, and shows two actual +50% buffs")
	await story.capture("pet-third-form-empowered")
	await story.answer()
	story.check(story.battle.pet.modifier_turns(Constants.CombatStat.STRENGTH, 1, false) == 1
		and story.battle.pet.modifier_turns(Constants.CombatStat.MAGIC, 1, false) == 1,
		"One real correct answer uses the boosted pet and leaves one turn on both badges")
	await story.answer()
	story.check(story.battle.pet.timed_statuses().is_empty() and not visual.status_effects.is_visible_in_tree()
		and story.battle.pet.stat_value(Constants.CombatStat.STRENGTH) == 8.0
		and story.battle.pet.stat_value(Constants.CombatStat.MAGIC) == 8.0
		and story.battle.pet.health == 9,
		"The second real answer expires both buffs in simulation and presentation without healing the pet")


func _check_enemy_poison() -> void:
	var enemy: EnemyData = StoryBattle.enemy()
	enemy.skills = [StoryBattle.poison_attack()]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
	_observe_particles()
	await story.answer(false)
	story.check(story.battle.player_health == 4 and story.battle.player_poison_turns == 2, "Enemy's skill wounds the player and applies two turns of poison")
	story.check(story.battle_ui.poison_status.is_visible_in_tree() and story.battle_ui.poison_count.text == "2", "HUD shows the actual poison")
	story.check(_particle_spawns.size() == 3
		and _particle_spawns[0]["scene"] == "res://components/effects/particles/projectile_particles.tscn"
		and _particle_spawns[1]["scene"] == "res://components/effects/particles/radial_particles.tscn"
		and _particle_spawns[2]["scene"] == "res://components/effects/particles/rising_particles.tscn"
		and _spawns_with_texture(POISON_BUBBLE).size() == 3,
		"Enemy poison reuses flight, radial hit and rising status motions with the same PNG")
	await story.capture("enemy-poison")
	await story.answer()
	story.check(story.battle.player_health == 3 and story.battle.player_poison_turns == 1, "Poison deals one damage on the following answer")
	await story.answer()
	story.check(story.battle.player_health == 2 and story.battle.player_poison_turns == 0
		and not story.battle_ui.poison_status.visible, "Second poison tick expires the effect and clears its HUD")
	if story.check(_particle_spawns.size() == 11, "Two answers each present one direct hit and one separate poison tick"):
		story.check(_particle_spawns[10]["scene"] == "res://components/effects/particles/radial_particles.tscn"
			and _particle_spawns[10]["texture"] == POISON_BUBBLE,
			"Periodic poison damage is not mistaken for another incoming strike")


func _check_status_uses_authored_particles() -> void:
	var skill: SkillData = StoryBattle.poison_attack()
	var original: SkillEffectData = skill.effects[1]
	var poison: SkillEffectData = original.duplicate() as SkillEffectData
	var radial: PackedScene = load("res://components/effects/particles/radial_particles.tscn") as PackedScene
	poison.particle_scene = radial
	poison.particle_texture = HEAL_LEAF
	skill.effects = [skill.effects[0], poison]
	var enemy: EnemyData = StoryBattle.enemy()
	enemy.skills = [skill]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
	_observe_particles()
	await story.answer(false)
	var applications: Array[Dictionary] = _spawns_with_texture(HEAL_LEAF)
	if not story.check(applications.size() == 1, "A status application creates exactly one particle scene"):
		return
	story.check(applications[0]["scene"] == radial.resource_path
		and applications[0]["texture"] == HEAL_LEAF
		and applications[0]["gpu"] and applications[0]["one_shot"]
		and applications[0]["material"] is ParticleProcessMaterial
		and (applications[0]["material"] as ParticleProcessMaterial).spread == 180.0,
		"Poison uses its authored GPU radial scene and replacement texture, not a kind-based visual")
	story.check(applications[0]["parent"] == story.battle
		and (applications[0]["position"] as Vector2).is_equal_approx(story.battle.player.home_effect_position()),
		"Independent particles belong to the level and appear at the recipient")
	await story.until(_particles_returned, "A one-shot particle scene returns hidden to the pool after emitting")
	await story.answer(false)
	story.check(_spawns_with_texture(HEAL_LEAF).size() == 2, "Another poison application plays again even when its maximum duration stays the same")
	await story.answer()
	story.check(_spawns_with_texture(HEAL_LEAF).size() == 2, "Damage ticks, status expiration and HUD refresh do not replay application particles")
	var untouched: ParticleEffect = radial.instantiate() as ParticleEffect
	var untouched_emitter: GPUParticles2D = untouched.get_node("%Emitter") as GPUParticles2D
	story.check(original.particle_texture == POISON_BUBBLE
		and original.particle_scene != radial and untouched_emitter.texture == HEAL_SPARKLE
		and untouched_emitter.process_material != applications[0]["material"]
		and (untouched_emitter.process_material as ParticleProcessMaterial).spread == 180.0
		and untouched_emitter.amount == 10 and is_equal_approx(untouched_emitter.lifetime, 0.4),
		"Replacing only the texture preserves the scene; Godot isolates its Local to Scene material")
	untouched.free()


func _check_particle_refresh_and_restart() -> void:
	var template: ParticleEffect = load("res://components/effects/particles/rising_particles.tscn").instantiate() as ParticleEffect
	var template_emitter: GPUParticles2D = template.get_node("%Emitter") as GPUParticles2D
	template_emitter.lifetime = 60.0
	var long_particles: PackedScene = PackedScene.new()
	story.check(long_particles.pack(template) == OK, "A local long-lived particle fixture packs without changing shared scenes")
	template.free()
	var buff: SkillEffectData = preload("res://game_data/skill_effect/catalog/summoner_pet_strength_1.tres").duplicate() as SkillEffectData
	buff.target = SkillEffectData.Target.SELF
	buff.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
	buff.magnitude = 0.3
	buff.particle_scene = long_particles
	buff.particle_texture = THORN
	var skill: SkillData = StoryBattle.poison_attack()
	skill.effects = [skill.effects[0], buff]
	var enemy: EnemyData = StoryBattle.enemy()
	enemy.physical_defense = 10
	enemy.skills = [skill]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
	_observe_particles()
	await story.answer(false)
	await story.answer(false)
	var particles: Array[Dictionary] = _spawns_with_texture(THORN)
	story.check(particles.size() == 2
		and (particles[0]["instance"] as WeakRef).get_ref() != null
		and (particles[1]["instance"] as WeakRef).get_ref() != null
		and ((particles[0]["instance"] as WeakRef).get_ref() as ParticleEffect).visible
		and ((particles[1]["instance"] as WeakRef).get_ref() as ParticleEffect).visible
		and (particles[0]["instance"] as WeakRef).get_ref() != (particles[1]["instance"] as WeakRef).get_ref(),
		"Reapplying a helpful modifier plays its configured particles again without replacing the earlier scene")
	var applications: int = 0
	for event: BattleSimulationResult.Event in story.last_result.events:
		if event is BattleSimulationResult.StatusChanged:
			var changed: BattleSimulationResult.StatusChanged = event as BattleSimulationResult.StatusChanged
			if changed.type == Constants.BattleEventType.STATUS_APPLIED and changed.status.data == buff:
				applications += 1
	story.check(applications == 1 and is_equal_approx(story.battle.simulation.snapshot().enemies[0].stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 15.0),
		"The second emission belongs to an independent stacked buff application, capped at +50%")
	await story.click(story.battle_ui.menu_button)
	var pause: BaseDialog = story.battle.dialog_manager.current_dialog
	if not story.check(pause != null and get_tree().paused, "The real pause menu opens while particles are still alive"):
		return
	await story.click(pause.get_node("%RestartButton") as Button)
	await story.battle_idle()
	story.check(_particles_returned() and _spawns_with_texture(THORN).size() == 2
		and story.battle.simulation.snapshot().turn_number == 0,
		"Restart returns every old particle scene to the pool and does not replay discarded statuses")


func _observe_particles() -> void:
	_particle_spawns.clear()
	story.battle.child_entered_tree.connect(_on_particle_spawned)
	for child: Node in story.battle.get_children():
		if child is ParticleEffect:
			_on_particle_spawned(child)


func _spawns_with_texture(texture: Texture2D) -> Array[Dictionary]:
	var matches: Array[Dictionary] = []
	for spawn: Dictionary in _particle_spawns:
		if spawn["texture"] == texture:
			matches.append(spawn)
	return matches


func _check_gpu_attack_and_form_effects() -> void:
	await story.start_battle(StoryBattle.training())
	_observe_particles()
	await story.answer()
	if not story.check(_particle_spawns.size() == 3,
		"An ordinary hit uses the shared directional, radial and directional GPU motions"):
		return
	var fragments: ParticleProcessMaterial = _particle_spawns[2]["material"] as ParticleProcessMaterial
	story.check(_particle_spawns[0]["scene"] == _particle_spawns[2]["scene"]
		and _particle_spawns[1]["scene"] == "res://components/effects/particles/radial_particles.tscn"
		and _particle_spawns[0]["count"] == 10 and _particle_spawns[1]["count"] == 10
		and _particle_spawns[2]["count"] == 10 and fragments != null,
		"Approach and fragments reuse one saved cone scene; the hit reuses the radial scene")
	story.check(DR.skills["warrior_strike"].effect_type == Constants.SkillEffectType.IMPACT
		and _particle_spawns[1]["texture"] == IMPACT
		and _particle_spawns[2]["texture"] == SPEED_STREAK,
		"A plain hit uses an impact flash and streak fragments, never the default lightning texture")
	story.check(DR.skills["mage_lightning"].effect_type == Constants.SkillEffectType.LIGHTNING
		and DR.skills["mage_lightning"].cast_texture == LIGHTNING,
		"Explicit lightning keeps its serialized effect type and lightning artwork")
	var player_contact: Vector2 = _particle_spawns[2]["player_impact"]
	var enemy_contact: Vector2 = _particle_spawns[2]["enemy_impact"]
	var heading: float = _particle_spawns[2]["rotation"]
	story.check((_particle_spawns[1]["position"] as Vector2).is_equal_approx(_particle_spawns[1]["enemy_level_impact"])
		and (_particle_spawns[2]["position"] as Vector2).is_equal_approx(_particle_spawns[2]["enemy_level_impact"])
		and player_contact.x > story.battle.player.home_effect_position().x,
		"The flash and fragments start at the victim only after the attacker reaches contact")
	var ordinary: SkillData = DR.skills["warrior_strike"]
	var authored_fragments: ParticleEffect = ordinary.after_hit_scene.instantiate() as ParticleEffect
	var authored_emitter: GPUParticles2D = authored_fragments.get_node("%Emitter") as GPUParticles2D
	story.check(fragments != authored_emitter.process_material
		and authored_emitter.amount == 10
		and fragments.direction == Vector3.RIGHT and not _particle_spawns[2]["local_coords"],
		"The saved emitter owns its count and native settings; world-space gravity stays downward")
	authored_fragments.free()
	story.check(is_zero_approx(angle_difference(heading, (enemy_contact - player_contact).angle())) and cos(heading) > 0.0
		and fragments.spread < 90.0 and fragments.particle_flag_align_y
		and fragments.initial_velocity_min == 340.0 and fragments.initial_velocity_max == 700.0
		and fragments.color_ramp.gradient.get_color(0).a == 1.0,
		"Fragments immediately fly away from the attacker in a forward-facing cone")
	await story.answer(false)
	if not story.check(_particle_spawns.size() == 6, "An enemy melee counter also creates an approach, flash and fragment cone"):
		return
	player_contact = _particle_spawns[5]["player_impact"]
	enemy_contact = _particle_spawns[5]["enemy_impact"]
	heading = _particle_spawns[5]["rotation"]
	story.check((_particle_spawns[5]["position"] as Vector2).is_equal_approx(_particle_spawns[5]["player_level_impact"])
		and is_zero_approx(angle_difference(heading, (player_contact - enemy_contact).angle())) and cos(heading) < 0.0
		and _particle_spawns[4]["texture"] == IMPACT,
		"Counterattack fragments originate at the player and reverse with the incoming strike")
	var source: ParticleEffect = ordinary.hit_scene.instantiate() as ParticleEffect
	var source_emitter: GPUParticles2D = source.get_node("%Emitter") as GPUParticles2D
	story.check(source_emitter.process_material != _particle_spawns[1]["material"]
		and (source_emitter.process_material as ParticleProcessMaterial).direction == Vector3.RIGHT,
		"Placing emitters leaves their scene's authored native motion unchanged")
	source.free()
	for spawn: Dictionary in _particle_spawns:
		story.check(spawn["gpu"] and spawn["one_shot"] and spawn["parent"] == story.battle
			and (spawn["material"] is ShaderMaterial or spawn["material"] is ParticleProcessMaterial),
			"Every attack or form particle uses an independent one-shot GPU scene under the level")
	if DisplayServer.get_name() != "headless":
		# Fast playback can finish in the frame that starts a real-time hit-stop.
		# Compensate the stable story speed, not its temporary slowed value.
		await story.until(func() -> bool: return not story.battle.hit_stop.active,
			"Hit-stop recovers before isolated GPU sampling")
		var viewport: SubViewport = SubViewport.new()
		viewport.size = Vector2i(512, 512)
		viewport.transparent_bg = true
		viewport.world_2d = World2D.new()
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(viewport)
		var rendered: ParticleEffect = load("res://components/effects/particles/radial_particles.tscn").instantiate() as ParticleEffect
		viewport.add_child(rendered)
		rendered.emitter.speed_scale = 1.0 / Engine.time_scale
		rendered.global_position = Vector2(256, 256)
		var rendered_data: ParticleEffectData = ParticleEffectData.new()
		rendered_data.texture = IMPACT
		rendered.play(rendered_data)
		await story.frames(3)
		# An occluded macOS window may stop the automatic render loop. Supply a GPU
		# frame step explicitly instead of drawing a zero-time particle frame.
		RenderingServer.force_draw(false, 0.06)
		await story.until(func() -> bool: return viewport.get_texture().get_image().get_used_rect().has_area(),
			"The isolated GPU viewport finishes its first visible emission", 1.0)
		var initial: Rect2i = viewport.get_texture().get_image().get_used_rect()
		await get_tree().create_timer(0.12, true, false, true).timeout
		RenderingServer.force_draw(false, 0.12)
		var expanded: Rect2i = viewport.get_texture().get_image().get_used_rect()
		story.check(initial.has_area() and expanded.has_area() and Vector2(expanded.size).length() > Vector2(initial.size).length(),
			"Rendered pixels confirm GPU expansion: %s -> %s" % [initial, expanded])
		viewport.queue_free()
		await _check_rendered_hit_directions()
	await story.until(_particles_returned, "GPU emitters return hidden after completion or cancellation")
	story.check(_particle_spawns.size() == 6, "Attack presentation creates no fabricated status application")


func _check_phase_particle_scenes() -> void:
	var boss: EnemyData = DR.enemies["forest_boss"].duplicate() as EnemyData
	var next_form: EnemyData = DR.enemies["forest_phase_2"].duplicate() as EnemyData
	var helper: EnemyData = StoryBattle.enemy(10)
	boss.max_health = 5
	next_form.max_health = 20
	boss.skills = [DR.skills["warrior_strike"]]
	boss.physical_defense = 0
	boss.arrival_particle = HEAL_LEAF
	next_form.skills = [DR.skills["warrior_strike"]]
	next_form.arrival_particle = HEAL_SPARKLE
	await story.start_battle(StoryBattle.level([StoryBattle.wave([boss]), StoryBattle.wave([next_form, helper])]))
	_observe_particles()
	await story.answer()
	var form_count: int = 0
	var flight_count: int = 0
	for spawn: Dictionary in _particle_spawns:
		var path: String = spawn["scene"]
		if path == "res://components/effects/particles/rising_particles.tscn":
			form_count += 1
			story.check(spawn["texture"] == HEAL_SPARKLE and is_equal_approx(spawn["duration"], 0.6)
				and spawn["gpu"] and spawn["one_shot"] and spawn["parent"] == story.battle,
				"A real next boss wave uses the incoming form's authored GPU arrival particles")
		elif path == "res://components/effects/particles/projectile_particles.tscn":
			flight_count += 1
	story.check(form_count == 1 and flight_count == 0 and story.battle.alive_count() == 2
		and story.battle.wave_index == 1,
		"The next wave contains its ordinary guard without fabricated summon projectiles")
	await story.until(_particles_returned, "Arrival emitters return every layer after playback")
	story.check(story.battle.state == Constants.BattleState.AWAITING_ANSWER,
		"Wave arrival particles leave battle input available after event playback")


func _check_skill_particle_stages() -> void:
	var skill: SkillData = DR.skills["mage_fireball"]
	await _prepare_particle_skill(skill)
	await story.use_skill("attack")
	if not story.check(_particle_spawns.size() == 4, "Fireball presents three skill stages and one actual burn application"):
		return
	var cast: ShaderMaterial = _particle_spawns[0]["material"] as ShaderMaterial
	story.check(_particle_spawns[0]["scene"] == skill.cast_scene.resource_path
		and _particle_spawns[1]["scene"] == skill.hit_scene.resource_path
		and _particle_spawns[2]["scene"] == skill.after_hit_scene.resource_path
		and _particle_spawns[0]["texture"] == FLAME and _particle_spawns[0]["count"] == 7
		and cast.get_shader_parameter("lightning") == false
		and cast.get_shader_parameter("trail_spacing") == 18.0,
		"Fireball reuses the shared GPU flight scene with trailing flame PNGs")
	story.check(_particle_spawns[1]["texture"] == skill.hit_texture
		and _particle_spawns[2]["texture"] == skill.after_hit_texture
		and _particle_spawns[1]["material"] is ParticleProcessMaterial
		and _particle_spawns[2]["material"] is ParticleProcessMaterial
		and _particle_spawns[3]["scene"] == "res://components/effects/particles/rising_particles.tscn"
		and _particle_spawns[3]["texture"] == FLAME
		and _particle_spawns[0]["presented_enemy_health"] == 45 and _particle_spawns[1]["presented_enemy_health"] == 45
		and story.battle.enemy_health[0] == 39,
		"Contact and residual particles start at the real impact event, before its health update")
	story.check((_particle_spawns[0]["shader_origin"] as Vector2).is_equal_approx(story.battle.player.home_effect_position())
		and (_particle_spawns[0]["shader_target"] as Vector2).is_equal_approx(story.battle.enemies[0].home_effect_position())
		and (_particle_spawns[1]["position"] as Vector2).is_equal_approx(_particle_spawns[1]["enemy_level_impact"]),
		"Flight receives source and target; hit particles are placed on the recipient")
	await story.until(_particles_returned, "All three skill stages return their independent GPU emitters")


func _check_independent_particle_settings() -> void:
	var skill: SkillData = DR.skills["mage_fireball"].duplicate() as SkillData
	var scene: PackedScene = load("res://components/effects/particles/radial_particles.tscn") as PackedScene
	var template: ParticleEffect = scene.instantiate() as ParticleEffect
	var template_emitter: GPUParticles2D = template.get_node("%Emitter") as GPUParticles2D
	var material: ParticleProcessMaterial = template_emitter.process_material as ParticleProcessMaterial
	skill.cast_scene = scene
	skill.hit_scene = scene
	skill.after_hit_scene = scene
	skill.cast_texture = HEAL_SPARKLE
	skill.hit_texture = ICE_SHARD
	skill.after_hit_texture = THORN
	await _prepare_particle_skill(skill)
	await story.use_skill("attack")
	if not story.check(_particle_spawns.size() == 4, "All three stages reuse one saved scene; burn retains its separate application"):
		template.free()
		return
	var textures: Array[Texture2D] = [HEAL_SPARKLE, ICE_SHARD, THORN]
	for index: int in 3:
		var spawn: Dictionary = _particle_spawns[index]
		story.check(spawn["texture"] == textures[index] and spawn["count"] == template_emitter.amount
			and is_equal_approx(spawn["duration"], template_emitter.lifetime)
			and spawn["material"] != material
			and (spawn["material"] as ParticleProcessMaterial).direction == material.direction,
			"Stage %d changes only its texture and retains the scene's authored emission settings" % index)
	story.check((_particle_spawns[1]["instance"] as WeakRef).get_ref()
		!= (_particle_spawns[2]["instance"] as WeakRef).get_ref()
		and template_emitter.texture != THORN and template_emitter.texture != ICE_SHARD
		and material.direction == Vector3.RIGHT,
		"Overlapping hit and after-hit emissions are independent nodes without mutating their shared scene")
	template.free()
	await story.until(_particles_returned, "Reused native stages return hidden after playback")


func _check_disabled_particle_stages() -> void:
	var skill: SkillData = DR.skills["mage_fireball"].duplicate() as SkillData
	skill.cast_scene = null
	skill.after_hit_scene = null
	var template: ParticleEffect = skill.hit_scene.instantiate() as ParticleEffect
	var template_emitter: GPUParticles2D = template.get_node("%Emitter") as GPUParticles2D
	var default_texture: Texture2D = template_emitter.texture
	template.free()
	skill.hit_texture = null
	await _prepare_particle_skill(skill)
	await story.use_skill("attack")
	story.check(_particle_spawns.size() == 2 and _particle_spawns[0]["texture"] == default_texture
		and _particle_spawns[1]["scene"] == "res://components/effects/particles/rising_particles.tscn"
		and _particle_spawns[1]["texture"] == FLAME,
		"Empty scenes disable stages; an empty texture keeps the selected scene's authored PNG")
	story.check(story.battle.enemy_health[0] == 39 and story.battle.enemy_burn_turns[0] == 2,
		"Disabling particle stages leaves skill damage and statuses unchanged")


func _check_residual_outlives_action() -> void:
	var skill: SkillData = DR.skills["mage_fireball"].duplicate() as SkillData
	var template: ParticleEffect = load("res://components/effects/particles/rising_particles.tscn").instantiate() as ParticleEffect
	# Leave a clear margin for the fixture's accelerated frames after playback.
	# This is authored once into a local scene before the action, not at launch.
	var template_emitter: GPUParticles2D = template.get_node("%Emitter") as GPUParticles2D
	template_emitter.lifetime = 4.0
	var residual: PackedScene = PackedScene.new()
	story.check(residual.pack(template) == OK, "A local residual scene packs without editing shared effect settings")
	template.free()
	skill.after_hit_scene = residual
	skill.after_hit_texture = HEAL_SPARKLE
	await _prepare_particle_skill(skill)
	await story.use_skill("attack")
	if not story.check(_particle_spawns.size() == 4, "A skill can select a longer residual fixture without changing burn application"):
		return
	story.check(is_equal_approx(_particle_spawns[2]["duration"], 4.0)
		and (_particle_spawns[2]["instance"] as WeakRef).get_ref() != null
		and ((_particle_spawns[2]["instance"] as WeakRef).get_ref() as ParticleEffect).visible
		and story.battle.state == Constants.BattleState.AWAITING_ANSWER
		and not story.battle_ui.answers.buttons[0].disabled,
		"Battle input unlocks while the residual emitter is still alive; its lifetime adds no action pause")
	await story.until(_particles_returned, "The longer residual emitter returns independently of action playback")


func _check_lightning_particle_path() -> void:
	var skill: SkillData = DR.skills["mage_lightning"]
	var template: ParticleEffect = skill.cast_scene.instantiate() as ParticleEffect
	var template_emitter: GPUParticles2D = template.get_node("%Emitter") as GPUParticles2D
	var authored_material: ShaderMaterial = template_emitter.process_material as ShaderMaterial
	var authored_target: Variant = authored_material.get_shader_parameter("target")
	await _prepare_particle_skill(skill)
	await story.use_skill("attack")
	if not story.check(_particle_spawns.size() == 2, "Lightning uses the common cast and hit emitter with no residual stage"):
		template.free()
		return
	var motion: ShaderMaterial = _particle_spawns[0]["material"] as ShaderMaterial
	var target: Vector2 = story.battle.enemies[0].home_effect_position()
	var start: Vector2 = Vector2(target.x - 65, 270)
	story.check(motion.get_shader_parameter("lightning") == true
		and motion.get_shader_parameter("source_offset") == Vector2(-65, 0)
		and motion.get_shader_parameter("source_y") == 270.0
		and _particle_spawns[0]["count"] == template_emitter.amount
		and motion.get_shader_parameter("particle_count") == template_emitter.amount
		and template_emitter.amount >= maxi(2, ceili(start.distance_to(target) / 60.0))
		and _particle_spawns[0]["texture"] == LIGHTNING,
		"Lightning keeps saved GPU capacity while its shader fills the overhead path at the authored spacing")
	story.check(motion != authored_material and authored_material.get_shader_parameter("target") == authored_target,
		"Placing lightning never writes actor positions back into the authored material")
	template.free()


func _check_freeze_particle_targets() -> void:
	var skill: SkillData = DR.skills["common_frozen_time"]
	await _prepare_particle_skill(skill, "support")
	await story.use_skill("support")
	if not story.check(_particle_spawns.size() == 4, "Freeze presents three skill stages and its status through shared motions"):
		return
	story.check(_particle_spawns[1]["texture"] == ICE_SHARD
		and (_particle_spawns[1]["position"] as Vector2).is_equal_approx(_particle_spawns[1]["enemy_level_impact"])
		and _particle_spawns[3]["texture"] == ICE_SHARD
		and (_particle_spawns[3]["position"] as Vector2).is_equal_approx(_particle_spawns[3]["enemy_level_impact"])
		and story.battle.freeze_charges == 1,
		"A self-protecting freeze keeps its mechanics while placing ice on opponents, not the caster")


func _prepare_particle_skill(skill: SkillData, slot_id: String = "attack") -> void:
	var original: SkillSlotData = PD.player.skill_slot(slot_id)
	var slot: SkillSlotData = original.duplicate() as SkillSlotData
	slot.skill = skill
	slot.threshold = 1
	PD.player.skill_slots[PD.player.skill_slots.find(original)] = slot
	await story.start_battle(StoryBattle.training())
	_observe_particles()
	await story.answer(slot.trigger != Constants.SkillTrigger.MISTAKE_CHARGE)
	_particle_spawns.clear()


func _check_rendered_hit_directions() -> void:
	var views: Array[SubViewport] = []
	for heading: float in [0.0, PI]:
		var viewport: SubViewport = SubViewport.new()
		viewport.size = Vector2i(768, 512)
		viewport.transparent_bg = true
		viewport.world_2d = World2D.new()
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(viewport)
		views.append(viewport)
		var particles: ParticleEffect = DR.skills["warrior_strike"].after_hit_scene.instantiate() as ParticleEffect
		viewport.add_child(particles)
		particles.emitter.speed_scale = 1.0 / Engine.time_scale
		particles.global_position = Vector2(384, 256)
		var data: ParticleEffectData = ParticleEffectData.new()
		data.texture = SPEED_STREAK
		data.target = Vector2(384, 256) + Vector2.from_angle(heading) * 100
		particles.play(data)
	await story.frames(3)
	RenderingServer.force_draw(false, 0.06)
	await story.until(func() -> bool: return (views[0].get_texture().get_image().get_used_rect().has_area()
		and views[1].get_texture().get_image().get_used_rect().has_area()),
		"Both isolated GPU cones finish their first visible emission", 1.0)
	var right_start: Rect2i = views[0].get_texture().get_image().get_used_rect()
	var left_start: Rect2i = views[1].get_texture().get_image().get_used_rect()
	await get_tree().create_timer(0.12, true, false, true).timeout
	RenderingServer.force_draw(false, 0.12)
	var right_end: Rect2i = views[0].get_texture().get_image().get_used_rect()
	var left_end: Rect2i = views[1].get_texture().get_image().get_used_rect()
	story.check(right_start.has_area() and right_end.has_area()
		and right_end.position.x > right_start.position.x and right_end.get_center().x > 384,
		"Rendered fragments move forwards past the victim: %s -> %s" % [right_start, right_end])
	story.check(left_start.has_area() and left_end.has_area()
		and left_end.end.x < left_start.end.x and left_end.get_center().x < 384,
		"Rendered fragments reverse for an incoming hit: %s -> %s" % [left_start, left_end])
	for viewport: SubViewport in views:
		viewport.queue_free()


func _particles_returned() -> bool:
	for spawn: Dictionary in _particle_spawns:
		var instance: WeakRef = spawn["instance"] as WeakRef
		var particles: ParticleEffect = instance.get_ref() as ParticleEffect
		if particles != null and (particles.visible or particles.process_mode != Node.PROCESS_MODE_DISABLED):
			return false
	return true


func _check_shield_absorbs_hit() -> void:
	PD.player.skill_slot("support").skill = DR.skills["common_shield"]
	story.check(DR.skills["common_shield"].effect_type == Constants.SkillEffectType.SHIELD,
		"The shield Resource selects the shield effect type")
	await story.start_battle(StoryBattle.training())
	_observe_particles()
	for answer: int in 3:
		await story.answer(false)
	await story.use_skill("support")
	story.check(story.battle.shield == 1, "Charged support prepares one fully blocked attack")
	await story.answer(false)
	story.check(story.battle.player_health == 2 and story.battle.shield == 0, "Shield completely blocks the next mistake's attack and is consumed")
	var absorbed: BattleSimulationResult.DamageAbsorbed = story.last_result.events[1] as BattleSimulationResult.DamageAbsorbed
	story.check(absorbed != null and absorbed.slot == Constants.BATTLE_PLAYER_SLOT and absorbed.amount == 1,
		"The level receives the simulation's absorbed-hit event")
	story.check(_particle_spawns.size() == 15, "Four enemy actions, shield stages and its authored application create exactly fifteen emitters")


func _check_freeze_stops_enemy() -> void:
	PD.player.skill_slot("support").skill = DR.skills["common_frozen_time"]
	await story.start_battle(StoryBattle.training())
	story.check(DR.skills["common_frozen_time"].effect_type == Constants.SkillEffectType.ICE
		and DR.skills["common_frozen_time"].hit_texture == ICE_SHARD,
		"The ice Resource selects the ice effect type and its particles")
	_observe_particles()
	for mistake: int in 3:
		await story.answer(false)
	await story.use_skill("support")
	story.check(story.battle.freeze_charges == 1, "The assigned freeze card prepares its one paid cancelled action")
	var ice: Array[Dictionary] = _spawns_with_texture(ICE_SHARD)
	story.check(ice.size() == 2
		and (ice[0]["position"] as Vector2).is_equal_approx(ice[0]["enemy_level_impact"])
		and (ice[1]["position"] as Vector2).is_equal_approx(ice[1]["enemy_level_impact"]),
		"The freeze Resource places its shared particles on opponents rather than its protected recipient")
	await story.answer(false)
	story.check(story.battle.player_health == 2 and story.battle.freeze_charges == 0, "Freeze cancels the next counterattack and spends one charge")
	var blocked: BattleSimulationResult.ActionBlocked = story.last_result.events[0] as BattleSimulationResult.ActionBlocked
	story.check(blocked != null and blocked.cause == SkillEffectData.Kind.FREEZE,
		"The level receives a frozen-action event from the simulation")


func _check_next_wave_keeps_health() -> void:
	var data: CampaignLevelData = StoryBattle.level([
		StoryBattle.wave([StoryBattle.enemy(5)]), StoryBattle.wave([StoryBattle.enemy(10)])])
	await story.start_battle(data)
	await story.answer(false)
	await story.answer()
	story.check(story.battle.wave_index == 1 and story.battle.waves_completed == 1, "Defeating the first wave advances to the second")
	story.check(story.battle.enemy_health[0] == 10 and story.battle.player_health == 4, "New wave brings fresh enemies but does not heal the player")
	story.check(story.result_dialog() == null, "Intermediate wave does not show a victory result")
	var visual: BattleFighter = story.battle.get_node("%Enemy1") as BattleFighter
	story.check(visual.is_visible_in_tree() and is_equal_approx(visual.visual.modulate.a, 1.0),
		"A new wave reuses the defeated enemy slot without retaining its hidden state")
	await story.capture("second-wave")


func _check_boss_changes_form() -> void:
	var boss: EnemyData = DR.enemies["forest_boss"].duplicate() as EnemyData
	var second: EnemyData = DR.enemies["forest_phase_2"].duplicate() as EnemyData
	var third: EnemyData = DR.enemies["forest_phase_3"].duplicate() as EnemyData
	second.aura = DR.enemies["district_phase_3"].aura
	for form: EnemyData in [boss, second, third]:
		form.max_health = 5
		form.physical_defense = 0
		form.strength = 1
		form.skills = [DR.skills["warrior_strike"]]
	await story.start_battle(StoryBattle.level([
		StoryBattle.wave([boss]), StoryBattle.wave([second]), StoryBattle.wave([third])]))
	story.check(story.battle_ui.battle_progress.total == 3, "The boss HUD displays three real wave marks")
	var slot: int = story.enemy_slot("forest_boss")
	if not story.check(slot >= 0, "Boss is present in the battle"):
		return
	var visual: BattleFighter = story.battle.enemies[slot]
	story.check(not visual.aura.visible, "The first boss form has no aura when none is authored")
	await story.answer(false)
	await story.answer()
	var current: EnemyData = story.battle.enemy_data(slot)
	story.check(current != null and current.id == "forest_phase_2"
		and story.battle.player_health == 4 and story.battle.wave_index == 1,
		"First defeat starts the second wave without healing the player")
	story.check(story.battle.enemy_money_earned == 0 and story.result_dialog() == null, "Intermediate form gives neither final bounty nor victory")
	story.check(visual.is_visible_in_tree() and is_equal_approx(visual.visual.modulate.a, 1.0),
		"The boss's next form remains fully visible")
	story.check(visual.aura.is_visible_in_tree() and visual.aura.shape.texture == second.aura.texture,
		"The incoming form activates its own data-selected aura")
	await story.capture("boss-second-form")
	await story.answer()
	current = story.battle.enemy_data(slot)
	story.check(current != null and current.id == "forest_phase_3"
		and story.battle.player_health == 4 and story.battle.wave_index == 2,
		"Second defeat starts the third wave without healing")
	story.check(not visual.aura.visible, "Changing to a form without an aura clears the previous form's effect")
	await story.answer()
	story.check(story.battle.state == Constants.BattleState.VICTORY and story.result_dialog() != null, "Only defeating the final form completes the battle")
	story.check(story.battle.enemy_money_earned == third.money_reward, "Only the last form gives the boss bounty")
	var rig: IllustratedRig = visual.visual.get_child(0) as IllustratedRig
	story.check(visual.is_visible_in_tree() and rig.artwork.texture == third.defeated_texture
		and not visual.health_display.is_visible_in_tree(), "The final defeated boss remains behind the result dialog")
	await story.capture("boss-final-defeated")


func _check_defeat_and_retry() -> void:
	await story.open_map()
	await story.select_level("forest_nouns")
	await story.play_selected()
	for answer: int in 4:
		await story.answer(false)
	story.check(story.battle.state == Constants.BattleState.DEFEAT and story.battle.player_health == 0, "Lethal counterattack ends the attempt in defeat")
	story.check(story.battle.reward.stars == 0 and PD.campaign.level_ratings.get("forest_nouns", 0) == 0
		and not PD.campaign.is_level_unlocked("forest_adjectives"), "Defeat does not mark the lesson complete or open the next lesson")
	await story.capture("defeat")
	var attempt: BattleSimulation = story.battle.simulation
	var result: BattleResultDialog = story.result_dialog()
	await story.click(result.retry_button)
	await story.battle_idle()
	story.check(story.battle.simulation != attempt and story.battle.player_health == 5, "Retry starts a new simulation at full initial health")
	story.check(story.battle.turns == 0 and story.battle.simulation.snapshot().turn_number == 0
		and story.battle.pet == null and story.battle.charges == [0, 0, 0, 0, 0], "Retry carries over no turns, charges, pet or applied skills")
	story.check(not get_tree().paused and story.result_dialog() == null, "Retry dismisses the result modal and unlocks play")


func _check_skill_preserves_status_timers() -> void:
	var support: SkillSlotData = PD.player.skill_slot("support").duplicate() as SkillSlotData
	support.skill = DR.skills["common_heal"]
	support.threshold = 1
	PD.player.skill_slots[2] = support
	var enemy: EnemyData = StoryBattle.enemy()
	enemy.skills = [StoryBattle.poison_attack()]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
	await story.answer(false)
	var question: LearningQuestion = story.battle.question
	var card: BattleSkillCard = story.skill_card("support")
	story.check(not card.disabled and story.battle.player_health == 4 and story.battle.player_poison_turns == 2,
		"The enemy poisons the player and readies the prepared support card")
	story.press(card)
	story.check(story.battle.state == Constants.BattleState.RESOLVING
		and story.battle.simulation.snapshot().turn_number == 2,
		"The entire skill turn is computed while its animation is still running")
	story.check(story.battle_ui.answers.buttons[0].disabled and card.disabled,
		"Answers and skills remain locked during event playback")
	var result: BattleSimulationResult = story.last_result
	var healing: BattleSimulationResult.HealthChanged = result.events[1] as BattleSimulationResult.HealthChanged
	story.check(healing != null and healing.previous_health == 4 and healing.health == 5
		and healing.cause == SkillEffectData.Kind.HEAL and result.events.size() == 2,
		"The level receives only the selected skill and its healing event, without an unrelated poison tick")
	story.press(story.battle_ui.answers.buttons[0])
	story.check(story.battle.simulation.snapshot().turn_number == 2,
		"A second click during playback cannot execute another simulation turn")
	await story.capture("skill-healing-playback")
	await story.battle_idle()
	story.check(story.battle.player_health == 5 and story.battle.player_poison_turns == 2
		and story.battle.turns == 1 and story.battle.question == question,
		"A support skill neither ticks poison nor answers or replaces the question")
	story.check(story.battle_ui.panda_data.health == 5 and story.battle_ui.poison_count.text == "2",
		"The HUD shows the healed HP and unchanged poison duration")
	story.check(not story.battle.hint_visible, "A healing card does not bundle a free hint")
	await story.capture("skill-poison-and-heal")
	await story.answer()
	story.check(story.battle.player_health == 4 and story.battle.player_poison_turns == 1
		and not story.battle.hint_visible,
		"The next ordinary player attack triggers the first poison tick without adding an unpaid hint")
	await story.answer()
	story.check(not story.battle.hint_visible and story.battle.player_health == 3 and story.battle.player_poison_turns == 0,
		"The second ordinary player attack triggers the final poison tick and clears its duration")
	await story.answer()
	story.check(not story.battle.hint_visible and story.battle.player_health == 3,
		"Later ordinary player attacks have no hint or poison damage")


func _check_hint_one_question() -> void:
	var hint: SkillEffectData = SkillEffectData.new()
	hint.id = "fixture_hint"
	hint.display_name = "Подсказка"
	hint.kind = SkillEffectData.Kind.HINT
	hint.target = SkillEffectData.Target.SELF
	hint.duration = 1
	var skill: SkillData = DR.skills["common_heal"].duplicate() as SkillData
	skill.id = "fixture_hint_skill"
	skill.effects = [hint]
	PD.player.skill_slot("support").skill = skill
	await story.start_battle(StoryBattle.training())
	for mistake: int in 3:
		await story.answer(false)
	await story.use_skill("support")
	story.check(story.battle.hint_visible and story.battle.player_health == 2
		and story.battle.simulation.snapshot().player.status_turns(SkillEffectData.Kind.HINT) == 0,
		"A paid hint reveals the current answer once without bundling healing")
	await story.answer()
	story.check(not story.battle.hint_visible and story.battle.player_health == 2,
		"The next question receives no second unpaid hint")


func _check_restart_during_action() -> void:
	await story.start_battle(StoryBattle.training())
	var attempt: BattleSimulation = story.battle.simulation
	var correct: int = story.battle.correct_slot
	story.press(story.battle_ui.answers.buttons[correct])
	story.check(story.battle.state == Constants.BattleState.RESOLVING
		and attempt.snapshot().enemies[0].health == 45,
		"The answer is already simulated while its attack is being displayed")
	story.press(story.battle_ui.menu_button)
	await story.frames()
	var pause: BaseDialog = story.battle.dialog_manager.current_dialog
	if not story.check(pause != null and get_tree().paused, "The real pause menu interrupts attack playback"):
		return
	await story.click(pause.get_node("%RestartButton") as Button)
	await story.battle_idle()
	story.check(story.battle.simulation != attempt and story.battle.simulation.snapshot().turn_number == 0
		and story.battle.enemy_health[0] == 50 and story.battle.turns == 0,
		"Restart cancels old animation and creates a fresh simulation")
	await story.answer()
	story.check(story.battle.simulation.snapshot().turn_number == 1 and story.battle.enemy_health[0] == 45
		and attempt.snapshot().turn_number == 1 and attempt.snapshot().enemies[0].health == 45,
		"The new answer runs once; discarded playback cannot advance either simulation")
	await story.capture("restart-during-action")
