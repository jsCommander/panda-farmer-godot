extends Node

# --- Constants ---

const TEST_TEXTURE: Texture2D = preload("res://assets/images/effects/particles/heal_leaf.png")
const OTHER_TEXTURE: Texture2D = preload("res://assets/images/effects/particles/poison_bubble.png")

# --- @onready ---

@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- State ---

var _particle_spawns: Array[Dictionary] = []
var _cast: SpellCast

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Handlers ---

func _on_particle_spawned(child: Node) -> void:
	if child is SpellCast:
		_cast = child as SpellCast
	if child is ParticleEffect or child is ProjectileEffect:
		var particles: BasePooledEffect = child as BasePooledEffect
		particles.visibility_changed.connect(_on_particle_visibility_changed.bind(particles))


func _on_particle_visibility_changed(particles: BasePooledEffect) -> void:
	if not particles.visible:
		return
	var flight: ProjectileEffect = particles as ProjectileEffect
	var emitter: GPUParticles2D = (particles as ParticleEffect).emitter if flight == null else null
	var panda: PandaRig = story.battle.player.visual.get_child(0) as PandaRig
	var spawn: Dictionary = {"scene": particles.scene_file_path,
		"texture": emitter.texture if emitter != null else flight.sprite.texture,
		"parent": particles.get_parent(), "position": story.battle.to_local(particles.global_position if flight != null else emitter.global_position),
		"instance": weakref(particles), "gpu": emitter != null, "material": emitter.process_material if emitter != null else null,
		"count": emitter.amount if emitter != null else flight.space.get_children().filter(func(node: Node2D) -> bool: return node.visible).size(),
		"duration": emitter.lifetime if emitter != null else flight.flight_time, "one_shot": emitter != null and emitter.one_shot,
		"rotation": emitter.rotation if emitter != null else flight.sprite.rotation, "local_coords": emitter != null and emitter.local_coords,
		"origin": flight.origin if flight != null else null, "target": flight.target if flight != null else null,
		"path": flight.path_kind if flight != null else null,
		"flight_time": flight.flight_time if flight != null else null,
		"presented_enemy_health": int(story.battle.enemies[0].health_display.value_label.text),
		"palm": story.battle.player.get_parent().to_local(panda.spell_origin()),
		"player_impact": story.battle.player.effect_position(),
		"enemy_impact": story.battle.enemies[0].effect_position(),
		"player_level_impact": story.battle.to_local(story.battle.arena.to_global(story.battle.player.effect_position())),
		"enemy_level_impact": story.battle.to_local(story.battle.arena.to_global(story.battle.enemies[0].effect_position()))}
	_particle_spawns.append(spawn)

# --- Private ---

func _run() -> void:
	await tests.describe("Particle presentation", func() -> void:
		await tests.it("status uses authored particles", func() -> void:
			var skill: SkillData = StoryBattle.poison_attack()
			var original: SkillEffectData = skill.effects[1]
			var original_texture: Texture2D = original.particle_texture
			var original_scene: PackedScene = original.particle_scene
			var poison: SkillEffectData = original.duplicate() as SkillEffectData
			var radial: PackedScene = load("res://components/effects/particles/radial_particles.tscn") as PackedScene
			poison.particle_scene = radial
			poison.particle_texture = TEST_TEXTURE
			skill.effects = [skill.effects[0], poison]
			var enemy: EnemyData = StoryBattle.enemy()
			enemy.skills = [skill]
			await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
			_observe_particles()
			await story.answer(false)
			var applications: Array[Dictionary] = _spawns_with_texture(TEST_TEXTURE)
			if not tests.check(applications.size() == 1, "A status application creates exactly one particle scene"):
				return
			tests.check(applications[0]["scene"] == radial.resource_path
				and applications[0]["texture"] == TEST_TEXTURE
				and applications[0]["gpu"] and applications[0]["one_shot"]
				and applications[0]["material"] is ParticleProcessMaterial
				and (applications[0]["material"] as ParticleProcessMaterial).spread == 180.0,
				"Poison uses its authored GPU radial scene and replacement texture, not a kind-based visual")
			tests.check(applications[0]["parent"] == story.battle
				and (applications[0]["position"] as Vector2).is_equal_approx(story.battle.player.home_effect_position()),
				"Independent particles belong to the level and appear at the recipient")
			await story.until(_particles_returned, "A one-shot particle scene returns hidden to the pool after emitting")
			await story.answer(false)
			tests.check(_spawns_with_texture(TEST_TEXTURE).size() == 2, "Another poison application plays again even when its maximum duration stays the same")
			await story.answer()
			tests.check(_spawns_with_texture(TEST_TEXTURE).size() == 2, "Damage ticks, status expiration and HUD refresh do not replay application particles")
			var untouched: ParticleEffect = radial.instantiate() as ParticleEffect
			var untouched_emitter: GPUParticles2D = untouched.get_node("%Emitter") as GPUParticles2D
			tests.check(original.particle_texture == original_texture
				and original.particle_scene == original_scene and untouched_emitter.texture != TEST_TEXTURE
				and untouched_emitter.process_material != applications[0]["material"]
				and (untouched_emitter.process_material as ParticleProcessMaterial).spread == 180.0
				and untouched_emitter.amount == 3 and is_equal_approx(untouched_emitter.lifetime, 0.4),
				"Replacing only the texture preserves the scene; Godot isolates its Local to Scene material")
			untouched.free()
		)

		await tests.it("particle refresh and restart", func() -> void:
			var template: ParticleEffect = load("res://components/effects/particles/rising_particles.tscn").instantiate() as ParticleEffect
			var template_emitter: GPUParticles2D = template.get_node("%Emitter") as GPUParticles2D
			template_emitter.lifetime = 60.0
			var long_particles: PackedScene = PackedScene.new()
			tests.check(long_particles.pack(template) == OK, "A local long-lived particle fixture packs without changing shared scenes")
			template.free()
			var buff: SkillEffectData = StorySkills.modifier(Constants.CombatStat.STRENGTH, 0.5, 3)
			buff.target = SkillEffectData.Target.SELF
			buff.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
			buff.stat_change_fraction = 0.3
			buff.particle_scene = long_particles
			buff.particle_texture = TEST_TEXTURE
			var skill: SkillData = StoryBattle.poison_attack()
			skill.effects = [skill.effects[0], buff]
			var enemy: EnemyData = StoryBattle.enemy()
			enemy.physical_defense = 10
			enemy.skills = [skill]
			await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
			_observe_particles()
			await story.answer(false)
			var first_status: BattleStatusEffect = story.battle.simulation.snapshot().enemies[0].first_status(SkillEffectData.Kind.MODIFY_STAT)
			await story.answer(false)
			var particles: Array[Dictionary] = _spawns_with_texture(TEST_TEXTURE)
			tests.check(particles.size() == 2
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
					if changed.type == Constants.BattleEventType.STATUS_CHANGED and changed.status.data == buff \
							and changed.status.instance_id == first_status.instance_id \
							and changed.status.application_revision == first_status.application_revision + 1:
						applications += 1
			var refreshed: BattleCombatantState = story.battle.simulation.snapshot().enemies[0]
			tests.check(applications == 1 and is_equal_approx(refreshed.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 13.0)
				and refreshed.statuses.size() == 1,
				"The second emission refreshes the same thirty-percent buff instance without stacking its strength or creating another status")
			await story.click(story.battle_ui.menu_button)
			var pause: BaseDialog = story.battle.dialog_manager.current_dialog
			if not tests.check(pause != null and get_tree().paused, "The real pause menu opens while particles are still alive"):
				return
			await story.click(pause.get_node("%RestartButton") as Button)
			await story.battle_idle()
			tests.check(_particles_returned() and _spawns_with_texture(TEST_TEXTURE).size() == 2
				and story.battle.simulation.snapshot().turn_number == 0,
				"Restart returns every old particle scene to the pool and does not replay discarded statuses")
		)

		await tests.it("gpu attack and form effects", func() -> void:
			await story.start_battle(StoryBattle.training())
			_observe_particles()
			await story.answer()
			if not tests.check(_particle_spawns.size() == 3,
				"An ordinary hit uses the shared directional, radial and directional GPU motions"):
				return
			var fragments: ParticleProcessMaterial = _particle_spawns[2]["material"] as ParticleProcessMaterial
			tests.check(_particle_spawns[0]["scene"] == _particle_spawns[2]["scene"]
				and _particle_spawns[1]["scene"] == "res://components/effects/particles/radial_particles.tscn"
				and _particle_spawns[0]["count"] == 2 and _particle_spawns[1]["count"] == 3
				and _particle_spawns[2]["count"] == 2 and fragments != null,
				"Approach and fragments reuse one saved cone scene; the hit reuses the radial scene")
			tests.check(_particle_spawns[1]["texture"] == DR.skill_by_id("warrior_strike").hit_texture
				and _particle_spawns[2]["texture"] == DR.skill_by_id("warrior_strike").after_hit_texture,
				"A plain hit passes the supplied contact and residual artwork to their scenes")
			var player_contact: Vector2 = _particle_spawns[2]["player_impact"]
			var enemy_contact: Vector2 = _particle_spawns[2]["enemy_impact"]
			var heading: float = _particle_spawns[2]["rotation"]
			tests.check((_particle_spawns[1]["position"] as Vector2).is_equal_approx(_particle_spawns[1]["enemy_level_impact"])
				and (_particle_spawns[2]["position"] as Vector2).is_equal_approx(_particle_spawns[2]["enemy_level_impact"])
				and player_contact.x > story.battle.player.home_effect_position().x,
				"The flash and fragments start at the victim only after the attacker reaches contact")
			var ordinary: SkillData = DR.skill_by_id("warrior_strike")
			var authored_fragments: ParticleEffect = ordinary.after_hit_scene.instantiate() as ParticleEffect
			var authored_emitter: GPUParticles2D = authored_fragments.get_node("%Emitter") as GPUParticles2D
			tests.check(fragments != authored_emitter.process_material
				and authored_emitter.amount == 2
				and fragments.direction == Vector3.RIGHT and not _particle_spawns[2]["local_coords"],
				"The saved emitter owns its count and native settings; world-space gravity stays downward")
			authored_fragments.free()
			tests.check(is_zero_approx(angle_difference(heading, (enemy_contact - player_contact).angle())) and cos(heading) > 0.0
				and fragments.spread < 90.0 and fragments.particle_flag_align_y
				and fragments.initial_velocity_min == 340.0 and fragments.initial_velocity_max == 700.0
				and fragments.color_ramp.gradient.get_color(0).a == 1.0,
				"Fragments immediately fly away from the attacker in a forward-facing cone")
			await story.answer(false)
			if not tests.check(_particle_spawns.size() == 6, "An enemy melee counter also creates an approach, flash and fragment cone"):
				return
			player_contact = _particle_spawns[5]["player_impact"]
			enemy_contact = _particle_spawns[5]["enemy_impact"]
			heading = _particle_spawns[5]["rotation"]
			tests.check((_particle_spawns[5]["position"] as Vector2).is_equal_approx(_particle_spawns[5]["player_level_impact"])
				and is_zero_approx(angle_difference(heading, (player_contact - enemy_contact).angle())) and cos(heading) < 0.0
				and _particle_spawns[4]["texture"] == ordinary.hit_texture,
				"Counterattack fragments originate at the player and reverse with the incoming strike")
			var source: ParticleEffect = ordinary.hit_scene.instantiate() as ParticleEffect
			var source_emitter: GPUParticles2D = source.get_node("%Emitter") as GPUParticles2D
			tests.check(source_emitter.process_material != _particle_spawns[1]["material"]
				and (source_emitter.process_material as ParticleProcessMaterial).direction == Vector3.RIGHT,
				"Placing emitters leaves their scene's authored native motion unchanged")
			source.free()
			for spawn: Dictionary in _particle_spawns:
				tests.check(spawn["gpu"] and spawn["one_shot"] and spawn["parent"] == story.battle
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
				rendered_data.texture = TEST_TEXTURE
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
				tests.check(initial.has_area() and expanded.has_area() and Vector2(expanded.size).length() > Vector2(initial.size).length(),
					"Rendered pixels confirm GPU expansion: %s -> %s" % [initial, expanded])
				viewport.queue_free()
				await _check_rendered_hit_directions()
			await story.until(_particles_returned, "GPU emitters return hidden after completion or cancellation")
			tests.check(_particle_spawns.size() == 6, "Attack presentation creates no fabricated status application")
		)

		await tests.it("phase particle scenes", func() -> void:
			var boss: EnemyData = DR.enemy_by_id("forest_boss").duplicate() as EnemyData
			var next_form: EnemyData = DR.enemy_by_id("forest_phase_2").duplicate() as EnemyData
			var helper: EnemyData = StoryBattle.enemy(10)
			boss.max_health = 5
			next_form.max_health = 20
			boss.skills = [DR.skill_by_id("warrior_strike")]
			boss.physical_defense = 0
			boss.arrival_particle = TEST_TEXTURE
			next_form.skills = [DR.skill_by_id("warrior_strike")]
			next_form.arrival_particle = OTHER_TEXTURE
			await story.start_battle(StoryBattle.level([StoryBattle.wave([boss]), StoryBattle.wave([next_form, helper])]))
			_observe_particles()
			story.capture("standing-boss-shadow")
			story.press(story.battle_ui.answers.buttons[story.battle.correct_slot])
			if DisplayServer.get_name() != "headless":
				var fighter: BattleFighter = story.battle.enemies[Constants.FORM_ACTOR_SLOT]
				await story.until(func() -> bool:
					return fighter.fleeing, "The outgoing boss runs away before the next form")
				await get_tree().create_timer(0.17, true, false, true).timeout
				story.capture("defeated-boss-shadow")
			await story.battle_idle()
			var form_count: int = 0
			var flight_count: int = 0
			for spawn: Dictionary in _particle_spawns:
				var path: String = spawn["scene"]
				if path == "res://components/effects/particles/rising_particles.tscn":
					form_count += 1
					tests.check(spawn["texture"] == OTHER_TEXTURE and is_equal_approx(spawn["duration"], 0.6)
						and spawn["gpu"] and spawn["one_shot"] and spawn["parent"] == story.battle,
						"A real next boss wave uses the incoming form's authored GPU arrival particles")
				elif path == "res://components/effects/particles/projectile_particles.tscn":
					flight_count += 1
			tests.check(form_count == 1 and flight_count == 0 and story.battle.alive_count() == 2
				and story.battle.wave_index == 1,
				"The next wave contains its ordinary guard without fabricated summon projectiles")
			await story.until(_particles_returned, "Arrival emitters return every layer after playback")
			tests.check(story.battle.state == Constants.BattleState.AWAITING_ANSWER,
				"Wave arrival particles leave battle input available after event playback")
		)

		await tests.it("shows the companion cast and the charged panda strike in flight", func() -> void:
			var companion: SkillData = DR.skill_by_id("demon_zoo_cthulhu")
			PD.player.skill_slot("tactic").skill = companion
			PD.player.skill_slot("attack").threshold = 1
			await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(500)])]))
			_observe_particles()
			var fighter: BattleFighter = story.battle.pet_visual
			var rig: BaseEnemyRig = fighter.visual.get_child(0) as BaseEnemyRig
			var action: SkillData = companion.pet.actor.skills[0]
			var gestures: Array[StringName] = []
			rig.player.animation_started.connect(func(clip: StringName) -> void: gestures.append(clip))
			story.press(story.battle_ui.answers.buttons[story.battle.correct_slot])
			if Engine.time_scale == 1.0:
				if not await story.until(func() -> bool:
					return is_instance_valid(_cast) and _cast.is_visible_in_tree() and _cast.player.current_animation_position > 0.28,
					"The spell visibly builds before release"):
					return
				tests.check(_cast.get_parent() == story.battle and _cast.artwork.texture == action.cast_texture
					and _spawns_with_texture(action.cast_texture).is_empty(),
					"The level displays the companion's projectile before launching it")
				story.capture("companion-charge")
			await _capture_flight(action.cast_texture, "companion-projectile")
			await story.battle_idle()
			tests.check(gestures.has(&"cast") and rig.player.current_animation == &"idle",
				"The companion casts after the panda returns and settles back into idle")
			var shots: Array[Dictionary] = _spawns_with_texture(action.cast_texture)
			if not tests.check(not shots.is_empty() and shots[0]["origin"] != null, "The spell travels before impact"):
				return
			var origin: Vector2 = shots[0]["origin"]
			tests.check(is_instance_valid(_cast) and not _cast.visible and _cast.artwork.texture == null
				and origin.x > fighter.effect_position().x and origin.x < shots[0]["player_impact"].x
				and origin.y < fighter.effect_position().y and (shots[0]["target"] as Vector2).is_equal_approx(shots[0]["enemy_impact"]),
				"The shot leaves the companion's charge and reaches the monster")
			_particle_spawns.clear()
			story.press(story.skill_card("attack"))
			await _capture_flight(PD.player.skill_slot("attack").skill.cast_texture, "panda-projectile")
			await story.battle_idle()
			tests.check(not _particle_spawns.is_empty() and _particle_spawns[0]["origin"] != null
				and (_particle_spawns[0]["target"] as Vector2).is_equal_approx(_particle_spawns[0]["enemy_impact"]),
				"The starter charged strike flies to the target")
		)

		await tests.it("aims the companion volley at both survivors after the panda defeats the first enemy", func() -> void:
			var companion: SkillData = DR.skill_by_id("ice_snow_fox")
			PD.player.skill_slot("tactic").skill = companion
			var wave: BattleWaveData = StoryBattle.wave([StoryBattle.enemy(1), StoryBattle.enemy(200), StoryBattle.enemy(200)])
			await story.start_battle(StoryBattle.level([wave]))
			_observe_particles()
			var expected: Array[Vector2] = [story.battle.enemies[1].effect_position(), story.battle.enemies[2].effect_position()]
			story.press(story.battle_ui.answers.buttons[story.battle.correct_slot])
			await _capture_flight(companion.pet.actor.skills[0].cast_texture, "companion-volley")
			await story.battle_idle()
			var targets: Array[Vector2] = []
			for shot: Dictionary in _particle_spawns:
				if shot["target"] != null:
					tests.check(shot["count"] == 1, "Each volley emitter launches one shard without a trail")
					targets.append(shot["target"])
			tests.check(_spawns_with_texture(companion.pet.actor.skills[0].cast_texture).size() == 2,
				"Neither the impact nor the debuff spawns extra ice shards")
			tests.check(story.battle.enemy_health[0] == 0 and targets.size() == 2 and
				targets[0].is_equal_approx(expected[0]) and targets[1].is_equal_approx(expected[1]),
				"Each surviving monster gets a separate projectile aimed at its own center")
		)

		await tests.it("strikes with a distant physical skill and casts a shield", func() -> void:
			var skills: Dictionary[String, String] = {
				"attack": "lab_pressure_burst", "tactic": "summoner_first_helper", "support": "forest_ward"}
			for key: String in skills:
				var slot: SkillSlotData = PD.player.skill_slot(key)
				slot.skill = DR.skill_by_id(skills[key])
				slot.threshold = 1
			await story.start_battle(StoryBattle.training())
			_observe_particles()
			var panda: PandaRig = story.battle.player.visual.get_child(0) as PandaRig
			var gestures: Array[StringName] = []
			panda.player.animation_started.connect(func(clip: StringName) -> void:
				if clip in [&"attack", &"cast"]:
					gestures.append(clip))
			await story.answer(false)
			await story.use_skill("support")
			tests.check(gestures == [&"cast"], "The panda raises a shield with a casting gesture")
			var shield_cast: SpellCast = _cast
			tests.check(is_instance_valid(shield_cast) and not shield_cast.visible, "The shield cast returns to the level pool")
			gestures.clear()
			await story.answer()
			tests.check(is_instance_valid(_cast) and _cast == shield_cast and not _cast.visible and _cast.artwork.texture == null,
				"The companion reuses the panda's cast effect and releases the artwork")
			await story.use_skill("attack")
			tests.check(gestures == [&"attack", &"attack"], "Both the ordinary blow and the distant piston strike use a swing")
		)

		await tests.it("skill particle stages", func() -> void:
			var skill: SkillData = DR.skill_by_id("mage_fireball")
			await _prepare_particle_skill(skill)
			await story.use_skill("attack")
			if not tests.check(_particle_spawns.size() == 2, "Fireball launches one sprite and one impact"):
				return
			tests.check(_particle_spawns[0]["scene"] == skill.cast_scene.resource_path
				and _particle_spawns[1]["scene"] == skill.hit_scene.resource_path
				and _particle_spawns[0]["texture"] == skill.cast_texture and _particle_spawns[0]["count"] == 1
				and _particle_spawns[0]["path"] == ProjectileEffect.PathKind.DIRECT,
				"Fireball launches a single direct sprite")
			tests.check(_particle_spawns[1]["texture"] == skill.hit_texture
				and _particle_spawns[1]["material"] is ParticleProcessMaterial
				and _particle_spawns[0]["presented_enemy_health"] == 45 and _particle_spawns[1]["presented_enemy_health"] == 45
				and story.battle.enemy_health[0] == 39,
				"Contact and residual particles start at the real impact event, before its health update")
			tests.check((_particle_spawns[0]["origin"] as Vector2).is_equal_approx(_particle_spawns[0]["palm"])
				and _particle_spawns[0]["palm"].x > _particle_spawns[0]["player_impact"].x
				and (_particle_spawns[0]["target"] as Vector2).is_equal_approx(story.battle.enemies[0].home_effect_position())
				and (_particle_spawns[1]["position"] as Vector2).is_equal_approx(_particle_spawns[1]["enemy_level_impact"]),
				"The non-ranged spell launches from the open palm and lands on the recipient")
			await story.until(_particles_returned, "Flight and impact return to the pool")
		)

		await tests.it("lightning particle path", func() -> void:
			var skill: SkillData = StorySkills.lightning()
			await _prepare_particle_skill(skill)
			await story.use_skill("attack")
			if not tests.check(_particle_spawns.size() == 2, "One bolt and its impact"):
				return
			var shot: Dictionary = _particle_spawns[0]
			var target: Vector2 = story.battle.enemies[0].home_effect_position()
			tests.check(shot["path"] == ProjectileEffect.PathKind.LIGHTNING and shot["count"] == 1
				and (shot["origin"] as Vector2).is_equal_approx(Vector2(target.x, 270))
				and (shot["target"] as Vector2).is_equal_approx(target)
				and shot["texture"] == skill.cast_texture, "A single bolt connects the sky to the recipient")

		)

		await tests.it("connects a repeated bolt to each surviving enemy in order", func() -> void:
			PD.player.skill_slot("basic_attack").skill = DR.skill_by_id("mage_spark_bolt")
			await story.start_battle(StoryBattle.level([StoryBattle.wave([
				StoryBattle.enemy(200), StoryBattle.enemy(200), StoryBattle.enemy(200)])]))
			_observe_particles()
			await story.answer()
			_particle_spawns.clear()
			await story.answer()
			var shots: Array[Dictionary] = _particle_spawns.filter(func(spawn: Dictionary) -> bool:
				return spawn["path"] != null)
			if not tests.check(shots.size() == 3, "The chain has one segment per recipient"):
				return
			for i: int in shots.size():
				var path: ProjectileEffect.PathKind = ProjectileEffect.PathKind.LIGHTNING if i == 0 else ProjectileEffect.PathKind.LINK
				tests.check(shots[i]["path"] == path and (shots[i]["target"] as Vector2).is_equal_approx(
					story.battle.enemies[i].home_effect_position()), "The segment reaches the next enemy")
				if i > 0:
					tests.check((shots[i]["origin"] as Vector2).is_equal_approx(shots[i - 1]["target"]),
						"Each arc starts on the previous recipient")
			await story.until(_particles_returned, "Every delayed arc returns to the pool")
		)

		await tests.it("sends a splash and a bolt toward their victims and grounds the fallen fighter", func() -> void:
			var bolt: SkillData = DR.skill_by_id("mage_spark_bolt")
			var splash: SkillData = preload("res://game_data/skill/monsters/deep_pressure.tres")
			var caster: EnemyData = DR.enemy_by_id("space_crystal").duplicate() as EnemyData
			caster.max_health = 4
			caster.magic_defense = 0
			caster.skills = [splash]
			PD.player.skill_slot("basic_attack").skill = bolt
			PD.player.magic = 6
			story.refresh_player()
			await story.start_battle(StoryBattle.level([StoryBattle.wave([caster, StoryBattle.enemy()])]))
			_observe_particles()
			var panda: PandaRig = story.battle.player.visual.get_child(0) as PandaRig
			var panda_feet: Vector2 = panda.transform * panda.standing_point()
			var panda_shadow: Polygon2D = story.battle.player.shadow
			var monster: BaseEnemyRig = story.battle.enemies[0].visual.get_child(0) as BaseEnemyRig
			var gestures: Array[StringName] = []
			monster.player.animation_started.connect(func(clip: StringName) -> void: gestures.append(clip))
			tests.check(is_equal_approx(panda_shadow.position.x, panda_feet.x)
				and panda_shadow.position.y < panda_feet.y
				and panda_feet.y < panda_shadow.position.y + 120.0 * panda_shadow.scale.y,
				"The panda's feet overlap the shadow instead of sitting above or off-center from it")
			story.press(story.battle_ui.answers.buttons[(story.battle.correct_slot + 1) % story.battle.options.size()])
			if Engine.time_scale == 1.0:
				if not await story.until(func() -> bool:
					return is_instance_valid(_cast) and _cast.visible and _cast.player.current_animation_position > 0.3,
					"The monster prepares its spell before attacking"):
					return
				tests.check(monster.player.current_animation == &"cast" and _cast.artwork.texture == splash.cast_texture
					and _cast.get_parent() == story.battle and _spawns_with_texture(splash.cast_texture).is_empty(),
					"The shared cast effect follows the monster before release")
				story.capture("monster-cast")
			await _capture_flight(splash.cast_texture, "splash-toward-panda")
			await story.battle_idle()
			var splashes: Array[Dictionary] = _spawns_with_texture(splash.cast_texture)
			if not tests.check(not splashes.is_empty(), "A wrong answer shows the creature's splash projectile"):
				return
			var incoming: Dictionary = splashes[0]
			tests.check(gestures.has(&"cast") and not gestures.has(&"attack") and not _cast.visible
				and incoming["origin"].x < incoming["enemy_impact"].x
				and (incoming["target"] as Vector2).is_equal_approx(incoming["player_impact"])
				and incoming["target"].x < incoming["origin"].x
				and is_equal_approx(incoming["flight_time"], (Constants.APPROACH_DURATION + Constants.IMPACT_DURATION) * 0.7),
				"The splash aims left with its artwork leading and reaches the panda at the counterattack impact")
			story.press(story.battle_ui.answers.buttons[story.battle.correct_slot])
			await _capture_flight(bolt.cast_texture, "bolt-toward-enemy")
			await story.battle_idle()
			var bolts: Array[Dictionary] = _spawns_with_texture(bolt.cast_texture)
			if not tests.check(not bolts.is_empty(), "A correct answer shows the panda's bolt"):
				return
			var outgoing: Dictionary = bolts[0]
			tests.check(outgoing["origin"].y < outgoing["target"].y
				and outgoing["palm"].x > outgoing["player_impact"].x
				and (outgoing["target"] as Vector2).is_equal_approx(outgoing["enemy_impact"])
				and is_equal_approx(outgoing["target"].x, outgoing["origin"].x),
				"The bolt drops vertically onto the enemy")
			var fallen: BattleFighter = story.battle.enemies[0]
			tests.check(story.battle.enemy_health[0] == 0 and not fallen.visible
				and story.battle.enemies[1].visible, "Only the defeated creature escapes")
		)

		await tests.it("freeze particle targets", func() -> void:
			var skill: SkillData = DR.skill_by_id("mage_ice_storm")
			await _prepare_particle_skill(skill, "ultimate")
			await story.use_skill("ultimate")
			if not tests.check(_particle_spawns.size() == 2, "Ice has one flight and one impact"):
				return
			tests.check(_particle_spawns[1]["texture"] == skill.hit_texture
				and (_particle_spawns[1]["position"] as Vector2).is_equal_approx(_particle_spawns[1]["enemy_level_impact"])
				and story.battle.simulation.snapshot().enemies[0].status_turns(SkillEffectData.Kind.FROST) == 1,
				"The first hit adds frost without freezing or spawning a duplicate effect")
		)

		await tests.it("independent particle settings", func() -> void:
			var skill: SkillData = DR.skill_by_id("mage_fireball").duplicate() as SkillData
			var scene: PackedScene = load("res://components/effects/particles/radial_particles.tscn") as PackedScene
			var template: ParticleEffect = scene.instantiate() as ParticleEffect
			var template_emitter: GPUParticles2D = template.get_node("%Emitter") as GPUParticles2D
			var material: ParticleProcessMaterial = template_emitter.process_material as ParticleProcessMaterial
			skill.cast_scene = scene
			skill.hit_scene = scene
			skill.after_hit_scene = scene
			skill.cast_texture = TEST_TEXTURE
			skill.hit_texture = TEST_TEXTURE
			skill.after_hit_texture = OTHER_TEXTURE
			await _prepare_particle_skill(skill)
			await story.use_skill("attack")
			if not tests.check(_particle_spawns.size() == 3, "All three stages reuse one saved scene"):
				template.free()
				return
			var textures: Array[Texture2D] = [TEST_TEXTURE, TEST_TEXTURE, OTHER_TEXTURE]
			for index: int in 3:
				var spawn: Dictionary = _particle_spawns[index]
				tests.check(spawn["texture"] == textures[index] and spawn["count"] == template_emitter.amount
					and is_equal_approx(spawn["duration"], template_emitter.lifetime)
					and spawn["material"] != material
					and (spawn["material"] as ParticleProcessMaterial).direction == material.direction,
					"Stage %d changes only its texture and retains the scene's authored emission settings" % index)
			tests.check((_particle_spawns[1]["instance"] as WeakRef).get_ref()
				!= (_particle_spawns[2]["instance"] as WeakRef).get_ref()
				and template_emitter.texture != TEST_TEXTURE and template_emitter.texture != OTHER_TEXTURE
				and material.direction == Vector3.RIGHT,
				"Overlapping hit and after-hit emissions are independent nodes without mutating their shared scene")
			template.free()
			await story.until(_particles_returned, "Reused native stages return hidden after playback")
		)

		await tests.it("disabled particle stages", func() -> void:
			var skill: SkillData = DR.skill_by_id("mage_fireball").duplicate() as SkillData
			skill.cast_scene = null
			skill.after_hit_scene = null
			var template: ParticleEffect = skill.hit_scene.instantiate() as ParticleEffect
			var template_emitter: GPUParticles2D = template.get_node("%Emitter") as GPUParticles2D
			var default_texture: Texture2D = template_emitter.texture
			template.free()
			skill.hit_texture = null
			await _prepare_particle_skill(skill)
			await story.use_skill("attack")
			tests.check(_particle_spawns.size() == 1 and _particle_spawns[0]["texture"] == default_texture,
				"Empty scenes disable stages; an empty texture keeps the selected scene's authored PNG")
			tests.check(story.battle.enemy_health[0] == 39 and story.battle.enemy_burn_turns[0] == 2,
				"Disabling particle stages leaves skill damage and statuses unchanged")
		)

		await tests.it("residual outlives action", func() -> void:
			var skill: SkillData = DR.skill_by_id("mage_fireball").duplicate() as SkillData
			var template: ParticleEffect = load("res://components/effects/particles/rising_particles.tscn").instantiate() as ParticleEffect
			# Leave a clear margin for the fixture's accelerated frames after playback.
			# This is authored once into a local scene before the action, not at launch.
			var template_emitter: GPUParticles2D = template.get_node("%Emitter") as GPUParticles2D
			template_emitter.lifetime = 4.0
			var residual: PackedScene = PackedScene.new()
			tests.check(residual.pack(template) == OK, "A local residual scene packs without editing shared effect settings")
			template.free()
			residual.take_over_path("res://tests/game/presentation/residual_particle_fixture.tscn")
			skill.after_hit_scene = residual
			skill.after_hit_texture = TEST_TEXTURE
			await _prepare_particle_skill(skill)
			await story.use_skill("attack")
			if not tests.check(_particle_spawns.size() == 3, "A skill can select a longer residual fixture without changing burn application"):
				return
			tests.check(is_equal_approx(_particle_spawns[2]["duration"], 4.0)
				and (_particle_spawns[2]["instance"] as WeakRef).get_ref() != null
				and ((_particle_spawns[2]["instance"] as WeakRef).get_ref() as ParticleEffect).visible
				and story.battle.state == Constants.BattleState.AWAITING_ANSWER
				and not story.battle_ui.answers.buttons[0].disabled,
				"Battle input unlocks while the residual emitter is still alive; its lifetime adds no action pause")
			await story.until(_particles_returned, "The longer residual emitter returns independently of action playback")
		)

		await tests.it("keeps simultaneous periodic effects visually independent", func() -> void:
			var mixed: SkillData = preload("res://game_data/skill/monsters/poison_spines.tres").duplicate() as SkillData
			var poison: SkillEffectData = preload("res://game_data/skill_effect/monsters/poison.tres").duplicate() as SkillEffectData
			var bleeding: SkillEffectData = preload("res://game_data/skill_effect/monsters/bleeding.tres").duplicate() as SkillEffectData
			poison.kind = SkillEffectData.Kind.BURN
			poison.tick_scene = preload("res://components/effects/particles/radial_particles.tscn")
			bleeding.tick_scene = poison.tick_scene
			poison.tick_texture = TEST_TEXTURE
			bleeding.tick_texture = OTHER_TEXTURE
			mixed.elemental_hit = false
			mixed.effects = [mixed.effects[0], poison, bleeding]
			var poisoner: EnemyData = StoryBattle.enemy()
			poisoner.skills = [mixed]
			await story.start_battle(StoryBattle.level([StoryBattle.wave([poisoner])]))
			_observe_particles()
			await story.answer(false)
			_particle_spawns.clear()
			await story.answer()
			tests.check(_spawns_with_texture(TEST_TEXTURE).is_empty() and _spawns_with_texture(OTHER_TEXTURE).is_empty(),
				"Status ticks never replay particles")
		)

		await tests.it("separates damage and allied enhancement recipients", func() -> void:
			PD.player.skill_slot("tactic").skill = DR.skill_by_id("summoner_first_helper")
			var skill: SkillData = StorySkills.pet_boost_attack()
			PD.player.skill_slot("attack").skill = skill
			PD.player.skill_slot("attack").threshold = 1
			await story.start_battle(StoryBattle.training())
			await story.answer()
			_observe_particles()
			await story.use_skill("attack")
			var hits: Array[Dictionary] = _spawns_with_texture(skill.hit_texture)
			var buffs: Array[Dictionary] = _spawns_with_texture(skill.effects[1].particle_texture)
			tests.check(hits.size() == 1 and buffs.size() == 1,
				"A mixed action presents exactly one damaging hit and one allied enhancement")
			if hits.size() == 1 and buffs.size() == 1:
				tests.check((hits[0]["position"] as Vector2).is_equal_approx(hits[0]["enemy_level_impact"])
					and not (buffs[0]["position"] as Vector2).is_equal_approx(hits[0]["enemy_level_impact"]),
					"The common action's damaging stages never spill onto its allied buff recipient")
		)

		await tests.it("presents a pet rally on allies instead of hitting enemies", func() -> void:
			var summon: SkillData = StorySkills.rally_summon()
			PD.player.skill_slot("tactic").skill = summon
			await story.start_battle(StoryBattle.training())
			_observe_particles()
			await story.answer()
			tests.check(story.battle.enemy_health[0] == 45
				and story.last_result.state.player.stat_value(Constants.CombatStat.STRENGTH) == 7.5
				and story.last_result.state.player.stat_value(Constants.CombatStat.MAGIC) == 7.5,
				"The panda alone deals five damage and the pet prepares both real attack buffs afterwards")
			var rally: BattleSimulationResult.SkillUsed = story.last_result.events[2] as BattleSimulationResult.SkillUsed
			tests.check(rally.skill == summon.pet.actor.skills[0]
				and rally.target_slots == [Constants.BATTLE_PLAYER_SLOT, Constants.BATTLE_PET_SLOT],
				"Pet rally playback names both allies and no hostile recipient")
			var buffs: Array[Dictionary] = _spawns_with_texture(rally.skill.effects[1].particle_texture)
			tests.check(buffs.size() == 2, "Both allied recipients show the authored intellect-buff particles")
			for spawn: Dictionary in buffs:
				tests.check(not (spawn["position"] as Vector2).is_equal_approx(spawn["enemy_level_impact"]),
					"A pet buff never plays an impact at the enemy")
			story.capture("pet-rally-on-allies")
		)

		await tests.it("plays effect-level particles without skill-stage emitters", func() -> void:
			await _prepare_particle_skill(DR.skill_by_id("district_thermos_tea"), "support")
			var strength_before: float = story.battle.simulation.snapshot().player.stat_value(Constants.CombatStat.STRENGTH)
			await story.use_skill("support")
			tests.check(_spawns_with_texture(DR.skill_by_id("district_thermos_tea").effects[0].particle_texture).size() == 1
				and story.battle.simulation.snapshot().player.stat_value(Constants.CombatStat.STRENGTH) > strength_before,
				"Thermos tea presents its authored strength buff particles even without skill-stage emitters")
		)

	)
	_particle_spawns.clear()
	await tests.finish()


func _particles_returned() -> bool:
	for spawn: Dictionary in _particle_spawns:
		var instance: WeakRef = spawn["instance"] as WeakRef
		var particles: BasePooledEffect = instance.get_ref() as BasePooledEffect
		if particles != null and (particles.visible or particles.process_mode != Node.PROCESS_MODE_DISABLED):
			return false
	return true


func _observe_particles() -> void:
	_particle_spawns.clear()
	story.battle.child_entered_tree.connect(_on_particle_spawned)
	for child: Node in story.battle.get_children():
		if child is ParticleEffect or child is ProjectileEffect:
			_on_particle_spawned(child)


func _capture_flight(texture: Texture2D, label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if await story.until(func() -> bool: return not _spawns_with_texture(texture).is_empty(),
		"The projectile starts in the live battle before the screenshot"):
		await get_tree().create_timer(0.045).timeout
		RenderingServer.force_draw(false, 0.065)
		story.capture(label)


func _spawns_with_texture(texture: Texture2D) -> Array[Dictionary]:
	var matches: Array[Dictionary] = []
	for spawn: Dictionary in _particle_spawns:
		if spawn["texture"] == texture:
			matches.append(spawn)
	return matches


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
		var particles: ParticleEffect = DR.skill_by_id("warrior_strike").after_hit_scene.instantiate() as ParticleEffect
		viewport.add_child(particles)
		particles.emitter.speed_scale = 1.0 / Engine.time_scale
		particles.global_position = Vector2(384, 256)
		var data: ParticleEffectData = ParticleEffectData.new()
		data.texture = TEST_TEXTURE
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
	tests.check(right_start.has_area() and right_end.has_area()
		and right_end.position.x > right_start.position.x and right_end.get_center().x > 384,
		"Rendered fragments move forwards past the victim: %s -> %s" % [right_start, right_end])
	tests.check(left_start.has_area() and left_end.has_area()
		and left_end.end.x < left_start.end.x and left_end.get_center().x < 384,
		"Rendered fragments reverse for an incoming hit: %s -> %s" % [left_start, left_end])
	for viewport: SubViewport in views:
		viewport.queue_free()
