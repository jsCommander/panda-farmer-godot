extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- State ---

var _particle_spawns: Array[Dictionary] = []
var _trajectory_spawns: Array[Dictionary] = []

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Handlers ---

func _on_particle_spawned(child: Node) -> void:
	if child is ParticleEffect:
		var particles: ParticleEffect = child as ParticleEffect
		var spawn: Dictionary = {"scene": particles.scene_file_path, "texture": particles.texture,
			"parent": particles.get_parent(), "position": particles.position, "instance": weakref(particles),
			"gpu": particles is GPUParticles2D, "material": particles.process_material,
			"count": particles.amount, "duration": particles.lifetime, "one_shot": particles.one_shot}
		if particles.scene_file_path == BattleParticleArt.TRAJECTORY_SCENE:
			_trajectory_spawns.append(spawn)
		else:
			_particle_spawns.append(spawn)

# --- Private ---

func _run() -> void:
	await story.reset_case("correct_answer")
	await _check_correct_answer()
	await story.reset_case("wrong_answer")
	await _check_wrong_answer()
	await story.reset_case("defeated_enemy_disappears")
	await _check_defeated_enemy_disappears()
	await story.reset_case("use_charged_skill")
	await _check_use_charged_skill()
	await story.reset_case("summon_pet")
	await _check_summon_pet()
	await story.reset_case("pet_takes_hit")
	await _check_pet_takes_hit()
	await story.reset_case("pet_forms_and_statuses")
	await _check_pet_forms_and_statuses()
	await story.reset_case("enemy_poison")
	await _check_enemy_poison()
	await story.reset_case("status_uses_authored_particles")
	await _check_status_uses_authored_particles()
	await story.reset_case("particle_refresh_and_restart")
	await _check_particle_refresh_and_restart()
	await story.reset_case("gpu_attack_and_form_effects")
	await _check_gpu_attack_and_form_effects()
	await story.reset_case("shield_absorbs_hit")
	await _check_shield_absorbs_hit()
	await story.reset_case("freeze_stops_enemy")
	await _check_freeze_stops_enemy()
	await story.reset_case("next_wave_keeps_health")
	await _check_next_wave_keeps_health()
	await story.reset_case("boss_changes_form")
	await _check_boss_changes_form()
	await story.reset_case("enemy_summons_helpers")
	await _check_enemy_summons_helpers()
	await story.reset_case("defeat_and_retry")
	await _check_defeat_and_retry()
	await story.reset_case("skill_ticks_statuses")
	await _check_skill_ticks_statuses()
	await story.reset_case("restart_during_action")
	await _check_restart_during_action()
	_particle_spawns.clear()
	_trajectory_spawns.clear()
	await story.finish()


func _check_correct_answer() -> void:
	await story.start_battle(StoryBattle.training())
	await story.answer()
	story.check(story.battle.enemy_health[0] == 45, "Correct answer deals the player's five damage to the 50-HP enemy")
	story.check(story.battle.player_health == 5 and story.battle.correct_answers == 1, "A correct answer does not cause an enemy counterattack")
	story.check(not story.battle_ui.answers.buttons[0].disabled, "Answer controls unlock for the next question")
	story.check(story.battle.player.shadow.scale == Vector2(1, 0.25)
		and story.battle.enemies[0].shadow.scale == Vector2(1, 0.25),
		"Ordinary fighters keep the scene's authored flattened ground shadows")
	await story.capture("after-correct-answer")


func _check_wrong_answer() -> void:
	await story.start_battle(StoryBattle.training())
	await story.answer(false)
	story.check(story.battle.player_health == 4, "Enemy answers a mistake with one damage")
	story.check(story.battle.enemy_health[0] == 50 and story.battle.correct_answers == 0, "An incorrect answer does not hurt the enemy or count as correct")
	story.check(not story.battle_ui.answers.buttons[0].disabled, "Player can continue answering after the counterattack")


func _check_defeated_enemy_disappears() -> void:
	await story.start_battle(StoryBattle.level([
		StoryBattle.wave([StoryBattle.enemy(5), StoryBattle.enemy(10)])]))
	var first: BattleFighter = story.battle.get_node("%Enemy1") as BattleFighter
	var second: BattleFighter = story.battle.get_node("%Enemy2") as BattleFighter
	await story.answer()
	story.check(story.battle.enemy_health[0] == 0 and story.battle.enemy_health[1] == 10
		and story.battle.state == Constants.BattleState.AWAITING_ANSWER,
		"One enemy is defeated while the other keeps the same wave running")
	story.check(not first.is_visible_in_tree() and not first.health_display.is_visible_in_tree()
		and not first.clickable.input_pickable,
		"A defeated enemy and its overhead disappear instead of remaining translucent")
	story.check(second.is_visible_in_tree() and is_equal_approx(second.visual.modulate.a, 1.0),
		"The living enemy stays fully visible")
	await story.answer()
	story.check(story.battle.enemy_health[1] == 5 and not first.is_visible_in_tree(),
		"The next attack targets the survivor without showing the defeated enemy again")
	await story.answer()
	story.check(story.battle.state == Constants.BattleState.VICTORY
		and not first.is_visible_in_tree() and not second.is_visible_in_tree(),
		"The final defeated enemy also disappears before the victory dialog")
	await story.click(story.result_dialog().retry_button)
	await story.battle_idle()
	story.check(story.battle.enemy_health[0] == 5 and story.battle.enemy_health[1] == 10
		and first.is_visible_in_tree() and second.is_visible_in_tree()
		and is_equal_approx(first.visual.modulate.a, 1.0) and is_equal_approx(second.visual.modulate.a, 1.0),
		"Retry restores both enemy slots with full opacity")


func _check_use_charged_skill() -> void:
	await story.start_battle(StoryBattle.training())
	var card: BattleSkillCard = story.skill_card("attack")
	var skill: SkillData = story.battle.skill_slots[card.slot].skill
	story.check(skill.effect_type == Constants.SkillEffectType.FIREBALL
		and BattleParticleArt.for_effect_type(skill.effect_type) == BattleParticleArt.FLAME,
		"The assigned fireball retains its effect type and flame particles from the Resource")
	story.check(card.disabled, "A fresh attack card cannot be used before charging")
	await story.click(card)
	story.check(story.skill_activations == 0, "Clicking an uncharged skill does nothing")
	for answer: int in 4:
		await story.answer()
	story.check(not card.disabled and story.skill_activations == 0, "Four correct answers ready the skill without automatically casting it")
	await story.capture("charged-fireball")
	var question: LearningEntry = story.battle.entry
	await story.use_skill("attack")
	story.check(story.battle.enemy_health[0] == 28 and story.battle.enemy_burn_turns[0] == 2, "Fireball deals two damage and applies its burn")
	story.check(card.disabled and story.battle.charges[card.slot] == 0, "Using the skill spends its charge")
	story.check(story.battle.turns == 4 and story.battle.entry == question, "Skill use does not answer or replace the current question")


func _check_summon_pet() -> void:
	PD.player.skill_slot("attack").skill = DR.skills["basic_summon"]
	story.check(DR.skills["basic_summon"].effect_type == Constants.SkillEffectType.RENEWAL,
		"The summon Resource retains its renewal effect type")
	story.check(DR.skills["basic_summon"].pet == DR.skills["summon_grove"].pet,
		"The starter summon shares the zone skill's pet forms instead of duplicating them")
	await story.start_battle(StoryBattle.training())
	for answer: int in 4:
		await story.answer()
	await story.use_skill("attack")
	story.check(story.battle.pet != null and story.battle.pet.health == 3, "Summon creates the first pet form with its own health")
	var visual: BattleFighter = story.battle.get_node("%Pet") as BattleFighter
	story.check(visual.visible, "Summoned pet is actually displayed on the battlefield")
	await story.capture("summoned-pet")
	await story.answer()
	var pet_hit: BattleSimulationResult.HealthChanged = story.last_result.events[3] as BattleSimulationResult.HealthChanged
	story.check(pet_hit != null and pet_hit.previous_health - pet_hit.health == 2 and story.battle.enemy_health[0] == 23,
		"Next correct answer deals five player damage plus two pet damage")


func _check_pet_takes_hit() -> void:
	PD.player.skill_slot("attack").skill = DR.skills["basic_summon"]
	await story.start_battle(StoryBattle.training())
	for answer: int in 4:
		await story.answer()
	await story.use_skill("attack")
	await story.answer(false)
	story.check(story.battle.pet.health == 2 and story.battle.player_health == 5, "Living pet takes the enemy counterattack instead of the player")
	var hit: BattleSimulationResult.HealthChanged = story.last_result.events[1] as BattleSimulationResult.HealthChanged
	story.check(hit != null and hit.slot == Constants.BATTLE_PET_SLOT and hit.previous_health - hit.health == 1,
		"The simulation's health event identifies the pet as the victim")


func _check_pet_forms_and_statuses() -> void:
	var summon: SkillSlotData = PD.player.skill_slot("attack").duplicate() as SkillSlotData
	summon.skill = DR.skills["basic_summon"]
	summon.threshold = 1
	PD.player.skill_slots[1] = summon
	var boost: SkillSlotData = PD.player.skill_slot("ultimate").duplicate() as SkillSlotData
	boost.skill = DR.skills["basic_pet_power"]
	boost.threshold = 1
	PD.player.skill_slots[3] = boost
	await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(200)])]))
	await story.answer()
	await story.use_skill("attack")
	var visual: BattleFighter = story.battle.get_node("%Pet") as BattleFighter
	var rig: IllustratedRig = visual.visual.get_child(0) as IllustratedRig
	story.check(visual.scene_file_path == "res://components/fighter/battle_fighter.tscn"
		and visual.health_display.value_label.text == "3" and rig.artwork.texture == summon.skill.pet.forms[0].texture,
		"The summoned actor uses the shared fighter scene, health display and resource-selected rig")
	story.check(rig.artwork.position == Vector2(-192, -480) and not rig.artwork.centered
		and visual.overhead.position == Vector2(0, -260) and visual.shadow.scale == Vector2(0.55, 0.14)
		and visual.health_anchor.scale == Vector2(0.8, 0.8),
		"The shared fighter preserves the authored pet artwork, overhead, shadow and health geometry")
	await story.use_skill("ultimate")
	story.check(story.battle.pet.stat_modifier(Constants.CombatStat.STRENGTH) > 0
		and visual.status_effects.is_visible_in_tree(),
		"A pet-targeted buff appears through the ordinary fighter's status component")
	await story.answer(false)
	story.check(story.battle.pet.health == 2 and visual.health_display.value_label.text == "2"
		and story.battle.player_health == 5,
		"Pet damage updates the same health display while leaving the protected player untouched")
	await story.answer()
	await story.use_skill("attack")
	rig = visual.visual.get_child(0) as IllustratedRig
	story.check(story.battle.pet.form == 1 and story.battle.pet.health == 4
		and rig.artwork.texture == summon.skill.pet.forms[1].texture
		and visual.overhead.position == Vector2(0, -330) and visual.shadow.scale == Vector2(0.8, 0.18)
		and visual.status_effects.is_visible_in_tree(),
		"The next form reconfigures the common fighter and preserves its active buff")
	await story.answer()
	await story.use_skill("attack")
	rig = visual.visual.get_child(0) as IllustratedRig
	story.check(story.battle.pet.form == 2 and story.battle.pet.health == 5
		and rig.artwork.texture == summon.skill.pet.forms[2].texture
		and visual.overhead.position == Vector2(0, -400) and visual.shadow.scale == Vector2(1, 0.22),
		"The final form keeps its authored artwork and geometry without another actor class")
	await story.answer()
	story.check(story.skill_card("attack").disabled, "A fully healthy final form offers no useless resummon")
	await story.answer(false)
	await story.use_skill("attack")
	story.check(story.battle.pet.form == 2 and story.battle.pet.health == 5
		and visual.health_display.value_label.text == "5",
		"Resummoning an injured final form heals through the common health event path")
	for hit: int in 5:
		await story.answer(false)
	story.check(story.battle.pet == null and not visual.is_visible_in_tree()
		and story.battle.player_health == 5,
		"The common actor-defeat path hides the pet without transferring excess damage")
	await story.answer(false)
	story.check(story.battle.player_health == 4 and not visual.is_visible_in_tree(),
		"The next enemy action targets the remaining player without reviving the pet visual")


func _check_enemy_poison() -> void:
	var enemy: EnemyData = StoryBattle.enemy()
	enemy.skills = [DR.skills["poison_lead"]]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
	await story.answer(false)
	story.check(story.battle.player_health == 4 and story.battle.player_poison_turns == 2, "Enemy's skill wounds the player and applies two turns of poison")
	story.check(story.battle_ui.poison_status.is_visible_in_tree() and story.battle_ui.poison_count.text == "2", "HUD shows the actual poison")
	await story.capture("enemy-poison")
	await story.answer()
	story.check(story.battle.player_health == 3 and story.battle.player_poison_turns == 1, "Poison deals one damage on the following answer")
	await story.answer()
	story.check(story.battle.player_health == 2 and story.battle.player_poison_turns == 0
		and not story.battle_ui.poison_status.visible, "Second poison tick expires the effect and clears its HUD")


func _check_status_uses_authored_particles() -> void:
	var skill: SkillData = DR.skills["poison_lead"].duplicate() as SkillData
	var original: SkillEffectData = skill.effects[1]
	var poison: SkillEffectData = original.duplicate() as SkillEffectData
	var radial: PackedScene = load("res://components/effects/particles/radial_particles.tscn") as PackedScene
	poison.particle_scene = radial
	poison.particle_texture = BattleParticleArt.HEAL_LEAF
	skill.effects = [skill.effects[0], poison]
	var enemy: EnemyData = StoryBattle.enemy()
	enemy.skills = [skill]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
	_observe_particles()
	await story.answer(false)
	if not story.check(_particle_spawns.size() == 1, "A status application creates exactly one particle scene"):
		return
	story.check(_particle_spawns[0]["scene"] == radial.resource_path
		and _particle_spawns[0]["texture"] == BattleParticleArt.HEAL_LEAF
		and _particle_spawns[0]["gpu"] and _particle_spawns[0]["one_shot"]
		and (_particle_spawns[0]["material"] as ShaderMaterial).get_shader_parameter("pattern") == Constants.ParticlePattern.RADIAL,
		"Poison uses its authored GPU radial scene and replacement texture, not a kind-based visual")
	story.check(_particle_spawns[0]["parent"] == story.battle
		and (_particle_spawns[0]["position"] as Vector2).is_equal_approx(story.battle.player.home_effect_position()),
		"Independent particles belong to the level and appear at the recipient")
	await story.until(_particles_freed, "A one-shot particle scene frees itself after emitting")
	await story.answer(false)
	story.check(_particle_spawns.size() == 2, "Another poison application plays again even when its maximum duration stays the same")
	await story.answer()
	story.check(_particle_spawns.size() == 2, "Damage ticks, status expiration and HUD refresh do not replay application particles")
	var untouched: ParticleEffect = radial.instantiate() as ParticleEffect
	story.check(original.particle_texture == BattleParticleArt.POISON_BUBBLE
		and original.particle_scene != radial and untouched.texture == BattleParticleArt.HEAL_SPARKLE
		and untouched.process_material != _particle_spawns[0]["material"],
		"Texture and GPU parameter replacement changes neither the shared effect nor the shared scene material")
	untouched.free()


func _check_particle_refresh_and_restart() -> void:
	var template: ParticleEffect = load("res://components/effects/particles/directional_particles.tscn").instantiate() as ParticleEffect
	template.lifetime = 60.0
	var long_particles: PackedScene = PackedScene.new()
	story.check(long_particles.pack(template) == OK, "A local long-lived particle fixture packs without changing shared scenes")
	template.free()
	var buff: SkillEffectData = DR.skills["basic_pet_power"].effects[0].duplicate() as SkillEffectData
	buff.target = SkillEffectData.Target.SELF
	buff.modified_stat = Constants.CombatStat.DEFENSE
	buff.scaling = 0.0
	buff.particle_scene = long_particles
	buff.particle_texture = BattleParticleArt.THORN
	var skill: SkillData = DR.skills["poison_lead"].duplicate() as SkillData
	skill.effects = [skill.effects[0], buff]
	var enemy: EnemyData = StoryBattle.enemy()
	enemy.skills = [skill]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
	_observe_particles()
	await story.answer(false)
	await story.answer(false)
	story.check(_particle_spawns.size() == 2
		and (_particle_spawns[0]["instance"] as WeakRef).get_ref() != null
		and (_particle_spawns[1]["instance"] as WeakRef).get_ref() != null,
		"Refreshing the same helpful status plays its configured particles again without replacing the earlier scene")
	var applications: int = 0
	for event: BattleSimulationResult.Event in story.last_result.events:
		if event is BattleSimulationResult.StatusChanged:
			var changed: BattleSimulationResult.StatusChanged = event as BattleSimulationResult.StatusChanged
			if changed.type == Constants.BattleEventType.STATUS_CHANGED and changed.status.application_revision == 2:
				applications += 1
	story.check(applications == 1, "The second particle emission belongs to an actual status refresh, not a fabricated application")
	await story.click(story.battle_ui.menu_button)
	var pause: BaseDialog = story.battle.dialog_manager.current_dialog
	if not story.check(pause != null and get_tree().paused, "The real pause menu opens while particles are still alive"):
		return
	await story.click(pause.get_node("%RestartButton") as Button)
	await story.battle_idle()
	story.check(_particles_freed() and _particle_spawns.size() == 2
		and story.battle.simulation.snapshot().turn_number == 0,
		"Restart removes every old particle scene and does not replay discarded statuses")


func _observe_particles() -> void:
	_particle_spawns.clear()
	_trajectory_spawns.clear()
	story.battle.child_entered_tree.connect(_on_particle_spawned)


func _check_gpu_attack_and_form_effects() -> void:
	await story.start_battle(StoryBattle.training())
	_observe_particles()
	await story.answer()
	story.check(_trajectory_spawns.size() == 2 and _particle_spawns.is_empty(),
		"An ordinary hit uses GPU emitters for both its dash streaks and impact burst")
	var dash: ShaderMaterial = _trajectory_spawns[0]["material"] as ShaderMaterial
	var impact: ShaderMaterial = _trajectory_spawns[1]["material"] as ShaderMaterial
	story.check(_trajectory_spawns[0]["count"] == 4 and _trajectory_spawns[1]["count"] == 9
		and dash != impact and dash.get_shader_parameter("pattern") == Constants.ParticlePattern.DASH
		and impact.get_shader_parameter("pattern") == Constants.ParticlePattern.IMPACT,
		"Dash and impact share a GPU shader but retain independent material parameters and particle counts")
	var origin: Vector2 = story.battle.player.home_effect_position()
	var target: Vector2 = story.battle.enemies[0].home_effect_position()
	var effect: SkillData = DR.skills["fireball"].duplicate() as SkillData
	story.battle.skill_effect.play(effect, origin, [target], 0.5)
	story.check(_trajectory_spawns.size() == 6, "Fireball starts GPU ember, flame, scatter and smoke emitters")
	var ember: ShaderMaterial = _trajectory_spawns[2]["material"] as ShaderMaterial
	var scatter: ShaderMaterial = _trajectory_spawns[4]["material"] as ShaderMaterial
	story.check(ember.get_shader_parameter("pattern") == Constants.ParticlePattern.PROJECTILE
		and ember.get_shader_parameter("trail_spacing") == 18.0
		and scatter.get_shader_parameter("start_fraction") == 0.45
		and _trajectory_spawns[2]["texture"] == BattleParticleArt.EMBER,
		"GPU projectiles preserve fireball's authored trail texture and delayed impact timing")
	var source: ParticleEffect = load(BattleParticleArt.TRAJECTORY_SCENE).instantiate() as ParticleEffect
	story.check(source.process_material != ember and source.process_material != scatter
		and (source.process_material as ShaderMaterial).get_shader_parameter("origin") == Vector2.ZERO,
		"Configuring an emitter never writes trajectory parameters into the shared scene material")
	source.free()
	story.battle.skill_effect.cancel()
	story.battle.boss_phase_effect.transform_form(target, 0.5)
	story.battle.boss_phase_effect.summon(target, [origin], 0.5)
	story.battle.boss_phase_effect.attack(target, origin, BattleParticleArt.THORN, 0.5, 2.0)
	story.check(_trajectory_spawns.size() == 12, "Form change, summon arcs and boss projectiles all create GPU emitters")
	for spawn: Dictionary in _trajectory_spawns:
		story.check(spawn["gpu"] and spawn["one_shot"] and spawn["parent"] == story.battle
			and spawn["material"] is ShaderMaterial,
			"Every attack or form particle uses an independent one-shot GPU scene under the level")
	if DisplayServer.get_name() != "headless":
		var viewport: SubViewport = SubViewport.new()
		viewport.size = Vector2i(512, 512)
		viewport.transparent_bg = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		story.battle.add_child(viewport)
		var rendered: ParticleEffect = load(BattleParticleArt.TRAJECTORY_SCENE).instantiate() as ParticleEffect
		rendered.configure(BattleParticleArt.IMPACT, 1.0, 8, {&"pattern": Constants.ParticlePattern.RING,
			&"origin": Vector2(256, 256), &"dimensions": Vector2.ONE * 48,
			&"radius": Vector2.ONE * 20, &"radius_growth": Vector2.ONE * 500})
		rendered.speed_scale = 1.0 / Engine.time_scale
		viewport.add_child(rendered)
		await story.frames(3)
		RenderingServer.force_draw(false)
		var initial: Rect2i = viewport.get_texture().get_image().get_used_rect()
		await story.frames(3)
		RenderingServer.force_draw(false)
		var expanded: Rect2i = viewport.get_texture().get_image().get_used_rect()
		story.check(initial.has_area() and expanded.has_area() and Vector2(expanded.size).length() > Vector2(initial.size).length(),
			"Rendered pixels confirm the GPU shader moves and expands particles without a CPU animation loop")
		viewport.queue_free()
	await story.until(_trajectories_freed, "GPU emitters clean up after completion or cancellation")
	story.check(_particle_spawns.is_empty(), "Attack presentation creates no fabricated status application")


func _trajectories_freed() -> bool:
	for spawn: Dictionary in _trajectory_spawns:
		if (spawn["instance"] as WeakRef).get_ref() != null:
			return false
	return true


func _particles_freed() -> bool:
	for spawn: Dictionary in _particle_spawns:
		var instance: WeakRef = spawn["instance"] as WeakRef
		if instance.get_ref() != null:
			return false
	return true


func _check_shield_absorbs_hit() -> void:
	PD.player.skill_slot("support").skill = DR.skills["shield"]
	story.check(DR.skills["shield"].effect_type == Constants.SkillEffectType.SHIELD,
		"The shield Resource selects the shield effect type")
	await story.start_battle(StoryBattle.training())
	_observe_particles()
	for answer: int in 3:
		await story.answer(false)
	await story.use_skill("support")
	story.check(story.battle.shield == 2, "Charged support applies a two-point shield")
	await story.answer(false)
	story.check(story.battle.player_health == 2 and story.battle.shield == 1, "Shield spends one point instead of losing health to the next mistake")
	var absorbed: BattleSimulationResult.DamageAbsorbed = story.last_result.events[1] as BattleSimulationResult.DamageAbsorbed
	story.check(absorbed != null and absorbed.slot == Constants.BATTLE_PLAYER_SLOT and absorbed.amount == 1,
		"The level receives the simulation's absorbed-hit event")
	story.check(_particle_spawns.is_empty(), "An effect without a particle scene adds no implicit fallback particles")


func _check_freeze_stops_enemy() -> void:
	PD.player.skill_slot("ultimate").skill = DR.skills["ice"]
	story.check(DR.skills["ice"].effect_type == Constants.SkillEffectType.ICE
		and BattleParticleArt.for_effect_type(DR.skills["ice"].effect_type) == BattleParticleArt.ICE_SHARD,
		"The ice Resource selects the ice effect type and its particles")
	await story.start_battle(StoryBattle.training())
	_observe_particles()
	for answer: int in 5:
		await story.answer()
	await story.use_skill("ultimate")
	story.check(story.battle.freeze_charges == 4, "Ultimate prepares four cancelled enemy actions")
	story.check(_particle_spawns.size() == 1 and _particle_spawns[0]["texture"] == BattleParticleArt.ICE_SHARD
		and (_particle_spawns[0]["position"] as Vector2).is_equal_approx(story.battle.enemies[0].home_effect_position()),
		"The freeze Resource places its shared particles on opponents rather than its protected recipient")
	await story.answer(false)
	story.check(story.battle.player_health == 5 and story.battle.freeze_charges == 3, "Freeze cancels the next counterattack and spends one charge")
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
	for form: EnemyData in [boss, second, third]:
		form.max_health = 5
		form.defense = 0
		form.strength = 1
		form.skills = [DR.skills["basic_attack"]]
		form.summons = []
	boss.phases = [second, third]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([boss])]))
	var slot: int = story.enemy_slot("forest_boss")
	if not story.check(slot >= 0, "Boss is present in the battle"):
		return
	await story.answer(false)
	await story.answer()
	var current: EnemyData = story.battle.enemy_data(slot)
	story.check(current != null and current.id == "forest_phase_2"
		and story.battle.player_health == 4, "First defeat displays the second form without healing the player")
	story.check(story.battle.enemy_money_earned == 0 and story.result_dialog() == null, "Intermediate form gives neither final bounty nor victory")
	var visual: BattleFighter = story.battle.get_node("%%Enemy%d" % (slot + 1)) as BattleFighter
	story.check(visual.is_visible_in_tree() and is_equal_approx(visual.visual.modulate.a, 1.0),
		"The boss's next form remains fully visible")
	await story.capture("boss-second-form")
	await story.answer()
	current = story.battle.enemy_data(slot)
	story.check(current != null and current.id == "forest_phase_3"
		and story.battle.player_health == 4, "Second defeat displays the last form without healing")
	await story.answer()
	story.check(story.battle.state == Constants.BattleState.VICTORY and story.result_dialog() != null, "Only defeating the final form completes the battle")
	story.check(story.battle.enemy_money_earned == boss.money_reward, "All three forms give the source enemy's bounty exactly once")
	story.check(not visual.is_visible_in_tree(), "The boss disappears after its final form is defeated")


func _check_enemy_summons_helpers() -> void:
	await story.start_battle(DR.level_by_id("forest_boss"))
	story.check(story.battle.alive_count() == 3, "Authored boss summons two independent helpers")
	var acorn: int = story.enemy_slot("forest_acorn")
	var sprout: int = story.enemy_slot("forest_sprout_round")
	var boss: int = story.enemy_slot("forest_boss")
	if not story.check(acorn >= 0 and sprout >= 0 and boss >= 0, "Summoned helpers are the boss's actual content"):
		return
	var helper: BattleFighter = story.battle.get_node("%%Enemy%d" % (acorn + 1)) as BattleFighter
	story.check(helper.visible, "Helper appears through the real summoning presentation")
	await story.capture("boss-with-helpers")
	var before: int = story.battle.enemy_health[acorn]
	await story.answer()
	story.check(story.battle.enemy_health[acorn] < before
		and story.battle.enemy_health[boss] == 14, "Player damages the helper independently of the summoner")
	var attack: BattleSimulationResult.SkillUsed = story.last_result.events[0] as BattleSimulationResult.SkillUsed
	story.check(attack != null and attack.target_slots == [acorn], "Simulation selects the helper as a normal attack target")


func _check_defeat_and_retry() -> void:
	await story.open_map()
	await story.select_level("forest_nouns")
	await story.play_selected()
	for answer: int in 5:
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
		and story.battle.pet == null and story.battle.charges == [0, 0, 0, 0], "Retry carries over no turns, charges, pet or applied skills")
	story.check(not get_tree().paused and story.result_dialog() == null, "Retry dismisses the result modal and unlocks play")


func _check_skill_ticks_statuses() -> void:
	var support: SkillSlotData = PD.player.skill_slot("support").duplicate() as SkillSlotData
	support.skill = DR.skills["renewal"]
	support.threshold = 1
	PD.player.skill_slots[2] = support
	var enemy: EnemyData = StoryBattle.enemy()
	enemy.skills = [DR.skills["poison_lead"]]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
	await story.answer(false)
	var question: LearningEntry = story.battle.entry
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
	var poison: BattleSimulationResult.HealthChanged = result.events[4] as BattleSimulationResult.HealthChanged
	story.check(healing != null and healing.previous_health == 4 and healing.health == 5
		and poison != null and poison.previous_health == 5 and poison.health == 4
		and poison.cause == SkillEffectData.Kind.POISON,
		"The level receives ordered healing and poison damage, not merely their zero net change")
	story.press(story.battle_ui.answers.buttons[0])
	story.check(story.battle.simulation.snapshot().turn_number == 2,
		"A second click during playback cannot execute another simulation turn")
	await story.capture("skill-healing-playback")
	await story.battle_idle()
	story.check(story.battle.player_health == 4 and story.battle.player_poison_turns == 1
		and story.battle.turns == 1 and story.battle.entry == question,
		"A support skill ticks poison without answering or replacing the question")
	story.check(story.battle_ui.panda_data.health == 4 and story.battle_ui.poison_count.text == "1",
		"The HUD agrees with the simulation after both health events")
	story.check(story.battle.hint_visible
		and story.battle.simulation.snapshot().player.status_turns(SkillEffectData.Kind.HINT) == 1,
		"Good Advice spends exactly one hint charge on the visible question")
	await story.capture("skill-poison-and-hint")
	await story.answer()
	story.check(story.battle.player_health == 3 and story.battle.player_poison_turns == 0
		and story.battle.hint_visible,
		"The next answer expires poison and displays the second hint")
	await story.answer()
	story.check(not story.battle.hint_visible and story.battle.player_health == 3,
		"The third question has no hint or poison damage")


func _check_restart_during_action() -> void:
	await story.start_battle(StoryBattle.training())
	var attempt: BattleSimulation = story.battle.simulation
	var correct: int = story.battle.options.find(story.battle.entry)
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
