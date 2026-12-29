extends Node

# --- Constants ---

const STRIKE: SkillData = preload("res://game_data/skill/basic_attack.tres")

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await tests.describe("Combat simulation", func() -> void:
		await tests.it("third ice hit cancels only the frozen enemy response", func() -> void:
			var basic: SkillData = _skill("ice", [StorySkills.damage(1)])
			basic.element = Constants.Element.ICE
			basic.elemental_hit = true
			var target: EnemyData = StoryBattle.enemy(8, 3)
			target.skills.append(target.skills[0])
			var sim: BattleSimulation = BattleSimulation.create(_stats(40), basic, [],
				[StoryBattle.wave([target, StoryBattle.enemy(20, 2)])])
			for i: int in [1, 2]:
				var step: BattleSimulationResult = sim.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
				tests.check(step.state.player.health == 40 - 8 * i and step.state.enemies[0].status_turns(SkillEffectData.Kind.FROST) == i,
					"Both survivors attack while frost builds")
			var frozen: BattleSimulationResult = sim.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(frozen.state.player.health == 22 and frozen.state.light == 5
				and frozen.state.enemies[0].status_turns(SkillEffectData.Kind.FROST) == 0
				and frozen.state.enemies[0].status_turns(SkillEffectData.Kind.FREEZE) == 0
				and frozen.events.any(func(event: BattleSimulationResult.Event) -> bool:
					return event is BattleSimulationResult.ActionBlocked and event.source_slot == 0),
				"The frost threshold cancels both strikes, consumes the freeze and lets the neighbour act")
			var missed: BattleSimulationResult = sim.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(missed.state.player.health == 14 and missed.state.light == 5 and missed.state.combo == 0,
				"Both enemies act after a mistake; stored light survives")
			var kill: BattleSimulationResult = sim.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(kill.state.enemies[0].health == 0 and kill.state.player.health == 12 and kill.state.light == 5,
				"Only the surviving enemy responds to a lethal hit")
		)

		await tests.it("executes commands once and returns detached state and playback events", func() -> void:
			var attack: SkillSlotData = _slot(_skill("strike", [StorySkills.damage(2)]),
				2)
			var combo: SkillSlotData = _slot(_skill("combo", [StorySkills.damage(2)]),
				3)
			var support: SkillSlotData = _slot(_skill("guard", [StorySkills.shield_effect(5, SkillEffectData.Target.SELF)]),
				1, Constants.SkillKind.SUPPORT)
			var simulation: BattleSimulation = _start([StoryBattle.enemy(30, 3)], [attack, combo, support], 20, 3)
			if simulation == null:
				return
			var opening: BattleSimulationResult = simulation.opening_result()
			tests.check(opening.state.turn_number == 0 and opening.state.enemies[0].health == 30
				and _types(opening) == [Constants.BattleEventType.WAVE_STARTED, Constants.BattleEventType.ACTOR_SPAWNED],
				"The opening result contains initial actors and no executed combat turn")
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			_report("PLAYER_ATTACK", first)
			tests.check(first.state.turn_number == 1 and first.state.enemies[0].health == 27
				and first.state.combo == 1 and first.state.successful_turns == 1 and first.state.light == 1,
				"A player attack resolves damage, successful turns, combo and charges without a question or presenter")
			tests.check(get_tree().get_nodes_in_group("level").is_empty(), "Command-only tests never instantiate a map or battle level")
			tests.check(_types(first) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.HEALTH_CHANGED,
				Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.HEALTH_CHANGED] and first.state.player.health == 17,
				"The hit and the response each produce a skill and a health change")
			var used: BattleSimulationResult.SkillUsed = first.events[0] as BattleSimulationResult.SkillUsed
			var health: BattleSimulationResult.HealthChanged = first.events[1] as BattleSimulationResult.HealthChanged
			tests.check(used.source_slot == Constants.BATTLE_PLAYER_SLOT and used.skill.id == "warrior_strike"
				and used.target_slots == [0] and health.slot == 0 and health.previous_health == 30 and health.health == 27,
				"Playback receives the chosen skill, concrete target and already calculated HP values")
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(opening.state.enemies[0].health == 30 and opening.state.turn_number == 0,
				"Later turns do not mutate the opening result used for arrival playback")
			_report("PLAYER_ATTACK", second)
			tests.check(second.state.enemies[0].health == 24 and second.state.combo == 2
				and second.state.light == 2 and simulation.is_skill_ready(0),
				"A second successful turn makes the charged attack available")
			var counter: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			_report("ENEMY_ATTACK", counter)
			tests.check(counter.state.player.health == 11 and counter.state.combo == 0
				and counter.state.successful_turns == 2 and counter.state.light == 2,
				"A mistake breaks the streak and preserves the shared light")
			var skill: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			_report("PLAYER_SKILL(0)", skill)
			tests.check(skill.state.turn_number == 3 and skill.state.enemies[0].health == 18
				and skill.state.combo == 0 and skill.state.successful_turns == 2 and skill.state.light == 0,
				"A card spends the shared light without advancing time")
			tests.check(_types(skill) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.HEALTH_CHANGED]
				and (skill.events[0] as BattleSimulationResult.SkillUsed).skill == attack.skill,
				"A skill turn reports exactly the assigned skill and its calculated consequences, without a usage counter")
			tests.check(first.state.enemies[0].health == 27 and health.health == 27 and first.state.light == 1,
				"Later commands never change an earlier result or its playback events")
			first.state.enemies[0].health = 0
			first.state.light = 99
			used.target_slots.clear()
			var detached: BattleSimulationState = simulation.snapshot()
			detached.player.health = 0
			tests.check(simulation.snapshot().enemies[0].health == 18 and simulation.snapshot().player.health == 11
				and simulation.snapshot().light == 0,
				"Editing returned runtime snapshots and event collections cannot mutate the simulation")
			tests.check(attack.threshold == 2 and attack.skill.effects[0].damage_multiplier == 2.0,
				"Execution leaves the supplied content Resources unchanged")
		)

		await tests.it("offers only assigned charged skills without advancing a turn", func() -> void:
			var attack: SkillSlotData = _slot(_skill("unready", [StorySkills.damage(2)]))
			var simulation: BattleSimulation = _start([StoryBattle.enemy(20, 3)], [attack])
			if simulation == null:
				return
			tests.check(not simulation.is_skill_ready(0) and not simulation.can_use_skill(0),
				"An uncharged skill is unavailable before the caller offers the action")
			tests.check(not simulation.can_use_skill(0) and not simulation.can_use_skill(-1) and not simulation.can_use_skill(20),
				"Only assigned charged skill slots can be offered as skill actions")
			tests.check(simulation.snapshot().turn_number == 0 and simulation.snapshot().light == 0,
				"Reading available actions does not execute a turn")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.can_use_skill(0), "The caller can offer a skill as soon as its charge completes")
			var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			tests.check(result.state.turn_number == 1 and result.state.enemies[0].health == 14
				and not simulation.can_use_skill(0), "An offered action executes and returns its consequences directly")
		)

		await tests.it("casts while frozen and keeps the answer streak for bonus light", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy(30)
			enemy.skills = [_skill("ice", [StorySkills.effect(SkillEffectData.Kind.FREEZE, 2)])]
			enemy.skills[0].cooldown = 3
			var attack: SkillSlotData = _slot(_skill("blast", [StorySkills.damage(2)]), 2)
			var simulation: BattleSimulation = _start([enemy], [attack])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(second.state.player.status_turns(SkillEffectData.Kind.FREEZE) == 1
				and second.state.combo == 2 and second.state.light == 2, "A blocked weapon hit still counts as a correct answer")
			var cast: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0, 0)
			tests.check(cast.state.enemies[0].health == 24 and cast.state.light == 0 and cast.state.combo == 2
				and cast.state.player.status_turns(SkillEffectData.Kind.FREEZE) == 1,
				"The card deals four damage and spends only light, preserving freeze and combo")
			var third: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(third.state.enemies[0].health == 24 and third.state.combo == 3 and third.state.light == 5
				and third.state.player.status_turns(SkillEffectData.Kind.FREEZE) == 0
				and _types(third).count(Constants.BattleEventType.ACTION_BLOCKED) == 1,
				"Freeze cancels the weapon hit, but the third correct answer fills the empty light meter")
		)

		await tests.it("keeps stored light after a mistake resets the streak", func() -> void:
			var combo: SkillSlotData = _slot(_skill("ready_combo", [StorySkills.damage(2)]),
				2)
			var simulation: BattleSimulation = _start([StoryBattle.enemy(30)], [combo])
			if simulation == null:
				return
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var capped: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(capped.state.light == 5 and capped.state.combo == 3,
				"The third correct answer fills the light meter")
			var failure: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(failure.state.combo == 0 and failure.state.successful_turns == 3 and failure.state.light == 5,
				"A mistake resets the streak but preserves the full meter")
			var used: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			tests.check(used.state.light == 3 and simulation.can_use_skill(0) and used.state.successful_turns == 3,
				"Using the completed combo card leaves enough light to use it again without counting another successful attack")
		)

		await tests.it("chooses living targets automatically", func() -> void:
			var skill: SkillData = _skill("weakest", [StorySkills.damage(2)])
			skill.target_rule = Constants.TargetRule.LOWEST_HEALTH
			var simulation: BattleSimulation = _start([StoryBattle.enemy(12), StoryBattle.enemy(8)], [_slot(skill)])
			if simulation == null:
				return
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			var used: BattleSimulationResult.SkillUsed = result.events[0] as BattleSimulationResult.SkillUsed
			tests.check(result.state.enemies[0].health == 10 and result.state.enemies[1].health == 4 and used.target_slots == [1],
				"A skill automatically chooses the lowest-health enemy without a target argument")
			var area: SkillData = _skill("area", [StorySkills.damage(1.5, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.ALL_OPPONENTS)])
			simulation = _start([StoryBattle.enemy(12), StoryBattle.enemy(8)], [_slot(area)])
			if simulation == null:
				return
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			result = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			used = result.events[0] as BattleSimulationResult.SkillUsed
			tests.check(result.state.enemies[0].health == 7 and result.state.enemies[1].health == 5
				and used.target_slots == [0, 1] and result.events.size() == 3,
				"An area skill returns one skill event and two explicit health changes")
			var shielded: EnemyData = StoryBattle.enemy(8)
			shielded.skills = [_skill("enemy_shield", [StorySkills.shield_effect(5, SkillEffectData.Target.SELF)])]
			shielded.skills[0].cooldown = 1
			simulation = _start([shielded, StoryBattle.enemy(8)], [_slot(area)])
			if simulation == null:
				return
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			# The first actor shields itself, then the ordinary attack consumes part of it.
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			result = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			used = result.events[0] as BattleSimulationResult.SkillUsed
			tests.check(used.target_slots == [0, 1] and result.state.enemies[0].health == 8 and result.state.enemies[1].health == 5
				and result.state.enemies[0].shield_amount() == 0,
				"Area playback includes a shielded recipient as well as the unshielded recipient")
		)

		await tests.it("ticks poison on each answer but not between cards", func() -> void:
			var poison: SkillSlotData = _slot(_skill("poisoner_venom_spit", [StorySkills.damage(1, SkillEffectData.Kind.POISON, 2)]))
			var shield: SkillSlotData = _slot(_skill("common_shield", [StorySkills.shield_effect(3, SkillEffectData.Target.SELF)]),
				1, Constants.SkillKind.SUPPORT)
			var simulation: BattleSimulation = _start([StoryBattle.enemy(22)], [poison, shield])
			if simulation == null:
				return
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var applied: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			tests.check(applied.state.enemies[0].health == 18
				and applied.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 2
				and _types(applied) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.STATUS_APPLIED],
				"New poison is applied but does not immediately tick on its application turn")
			var status: BattleSimulationResult.StatusChanged = applied.events[1] as BattleSimulationResult.StatusChanged
			status.status.shield_hp = 99
			var protected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(protected.state.turn_number == 2 and protected.state.enemies[0].health == 18
				and protected.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 2 and protected.state.player.shield_amount() == 3
				and _types(protected) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.STATUS_APPLIED],
				"Using another skill executes its effect without ticking poison or spending its duration")
			var counter: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(counter.state.enemies[0].health == 16 and counter.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 1
				and _types(counter).has(Constants.BattleEventType.EFFECT_TICKED),
				"A mistake advances poison before the enemy acts")
			var tick: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(tick.state.enemies[0].health == 12 and tick.state.enemies[0].statuses.is_empty(),
				"An ordinary player attack deals its two damage before the final two-damage poison tick")
			tests.check(_types(tick) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.HEALTH_CHANGED,
				Constants.BattleEventType.EFFECT_TICKED, Constants.BattleEventType.HEALTH_CHANGED, Constants.BattleEventType.STATUS_REMOVED,
				Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.DAMAGE_ABSORBED, Constants.BattleEventType.STATUS_CHANGED],
				"Playback sees the ordinary hit, the poison tick, the new HP and the remaining duration in order")
			var damage: BattleSimulationResult.HealthChanged = tick.events[3] as BattleSimulationResult.HealthChanged
			tests.check(damage.previous_health == 14 and damage.health == 12 and damage.cause == SkillEffectData.Kind.POISON,
				"Poison playback carries final HP and its cause, not a calculation to run")
			var expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(expired.state.enemies[0].health == 10 and expired.state.enemies[0].statuses.is_empty()
				and not _types(expired).has(Constants.BattleEventType.EFFECT_TICKED),
				"Poison does not tick after expiry")
		)

		await tests.it("keeps independent periodic instances", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy(30, 2)
			var burn: SkillEffectData = StorySkills.damage(1, SkillEffectData.Kind.BURN, 2)
			burn.damage_type = SkillEffectData.DamageType.MAGICAL
			enemy.skills = [_skill("enemy_periodic", [StorySkills.damage(0.5, SkillEffectData.Kind.POISON, 2), burn])]
			var simulation: BattleSimulation = _start([enemy], [_slot(_skill("ice", [StorySkills.effect(SkillEffectData.Kind.FREEZE, 1)]))], 30)
			if simulation == null:
				return
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var reapplied: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(reapplied.state.player.health == 28 and reapplied.state.player.statuses.size() == 4,
				"Repeated poison and burn each create an independent instance without refreshing the older instances")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			var tick: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(tick.state.player.health == 24 and tick.state.player.statuses.size() == 2
				and tick.state.player.status_turns(SkillEffectData.Kind.POISON) == 1
				and tick.state.player.status_turns(SkillEffectData.Kind.BURN) == 1,
				"All four periodic instances tick, and only the older poison and burn expire")
		)

		await tests.it("orders mixed periodic playback with its own recipients", func() -> void:
			var poison: SkillEffectData = StorySkills.damage(1, SkillEffectData.Kind.POISON, 2)
			var bleeding: SkillEffectData = StorySkills.damage(1.5, SkillEffectData.Kind.POISON, 2)
			bleeding.damage_symbol = Constants.DamageSymbol.BLEEDING
			var skill: SkillData = _skill("poison_and_bleeding", [poison, bleeding])
			var simulation: BattleSimulation = _start([StoryBattle.enemy(30)], [_slot(skill)])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			var before: BattleSimulationState = simulation.snapshot()
			var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var ticks: Array[BattleSimulationResult.EffectTicked] = []
			var damage: Array[int] = []
			for event: BattleSimulationResult.Event in result.events:
				if event is BattleSimulationResult.EffectTicked:
					ticks.append(event as BattleSimulationResult.EffectTicked)
				elif event is BattleSimulationResult.HealthChanged:
					var changed: BattleSimulationResult.HealthChanged = event as BattleSimulationResult.HealthChanged
					damage.append(changed.previous_health - changed.health)
			tests.check(ticks.size() == 2 and ticks[0].effect == poison and ticks[1].effect == bleeding
				and ticks[0].effect_kind == ticks[1].effect_kind,
				"Poison and bleeding retain their individual immutable effect data despite sharing a calculation kind")
			tests.check(damage == [2, 2, 3, 1] and result.state.enemies[0].health == 21,
				"Separately presented periodic instances preserve their damage and the turn's final HP")
			_check_health_playback(before, result)
		)

		await tests.it("resolves shield freeze and reflection in attack order", func() -> void:
			var shield: SkillSlotData = _slot(_skill("barrier", [StorySkills.shield_effect(4, SkillEffectData.Target.SELF)]))
			var freeze: SkillSlotData = _slot(_skill("freeze", [StorySkills.effect(SkillEffectData.Kind.FREEZE, 1)]))
			var reflect: SkillSlotData = _slot(_skill("reflect", [StorySkills.damage(1.5, SkillEffectData.Kind.REFLECT, 1, SkillEffectData.Target.SELF)]))
			var simulation: BattleSimulation = _start([StoryBattle.enemy(34, 4)], [shield, freeze, reflect], 32, 2)
			if simulation == null:
				return
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			var blocked: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(blocked.state.player.health == 20 and blocked.state.player.shield_amount() == 0
				and _types(blocked).has(Constants.BattleEventType.DAMAGE_ABSORBED)
				and not _types(blocked).has(Constants.BattleEventType.HEALTH_CHANGED),
				"Four shield HP absorb the four-damage incoming attack and are exhausted")
			var absorbed: BattleSimulationResult.DamageAbsorbed = blocked.events[1] as BattleSimulationResult.DamageAbsorbed
			tests.check(absorbed.slot == Constants.BATTLE_PLAYER_SLOT and absorbed.amount == 4,
				"Shield playback receives the actual four HP of absorbed damage")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			blocked = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(blocked.state.player.health == 20 and blocked.state.enemies[0].status_turns(SkillEffectData.Kind.FREEZE) == 0
				and _types(blocked) == [Constants.BattleEventType.ACTION_BLOCKED, Constants.BattleEventType.STATUS_REMOVED],
				"Freeze cancels the entire enemy action and reports only the block and consumed status")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			var reflected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(reflected.state.player.health == 16 and reflected.state.enemies[0].health == 25
				and reflected.state.player.status_turns(SkillEffectData.Kind.REFLECT) == 0,
				"Reflection is resolved inside the same enemy turn and consumes its charge")
			var found: bool = false
			for event: BattleSimulationResult.Event in reflected.events:
				if event is BattleSimulationResult.HealthChanged:
					var changed: BattleSimulationResult.HealthChanged = event as BattleSimulationResult.HealthChanged
					found = found or (changed.slot == 0 and changed.health == 25 and changed.cause == SkillEffectData.Kind.REFLECT)
			tests.check(found, "The presenter's health event identifies reflected damage without exposing the solver")
		)

		await tests.it("applies healing and stat modifiers to their recipients", func() -> void:
			var heal: SkillSlotData = _slot(_skill("common_heal", [StorySkills.healing(0.2, SkillEffectData.Target.SELF)]))
			var buff: SkillEffectData = StorySkills.stat_change(0.3, 1, SkillEffectData.Target.SELF)
			buff.modified_stat = Constants.CombatStat.STRENGTH
			buff.modifier_sign = 1
			var simulation: BattleSimulation = BattleSimulation.create(_stats(), STRIKE, [heal, _slot(_skill("strength", [buff]))], [
				StoryBattle.wave([StoryBattle.enemy(2)]), StoryBattle.wave([StoryBattle.enemy(30, 4)])])
			if simulation == null:
				return
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.is_skill_ready(0) and not simulation.can_use_skill(0)
				and simulation.snapshot().turn_number == 1 and simulation.snapshot().light == 1,
				"A charged pure heal is not offered at full health; querying availability keeps the charge")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.can_use_skill(0), "Taking damage makes the charged heal available to the caller")
			var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			tests.check(healed.state.player.health == 20 and (healed.events[1] as BattleSimulationResult.HealthChanged).cause == SkillEffectData.Kind.HEAL,
				"A healing turn returns the already healed HP and the healing cause")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var boosted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(boosted.state.enemies[0].health == 25 and boosted.state.player.stat_value(Constants.CombatStat.STRENGTH) == 2,
				"A one-turn strength modifier affects the next attack then expires")
			var ordinary: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(ordinary.state.enemies[0].health == 23,
				"The following attack uses base strength without carrying any fraction from the previous hit")
		)

		await tests.it("orders enemy skills and burning ticks", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy(30, 2)
			enemy.skills = [_skill("enemy_burn", [StorySkills.damage(1), StorySkills.damage(1, SkillEffectData.Kind.BURN, 2)])]
			enemy.skills[0].cooldown = 2
			var guard: SkillSlotData = _slot(_skill("small_guard", [StorySkills.shield_effect(2, SkillEffectData.Target.SELF)]))
			var simulation: BattleSimulation = _start([enemy], [guard], 24)
			if simulation == null:
				return
			var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(result.state.player.health == 22 and _types(result) == [Constants.BattleEventType.SKILL_USED,
				Constants.BattleEventType.HEALTH_CHANGED, Constants.BattleEventType.STATUS_APPLIED],
				"The enemy's one skill deals its direct hit and applies burn in the same response")
			result = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(result.state.player.health == 18 and result.state.player.status_turns(SkillEffectData.Kind.BURN) == 1,
				"An existing burn ticks on the next ordinary player attack, not on application")
			result = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			tests.check(result.state.player.health == 18 and result.state.player.shield_amount() == 2
				and result.state.player.status_turns(SkillEffectData.Kind.BURN) == 1
				and not _types(result).has(Constants.BattleEventType.EFFECT_TICKED),
				"Applying a shield does not tick burn or spend its remaining duration")
			result = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(result.state.player.health == 16 and result.state.player.shield_amount() == 0
				and result.state.player.status_turns(SkillEffectData.Kind.BURN) == 0,
				"The final two-damage burn tick spends two shield HP instead of health and then expires")
			var freeze: SkillSlotData = _slot(_skill("cancel_sequence", [StorySkills.effect(SkillEffectData.Kind.FREEZE, 1)]))
			enemy.skills[0].cooldown = 1
			simulation = _start([enemy], [freeze])
			if simulation == null:
				return
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			result = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(result.state.player.health == 16 and result.state.player.status_turns(SkillEffectData.Kind.BURN) == 1
				and _types(result).has(Constants.BattleEventType.ACTION_BLOCKED) and not _types(result).has(Constants.BattleEventType.SKILL_USED),
				"One freeze charge cancels the selected enemy response")
			result = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(result.state.player.health == 12 and result.state.player.status_turns(SkillEffectData.Kind.BURN) == 2
				and (result.events[_types(result).find(Constants.BattleEventType.SKILL_USED)] as BattleSimulationResult.SkillUsed).skill.id == "enemy_burn",
				"After a cancelled response the enemy repeats its one skill, including its hit and burn")
		)

		await tests.it("limits area damage and debuffs to the panda", func() -> void:
			var wave_maker: EnemyData = StoryBattle.enemy(100, 3)
			wave_maker.magic = 8
			wave_maker.skills = [preload("res://game_data/skill/ice/pool_wave.tres")]
			var companion: SkillData = _skill("companion", [])
			companion.pet = PetData.new()
			companion.pet.actor = StoryBattle.enemy(10)
			companion.pet.actor.magic_defense = 2
			var simulation: BattleSimulation = _start([wave_maker], [_slot(companion)])
			var splashed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var used: BattleSimulationResult.SkillUsed = splashed.events[0] as BattleSimulationResult.SkillUsed
			tests.check(used.skill.id == "ice_pool_wave"
				and used.target_slots == [Constants.BATTLE_PLAYER_SLOT]
				and splashed.state.player.health == 16 and splashed.state.player.pet.health == 10,
				"The pool wave hits only the panda")
			tests.check(splashed.state.player.pet.modifier_turns(Constants.CombatStat.MAGIC_DEFENSE, -1) == 0
				and splashed.state.player.modifier_turns(Constants.CombatStat.MAGIC_DEFENSE, -1) == 1,
				"Only the panda loses defense")
		)

		await tests.it("combines enemy effects into one action", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy(34)
			enemy.magic = 12
			enemy.skills = [preload("res://game_data/skill/lab/enemy_broth.tres")]
			var simulation: BattleSimulation = _start([enemy], [], 100)
			var applied: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(applied.state.player.health == 90 and applied.state.player.status_turns(SkillEffectData.Kind.VULNERABILITY) == 1,
				"The first hit applies one vulnerability stack after the damage")
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(first.state.player.health == 87 and second.state.player.health == 86
				and first.state.player.status_turns(SkillEffectData.Kind.VULNERABILITY) == 0,
				"The next direct hit spends vulnerability and adds two damage once")
			var repeated: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(repeated.state.player.health == 76 and repeated.state.player.status_turns(SkillEffectData.Kind.VULNERABILITY) == 1,
				"The next special reapplies vulnerability")
			for result: BattleSimulationResult in [applied, repeated]:
				tests.check(_types(result).count(Constants.BattleEventType.SKILL_USED) == 1
					and (result.events[0] as BattleSimulationResult.SkillUsed).skill == enemy.skills[0],
					"An enemy with one action repeats that skill without an extra basic attack")
		)

		await tests.it("keeps a companion through mistakes without charging a card", func() -> void:
			var skill: SkillData = _skill("companion", [])
			skill.pet = PetData.new()
			skill.pet.actor = StoryBattle.enemy(10, 4)
			var simulation: BattleSimulation = _start([StoryBattle.enemy(100, 5)], [_slot(skill)])
			tests.check(simulation.snapshot().player.pet.health == 10, "The companion is present before the first answer")
			var hit: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(hit.state.player.health == 15 and hit.state.player.pet.health == 10, "A mistake damages the panda alone")
			var answer: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(answer.state.enemies[0].health == 94 and answer.state.light == 1
				and not simulation.can_use_skill(0), "Both attack without charging a pet card")
		)

		await tests.it("reflects only the panda strike and leaves the companion unharmed", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy(100, 5)
			enemy.skills = [_skill("reflect", [StorySkills.damage(1.0, SkillEffectData.Kind.REFLECT, 2, SkillEffectData.Target.SELF)])]
			enemy.skills[0].cooldown = 1
			var companion: SkillData = _skill("companion", [])
			companion.pet = PetData.new()
			companion.pet.actor = StoryBattle.enemy(10, 4)
			var simulation: BattleSimulation = _start([enemy], [_slot(companion)], 35)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var answer: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(answer.state.player.health == 25 and answer.state.player.pet.health == 10
				and answer.state.enemies[0].health == 94 and answer.state.enemies[0].status_turns(SkillEffectData.Kind.REFLECT) == 1,
				"Only the panda takes reflected damage and consumes a reflection charge")
		)

		await tests.it("exposes every enemy to a magical follow-up after the pet volley", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy(100)
			enemy.magic_defense = 4
			var stats: CharacterData = _stats(100)
			stats.magic = 20
			var magic: SkillEffectData = StorySkills.damage(1, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.ALL_OPPONENTS)
			magic.damage_type = SkillEffectData.DamageType.MAGICAL
			var exposure: SkillEffectData = StorySkills.stat_change(0.5, 1, SkillEffectData.Target.ALL_OPPONENTS)
			exposure.modified_stat = Constants.CombatStat.MAGIC_DEFENSE
			var pet_action: SkillData = _skill("fixture_volley", [magic, exposure])
			var pet: PetData = PetData.new()
			pet.actor = StoryBattle.enemy()
			pet.actor.magic = 7
			pet.actor.skills = [pet_action]
			var companion: SkillData = _skill("companion", [])
			companion.pet = pet
			var slots: Array[SkillSlotData] = [
				_slot(companion),
				_slot(_skill("fixture_magical_followup", [magic]))]
			var simulation: BattleSimulation = BattleSimulation.create(stats, STRIKE, slots, [StoryBattle.wave([enemy, enemy])])
			var volley: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(volley.state.enemies[0].health == 95 and volley.state.enemies[1].health == 97,
				"The pet's own seven intellect deals three damage through four defense before exposure")
			var used: BattleSimulationResult.SkillUsed
			for event: BattleSimulationResult.Event in volley.events:
				if event is BattleSimulationResult.SkillUsed and (event as BattleSimulationResult.SkillUsed).source_slot == Constants.BATTLE_PET_SLOT:
					used = event as BattleSimulationResult.SkillUsed
			tests.check(used != null and used.skill == pet_action and used.target_slots == [0, 1],
				"The actual pet action reports both enemies as recipients for playback")
			for index: int in 2:
				tests.check(volley.state.enemies[index].stat_value(Constants.CombatStat.MAGIC_DEFENSE) == 2.0
					and volley.state.enemies[index].modifier_turns(Constants.CombatStat.MAGIC_DEFENSE, -1) == 1
					and volley.state.enemies[index].modifier_turns(Constants.CombatStat.MAGIC, -1) == 0,
					"Exposure halves defense for one incoming magical hit without weakening outgoing intellect: %d" % index)
			var followup: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(followup.state.enemies[0].health == 77 and followup.state.enemies[1].health == 79,
				"The twenty-power follow-up deals eighteen damage to each exposed enemy instead of sixteen")
			for index: int in 2:
				tests.check(followup.state.enemies[index].modifier_turns(Constants.CombatStat.MAGIC_DEFENSE, -1) == 0,
					"Each recipient independently spends its one exposure on an incoming magical hit: %d" % index)
		)

		await tests.it("burns the group without refreshing expired pet empowerment", func() -> void:
			var stats: CharacterData = _stats(100)
			stats.magic = 20
			var hit: SkillEffectData = StorySkills.damage(0.5, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.ALL_OPPONENTS)
			hit.damage_type = SkillEffectData.DamageType.MAGICAL
			var burn: SkillEffectData = StorySkills.damage(0.5, SkillEffectData.Kind.BURN, 1, SkillEffectData.Target.ALL_OPPONENTS)
			burn.damage_type = SkillEffectData.DamageType.MAGICAL
			var pet: PetData = PetData.new()
			pet.actor = StoryBattle.enemy()
			pet.actor.magic = 7
			pet.actor.skills = [_skill("fixture_burning_volley", [hit, burn])]
			var companion: SkillData = _skill("companion", [])
			companion.pet = pet
			var slots: Array[SkillSlotData] = [
				_slot(companion)]
			var simulation: BattleSimulation = BattleSimulation.create(stats, STRIKE, slots,
				[StoryBattle.wave([StoryBattle.enemy(1000), StoryBattle.enemy(1000)])])
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(first.state.enemies[0].health == 994 and first.state.enemies[1].health == 996
				and not _types(first).has(Constants.BattleEventType.EFFECT_TICKED),
				"The first volley rounds half of seven intellect to four damage without an immediate burn tick")
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(second.state.enemies[0].health == 984 and second.state.enemies[1].health == 988
				and _types(second).count(Constants.BattleEventType.EFFECT_TICKED) == 2,
				"The next answer deals a four-point hit and the preceding four-point burn tick to each enemy")
			tests.check(second.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 7.0
				and second.state.player.pet.modifier_turns(Constants.CombatStat.MAGIC, 1) == 0,
				"Repeated automatic actions do not add a self intellect buff")
		)

		await tests.it("keeps pet statuses and earlier snapshots independent", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(23, 3)
			var companion: SkillData = _skill("companion", [])
			companion.pet = content
			var modifier: SkillEffectData = StorySkills.stat_change(0.3, 2, SkillEffectData.Target.PET)
			modifier.modified_stat = Constants.CombatStat.STRENGTH
			modifier.modifier_sign = 1
			var boost: SkillData = _skill("boost", [modifier])
			var guard: SkillData = _skill("pet_heal", [StorySkills.healing(0.2, SkillEffectData.Target.PET)])
			var enemy: EnemyData = StoryBattle.enemy(100, 2)
			enemy.skills = [_skill("poisoner_venom_spit", [StorySkills.damage(1), StorySkills.damage(0.5, SkillEffectData.Kind.POISON, 2)])]
			var stats: CharacterData = _stats(43)
			stats.magic = 3
			var slots: Array[SkillSlotData] = [_slot(companion), _slot(boost), _slot(guard)]
			var simulation: BattleSimulation = BattleSimulation.create(stats, STRIKE, slots, [StoryBattle.wave([enemy])])
			if not tests.check(simulation != null, "The shared-combatant fixture creates a simulation"):
				return
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var spawned: BattleSimulationResult = simulation.opening_result()
			var actor: BattleCombatantState = spawned.state.actor(Constants.BATTLE_PET_SLOT)
			tests.check(actor == spawned.state.player.pet and actor.health == 23 and actor.attack_power() == 3,
				"The pet slot contains the same ordinary combatant, with its own twenty-three HP and three strength")
			var poisoned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(poisoned.state.player.pet.health == 23 and poisoned.state.player.pet.statuses.is_empty(),
				"Poison stays on the panda")
			tests.check(not simulation.can_use_skill(2), "A healthy companion needs no healing")
			var boosted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(is_equal_approx(boosted.state.player.pet.stat_value(Constants.CombatStat.STRENGTH), 3.9) and boosted.state.player.pet.shield_amount() == 0
				and boosted.state.player.pet.health == 23 and boosted.state.player.pet.status_turns(SkillEffectData.Kind.POISON) == 0,
				"A pet-targeted modifier increases its own strength without advancing poison")
			var assisted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(assisted.state.enemies[0].health == 89 and is_equal_approx(assisted.state.player.pet.stat_value(Constants.CombatStat.STRENGTH), 3.9)
				and assisted.state.player.pet.health == 23 and assisted.state.player.pet.statuses.size() == 1,
				"The boosted pet attacks after the panda without taking poison damage")
			var expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(expired.state.enemies[0].health == 83 and expired.state.player.pet.attack_power() == 3,
				"The second boosted attack spends the last temporary modifier turn without changing the pet's own strength")
			tests.check(actor.health == 23 and actor.statuses.is_empty()
				and actor.attack_power() == 3,
				"Later pet damage and temporary statuses never mutate the earlier snapshot")
			actor.health = 1
			tests.check(simulation.snapshot().player.pet.health == 23 and content.actor.strength == 3 and content.actor.max_health == 23,
				"Changing a pet snapshot cannot alter live health or shared companion content")
		)

		await tests.it("opens the next wave without damaging its new actors", func() -> void:
			var stats: CharacterData = _stats(20, 2)
			var first: EnemyData = StoryBattle.enemy(2, 3)
			var second: EnemyData = StoryBattle.enemy(5, 2)
			var slots: Array[SkillSlotData] = []
			var waves: Array[BattleWaveData] = [StoryBattle.wave([first]), StoryBattle.wave([second])]
			var simulation: BattleSimulation = BattleSimulation.create(stats, STRIKE, slots, waves)
			if not tests.check(simulation != null, "A two-wave simulation can be created without a level scene"):
				return
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var before: BattleSimulationState = simulation.snapshot()
			var next: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			_check_health_playback(before, next)
			tests.check(next.state.wave_index == 1 and next.state.player.health == 17
				and next.state.enemies[0].health == 5 and next.state.outcome == Constants.BattleOutcome.ACTIVE,
				"A lethal hit changes waves without healing or retaliation from either wave")
			tests.check(_types(next) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.HEALTH_CHANGED,
				Constants.BattleEventType.ACTOR_DEFEATED, Constants.BattleEventType.WAVE_STARTED, Constants.BattleEventType.ACTOR_SPAWNED],
				"Playback can distinguish the old actor's defeat and the new actor occupying the same slot")
			var old_hit: BattleSimulationResult.HealthChanged = next.events[1] as BattleSimulationResult.HealthChanged
			var spawned: BattleSimulationResult.ActorChanged = next.events[4] as BattleSimulationResult.ActorChanged
			tests.check(old_hit.health == 0 and spawned.slot == 0 and spawned.actor.health == 5,
				"The defeat and arrival keep their own values despite slot reuse")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(spawned.actor.health == 5 and next.state.enemies[0].health == 5,
				"A later hit cannot mutate the saved spawn event or previous final state")
			spawned.actor.health = 0
			tests.check(simulation.snapshot().enemies[0].health == 3, "Spawn-event runtime data is independent of the live actor")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var final: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(final.state.wave_index == 1 and final.state.outcome == Constants.BattleOutcome.VICTORY
				and not _types(final).has(Constants.BattleEventType.WAVE_STARTED)
				and _types(final).count(Constants.BattleEventType.BATTLE_FINISHED) == 1,
				"The last wave finishes from its current index without a separate completed-wave counter")
		)

		await tests.it("preserves allies and charges between waves", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(14, 2)
			var companion: SkillData = _skill("companion", [])
			companion.pet = content
			var boost: SkillEffectData = StorySkills.stat_change(0.5, 4, SkillEffectData.Target.SELF)
			boost.modified_stat = Constants.CombatStat.STRENGTH
			boost.modifier_sign = 1
			var slots: Array[SkillSlotData] = [_slot(companion),
				_slot(_skill("reserve", [StorySkills.shield_effect(1, SkillEffectData.Target.SELF)]),
					3, Constants.SkillKind.SUPPORT),
				_slot(_skill("lasting_strength", [boost]))]
			var simulation: BattleSimulation = BattleSimulation.create(_stats(), STRIKE, slots, [
				StoryBattle.wave([StoryBattle.enemy(12, 3)]), StoryBattle.wave([StoryBattle.enemy(20)])])
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var before: BattleSimulationState = simulation.snapshot()
			var next: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			_check_health_playback(before, next)
			tests.check(next.state.wave_index == 1 and next.state.player.health == 8
				and next.state.player.pet != null and next.state.player.pet.health == 14
				and next.state.player.pet.data == before.player.pet.data and content.actor.max_health == 14,
				"Clearing a wave retains the wounded panda and the same unharmed companion")
			tests.check(next.state.light == 2 and next.state.combo == 2
				and next.state.successful_turns == 3 and not simulation.is_skill_ready(1) and simulation.is_skill_ready(2),
				"A wave transition retains light, the answer streak and successful-answer count")
			tests.check(next.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 2
				and next.state.player.stat_value(Constants.CombatStat.STRENGTH) == 3.0
				and next.state.enemies[0].health == 20 and next.state.player.health == before.player.health,
				"Allied buffs and current HP persist while the new enemy waits")
		)

		await tests.it("plays three authored boss forms in sequence", func() -> void:
			var boss: EnemyData = StoryBattle.enemy(2, 3)
			boss.id = "fixture_boss"
			boss.role = Constants.EnemyRole.BOSS
			boss.money_reward = 0
			var helper: EnemyData = StoryBattle.enemy(4, 1)
			var second: EnemyData = boss.duplicate() as EnemyData
			second.id = "second_form"
			var final_form: EnemyData = boss.duplicate() as EnemyData
			final_form.id = "final_form"
			final_form.money_reward = 12
			var basic: SkillData = preload("res://game_data/skill/basic_attack.tres").duplicate() as SkillData
			basic.target_rule = Constants.TargetRule.LOWEST_HEALTH
			var simulation: BattleSimulation = BattleSimulation.create(_stats(), basic, [], [
				StoryBattle.wave([boss, helper]), StoryBattle.wave([second]), StoryBattle.wave([final_form])])
			var initial: BattleSimulationState = simulation.snapshot()
			tests.check(initial.enemies[Constants.FORM_ACTOR_SLOT].data.id == "fixture_boss"
				and initial.enemies[0].health == 4 and initial.wave_index == 0,
				"The first real boss wave reserves the boss slot and contains its ordinary guard")
			var counter: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(counter.state.player.health == 16
				and (counter.events[0] as BattleSimulationResult.SkillUsed).source_slot == 0,
				"A guard participates in the normal enemy action queue instead of idling behind a boss")
			var fallen_boss: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(fallen_boss.state.wave_index == 0 and fallen_boss.state.enemies[Constants.FORM_ACTOR_SLOT].health == 0
				and fallen_boss.state.enemies[0].health == 4 and not _types(fallen_boss).has(Constants.BattleEventType.WAVE_STARTED),
				"Defeating a boss does not skip the surviving guard or start the next wave")
			counter = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(counter.state.player.health == 14
				and (counter.events[0] as BattleSimulationResult.SkillUsed).source_slot == 0,
				"The action queue skips the defeated boss")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var changed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(changed.state.wave_index == 1 and changed.state.player.health == 13
				and changed.state.enemies[Constants.FORM_ACTOR_SLOT].data == second
				and _types(changed).count(Constants.BattleEventType.WAVE_STARTED) == 1
				and not _types(changed).has(Constants.BattleEventType.BATTLE_FINISHED),
				"Clearing the guard starts the second wave without healing or ending the battle")
			var last_wave: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(last_wave.state.wave_index == 2 and last_wave.state.player.health == 13
				and last_wave.state.enemies[Constants.FORM_ACTOR_SLOT].data == final_form,
				"Clearing the second form advances to the third wave")
			var victory: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(victory.state.outcome == Constants.BattleOutcome.VICTORY and victory.state.wave_index == 2
				and victory.state.enemies[Constants.FORM_ACTOR_SLOT].health == 0
				and _types(victory).count(Constants.BattleEventType.ACTOR_DEFEATED) == 1,
				"Only the third cleared boss wave completes the battle")
			var defeated: BattleSimulationResult.ActorDefeated = victory.events[2] as BattleSimulationResult.ActorDefeated
			tests.check(defeated.enemy_source.money_reward == 12 and boss.money_reward == 0 and second.money_reward == 0,
				"Only the final form's defeat carries the boss bounty")
		)

		await tests.it("tracks cooldowns independently when one of two identical enemies freezes", func() -> void:
			var quick: SkillData = _skill("quick", [StorySkills.damage(2)])
			var heavy: SkillData = _skill("heavy", [StorySkills.damage(3)])
			quick.cooldown = 1
			heavy.cooldown = 2
			var enemy: EnemyData = StoryBattle.enemy(50)
			enemy.skills = [quick, heavy]
			var freeze: SkillData = _skill("ice", [StorySkills.effect(SkillEffectData.Kind.FREEZE, 1)])
			var simulation: BattleSimulation = _start([enemy, enemy], [_slot(freeze, 2)], 50)
			var opening: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var waiting: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(opening.state.player.health == 40 and waiting.state.player.health == 38,
				"Both copies use both skills immediately, then fall back to ordinary strikes")
			var cast: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0, 1)
			tests.check(cast.state.turn_number == 2 and cast.state.player.health == 38,
				"Targeting the second copy costs light but does not advance either cooldown")
			var skipped: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(skipped.state.player.health == 36 and _types(skipped).count(Constants.BattleEventType.ACTION_BLOCKED) == 1,
				"Only the first enemy uses the quick attack on answer three")
			var next: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(next.state.player.health == 28 and _types(next).count(Constants.BattleEventType.SKILL_USED) == 3,
				"Both heavy attacks return; only the enemy that skipped its action still has a quick attack")
		)

		await tests.it("orders enemies and chooses an injured ally for support", func() -> void:
			var first: EnemyData = StoryBattle.enemy(100, 1)
			first.skills = [_skill("heavy", [StorySkills.damage(2)])]
			first.skills[0].cooldown = 2
			var simulation: BattleSimulation = _start([first, StoryBattle.enemy(100, 2), StoryBattle.enemy(100, 3)], [], 40)
			var sources: Array[int] = []
			var actions: Array[String] = []
			for turn: int in 4:
				var response: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
				tests.check(_types(response).count(Constants.BattleEventType.SKILL_USED) == 3,
					"Each mistake causes three enemy actions")
				for event: BattleSimulationResult.Event in response.events:
					if event is BattleSimulationResult.SkillUsed:
						sources.append(event.source_slot)
						actions.append(event.skill.id)
			tests.check(sources == [0, 1, 2, 0, 1, 2, 0, 1, 2, 0, 1, 2] and actions[0] == "heavy" and actions[9] == "heavy" and actions.count("heavy") == 2,
				"All enemies respond in slot order and the heavy strike skips two responses after use")
			var healer: EnemyData = StoryBattle.enemy(10, 1)
			healer.skills = [_skill("fixture_ally_mend", [StorySkills.healing(0.1, SkillEffectData.Target.ALLY)])]
			simulation = _start([StoryBattle.enemy(6, 1), healer])
			var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var used: BattleSimulationResult.SkillUsed = healed.events[4] as BattleSimulationResult.SkillUsed
			tests.check(used.source_slot == 1 and used.skill.id == "fixture_ally_mend" and healed.state.enemies[0].health == 5,
				"A queued rear healer restores one HP from ten percent of its wounded ally's six-HP maximum")
		)

		await tests.it("protects healthy allies then heals the whole living squad without stacking armor", func() -> void:
			var armor: SkillEffectData = StorySkills.stat_addition(1, 2, SkillEffectData.Target.ALL_ALLIES)
			armor.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
			armor.modifier_sign = 1
			var support: EnemyData = StoryBattle.enemy(20)
			support.skills = [_skill("party_recovery", [
				StorySkills.healing(0.2, SkillEffectData.Target.ALL_ALLIES), armor])]
			support.skills[0].cooldown = 2
			var basic: SkillData = _skill("party_hit", [StorySkills.damage(3, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.ALL_OPPONENTS)])
			var simulation: BattleSimulation = BattleSimulation.create(_stats(40), basic, [], [
				StoryBattle.wave([support, StoryBattle.enemy(30, 2), StoryBattle.enemy(2)])])
			var protected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var used: BattleSimulationResult.SkillUsed = protected.events[0] as BattleSimulationResult.SkillUsed
			tests.check(used.source_slot == 0 and used.target_slots == [0, 1, 2]
				and _types(protected).count(Constants.BattleEventType.HEALTH_CHANGED) == 2
				and _types(protected).count(Constants.BattleEventType.STATUS_APPLIED) == 3
				and protected.state.player.health == 37,
				"At full HP one support action protects all three allies without a fake heal or an attack on the panda")
			var wounded: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(wounded.state.enemies[0].health == 15 and wounded.state.enemies[1].health == 25
				and wounded.state.enemies[2].health == 0
				and wounded.state.enemies[0].modifier_turns(Constants.CombatStat.PHYSICAL_DEFENSE, 1) == 1,
				"Flat armor reduces a six-damage area hit to five even on zero-defense allies and spends one hit charge")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			used = healed.events[0] as BattleSimulationResult.SkillUsed
			tests.check(used.source_slot == 0 and used.target_slots == [0, 1]
				and healed.state.enemies[0].health == 19 and healed.state.enemies[1].health == 30
				and healed.state.enemies[2].health == 0 and healed.state.enemies[2].statuses.is_empty()
				and _types(healed).count(Constants.BattleEventType.HEALTH_CHANGED) == 3,
				"The next support turn restores each ally's own maximum-HP percentage without overhealing or reviving the defeated member")
			for index: int in 2:
				var actor: BattleCombatantState = healed.state.enemies[index]
				tests.check(actor.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 1.0
					and actor.statuses.size() == 1 and actor.modifier_turns(Constants.CombatStat.PHYSICAL_DEFENSE, 1) == 2,
					"Repeated squad support refreshes one armor bonus to two hits instead of stacking it")
			_check_health_playback(protected.state, wounded)
		)

		await tests.it("combines group healing cleansing and shields in one support action", func() -> void:
			var weakness: SkillEffectData = StorySkills.stat_change(0.3, 2, SkillEffectData.Target.ALL_OPPONENTS)
			weakness.modified_stat = Constants.CombatStat.STRENGTH
			var support: EnemyData = StoryBattle.enemy(20)
			support.skills = [_skill("party_rescue", [
				StorySkills.healing(0.2, SkillEffectData.Target.ALL_ALLIES),
				StorySkills.effect(SkillEffectData.Kind.CLEANSE, 0, SkillEffectData.Target.ALL_ALLIES),
				StorySkills.shield_effect(4, SkillEffectData.Target.ALL_ALLIES)])]
			support.skills[0].cooldown = 1
			var basic: SkillData = _skill("afflicted_party", [
				StorySkills.damage(2, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.ALL_OPPONENTS),
				StorySkills.damage(1, SkillEffectData.Kind.POISON, 2, SkillEffectData.Target.ALL_OPPONENTS), weakness])
			var simulation: BattleSimulation = BattleSimulation.create(_stats(), basic, [], [
				StoryBattle.wave([support, StoryBattle.enemy(40)])])
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var wounded: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(wounded.state.enemies[0].health == 20 and wounded.state.enemies[1].health == 40
				and wounded.state.enemies[0].has_debuff() and wounded.state.enemies[1].has_debuff(),
				"A real area attack breaks the shield and afflicts both support recipients before their rescue")
			var rescued: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var used: BattleSimulationResult.SkillUsed = rescued.events[_types(rescued).find(Constants.BattleEventType.SKILL_USED)] as BattleSimulationResult.SkillUsed
			tests.check(used.source_slot == 0 and used.target_slots == [0, 1]
				and rescued.state.enemies[0].health == 20 and rescued.state.enemies[1].health == 40
				and not rescued.state.enemies[0].has_debuff() and not rescued.state.enemies[1].has_debuff()
				and rescued.state.enemies[0].shield_amount() == 4 and rescued.state.enemies[1].shield_amount() == 4
				and _types(rescued).count(Constants.BattleEventType.SKILL_USED) == 2,
				"One queued support action heals and cleanses both allies and gives each four shield HP")
			_check_health_playback(wounded.state, rescued)
			var blocked: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(blocked.state.enemies[0].health == 20 and blocked.state.enemies[1].health == 40
				and blocked.state.enemies[0].shield_amount() == 0 and blocked.state.enemies[1].shield_amount() == 0
				and _types(blocked).count(Constants.BattleEventType.DAMAGE_ABSORBED) == 2,
				"Both shields actually stop the next area hit and are consumed independently")
		)

		await tests.it("fills vacant and defeated slots only on the summoner's own turn", func() -> void:
			var mini_a: EnemyData = StoryBattle.enemy(2)
			var mini_b: EnemyData = StoryBattle.enemy(4)
			mini_a.money_reward = 0
			mini_b.money_reward = 0
			var boss: EnemyData = StoryBattle.enemy(30)
			boss.role = Constants.EnemyRole.BOSS
			boss.skills = [_summon_skill([mini_a, mini_b], 4)]
			boss.skills[0].cooldown = 2
			var guard: EnemyData = StoryBattle.enemy(30)
			var simulation: BattleSimulation = _start([boss, StoryBattle.enemy(2), guard], [], 50)
			var before: BattleSimulationState = simulation.snapshot()
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(_types(first).count(Constants.BattleEventType.ACTOR_DEFEATED) == 1
				and _types(first).count(Constants.BattleEventType.SKILL_USED) == 3,
				"The guard falls before the summon; new helpers wait until the following answer")
			var used: BattleSimulationResult.SkillUsed = first.events[5] as BattleSimulationResult.SkillUsed
			tests.check(used.source_slot == 4 and used.skill == boss.skills[0] and used.target_slots == [4]
				and first.state.player.health == 49 and first.state.enemies[1].data == guard
				and first.state.enemies[1].health == 30 and first.state.enemies[4].data == boss
				and first.state.enemies[4].health == 30,
				"The boss uses its ordinary summon skill instead of an attack; living actors keep their identity and health")
			tests.check(_types(first).count(Constants.BattleEventType.ACTOR_SPAWNED) == 3
				and first.state.enemies[0].data == mini_a and first.state.enemies[2].data == mini_b
				and first.state.enemies[3].data == mini_a and first.state.enemies[5].data == null,
				"One summon fills three vacant guard positions without using the sixth overlapping boss-formation slot")
			for event: BattleSimulationResult.Event in first.events:
				if event is BattleSimulationResult.ActorChanged:
					var spawn: BattleSimulationResult.ActorChanged = event as BattleSimulationResult.ActorChanged
					tests.check(spawn.source_slot == 4 and spawn.actor.health == spawn.actor.data.max_health
						and spawn.actor.statuses.is_empty(),
						"Each spawn carries its living summoner and a fresh full-health actor for playback")
			_check_health_playback(before, first)
			var second_kill: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(_types(second_kill).count(Constants.BattleEventType.ACTOR_DEFEATED) == 1,
				"A reused slot can be defeated and reported again")
			var mini_turn: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var attacker: BattleSimulationResult.SkillUsed = mini_turn.events[0] as BattleSimulationResult.SkillUsed
			tests.check(attacker.source_slot == 1 and not _types(mini_turn).has(Constants.BattleEventType.ACTOR_SPAWNED)
				and mini_turn.state.enemies[0].health == 0,
				"A guard attacks on its own turn and leaves the vacancy unfilled")
			var refill: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check((refill.events[6] as BattleSimulationResult.SkillUsed).source_slot == 4
				and _types(refill).count(Constants.BattleEventType.ACTOR_SPAWNED) == 1
				and refill.state.enemies[0].health == 2 and second_kill.state.enemies[0].health == 0,
				"Only the boss's next queued turn refills the defeated mini's position")
			for guard_action: int in 2:
				simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var before_full: BattleSimulationState = simulation.snapshot()
			var full: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(full.events.size() == 9 and (full.events[8] as BattleSimulationResult.SkillUsed).source_slot == 4
				and full.state.player.health == before_full.player.health - 4,
				"A full formation still spends the boss's skill turn, without replacement actors or a fallback attack")
		)

		await tests.it("lets an ordinary monster summon a fixed number within the formation capacity", func() -> void:
			var summoner: EnemyData = StoryBattle.enemy(30)
			var mini_a: EnemyData = StoryBattle.enemy(2)
			var mini_b: EnemyData = StoryBattle.enemy(4)
			summoner.skills = [_summon_skill([mini_a, mini_b], 2)]
			summoner.skills[0].cooldown = 2
			var simulation: BattleSimulation = _start([summoner], [], 40)
			var before: BattleSimulationState = simulation.snapshot()
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(_types(first).count(Constants.BattleEventType.ACTOR_SPAWNED) == 2
				and first.state.enemies[1].data == mini_a and first.state.enemies[2].data == mini_b
				and first.state.enemies[3].data == null and first.state.player.health == 40,
				"An ordinary monster uses the same skill to summon exactly two allies instead of filling the field")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(_types(second).count(Constants.BattleEventType.ACTOR_SPAWNED) == 2
				and second.state.enemies[3].data == mini_a and second.state.enemies[4].data == mini_b
				and second.state.enemies[5].data == null,
				"Each cast restarts the authored variant order and adds no more than its count")
			for guard_action: int in 2:
				simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var last: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(_types(last).count(Constants.BattleEventType.ACTOR_SPAWNED) == 1
				and last.state.enemies[5].data == mini_a and last.state.player.health == 18,
				"An ordinary formation may use its sixth position but truncates the cast to its single remaining vacancy")
			_check_health_playback(before, first)
		)

		await tests.it("summons one helper by default and none for a zero count", func() -> void:
			var mini: EnemyData = StoryBattle.enemy(2)
			var skill: SkillData = _skill("default_summon", [
				StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
			skill.enemy_summon = EnemySummonData.new()
			skill.enemy_summon.variants = [mini]
			var summoner: EnemyData = StoryBattle.enemy(30)
			summoner.skills = [skill]
			var simulation: BattleSimulation = _start([summoner], [], 40)
			var before: BattleSimulationState = simulation.snapshot()
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(_types(first).count(Constants.BattleEventType.ACTOR_SPAWNED) == 1
				and first.state.enemies[1].data == mini and first.state.enemies[1].health == 2
				and first.state.enemies[2].data == null and first.state.player.health == 40,
				"An omitted count summons exactly one helper even when five positions are free")
			_check_health_playback(before, first)
			var zero_summoner: EnemyData = StoryBattle.enemy(30)
			zero_summoner.skills = [_summon_skill([mini], 0)]
			var zero_simulation: BattleSimulation = _start([zero_summoner])
			var zero: BattleSimulationResult = zero_simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(zero.events.size() == 1 and zero.events[0] is BattleSimulationResult.SkillUsed
				and zero.state.enemies[1].data == null and zero.state.enemies[5].data == null
				and zero.state.player.health == 20,
				"A zero-count skill spends its turn but summons nobody rather than filling the formation")
		)

		await tests.it("does not summon when reflection defeats the caster during its skill", func() -> void:
			var summoner: EnemyData = StoryBattle.enemy(2)
			var skill: SkillData = _summon_skill([StoryBattle.enemy(2)])
			skill.effects.append(StorySkills.damage(1))
			summoner.skills = [skill]
			var reflection: SkillSlotData = _slot(_skill("summon_reflection",
				[StorySkills.damage(1, SkillEffectData.Kind.REFLECT, 1, SkillEffectData.Target.SELF)]))
			var simulation: BattleSimulation = BattleSimulation.create(_stats(), STRIKE, [reflection],
				[StoryBattle.wave([StoryBattle.enemy(2)]), StoryBattle.wave([summoner, StoryBattle.enemy(4)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(result.state.enemies[0].health == 0 and result.state.enemies[1].health == 4
				and result.state.outcome == Constants.BattleOutcome.ACTIVE
				and not _types(result).has(Constants.BattleEventType.ACTOR_SPAWNED),
				"Reflection defeats the caster during its combined skill, so no allies arrive after its death")
			var after: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(not _types(after).has(Constants.BattleEventType.ACTOR_SPAWNED),
				"The surviving guard cannot use the dead monster's summon skill")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var victory: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(victory.state.outcome == Constants.BattleOutcome.VICTORY,
				"Defeating the surviving guard completes the wave normally")
		)

		await tests.it("charges water once per cast and absorbs the counterattack", func() -> void:
			var wave: SkillData = _skill("wave", [StorySkills.damage(1, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.ALL_OPPONENTS)])
			wave.element = Constants.Element.WATER
			var simulation: BattleSimulation = _start([StoryBattle.enemy(100), StoryBattle.enemy(100)], [], 20, 2, 0, wave)
			for count: int in [1, 2, 0]:
				var state: BattleSimulationState = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK).state
				tests.check(state.player.status_turns(SkillEffectData.Kind.WATER_GUARD) == count,
					"Each wave adds one charge even against two enemies")
			tests.check(simulation.snapshot().player.shield_amount() == 23, "The third charge becomes one bubble")
			var hit: BattleSimulationState = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK).state
			tests.check(hit.player.health == 16 and hit.player.shield_amount() == 21, "The bubble pays for the hit")
		)

		await tests.it("adds vulnerability to pet hits and shares its water guard", func() -> void:
			var venom: SkillData = _skill("venom", [StorySkills.damage(1)])
			venom.element = Constants.Element.POISON
			venom.elemental_hit = true
			var water: SkillData = _skill("water", [StorySkills.damage(1)])
			water.element = Constants.Element.WATER
			var companion: SkillData = _skill("companion", [])
			companion.pet = PetData.new()
			companion.pet.actor = StoryBattle.enemy(10, 4)
			companion.pet.actor.skills = [water]
			var simulation: BattleSimulation = _start([StoryBattle.enemy(500)], [
				_slot(companion)], 20, 2, 0, venom)
			var state: BattleSimulationState = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK).state
			tests.check(state.enemies[0].health == 492, "One weapon hit of 2 and a pet hit of 4 + 2")
			tests.check(state.player.status_turns(SkillEffectData.Kind.WATER_GUARD) == 1
				and state.player.pet.status_turns(SkillEffectData.Kind.WATER_GUARD) == 0, "The panda owns the pet's charge")
			for i: int in 5:
				state = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK).state
			tests.check(state.enemies[0].status_turns(SkillEffectData.Kind.VULNERABILITY) == 5,
				"Six applications leave five stacks")
		)

		await tests.it("discharges into the other opponents only once", func() -> void:
			var spark: SkillData = _skill("spark", [StorySkills.damage(1)])
			spark.element = Constants.Element.LIGHTNING
			spark.elemental_hit = true
			var simulation: BattleSimulation = _start([StoryBattle.enemy(50), StoryBattle.enemy(50), StoryBattle.enemy(50)],
				[], 20, 2, 0, spark)
			var first: BattleSimulationState = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK).state
			tests.check(first.enemies[0].status_turns(SkillEffectData.Kind.CHARGE) == 1 and first.enemies[1].health == 50,
				"The initial bolt marks one target")
			var second: BattleSimulationState = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK).state
			tests.check(second.enemies[0].status_turns(SkillEffectData.Kind.CHARGE) == 0
				and second.enemies[1].health == 49 and second.enemies[2].health == 49,
				"Discharge consumes the mark and hits each secondary recipient once")
			simulation = _start([StoryBattle.enemy(50)], [], 20, 2, 0, spark)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			second = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK).state
			tests.check(second.enemies[0].health == 45 and second.enemies[0].status_turns(SkillEffectData.Kind.CHARGE) == 0,
				"With no secondary target the second bolt overloads the survivor once")
		)

		await tests.it("cancels the summon skill when freeze blocks the summoner's action", func() -> void:
			var summoner: EnemyData = StoryBattle.enemy(30)
			summoner.skills = [_summon_skill([StoryBattle.enemy(2)], 5)]
			summoner.skills[0].cooldown = 1
			var freeze: SkillSlotData = _slot(_skill("summon_freeze",
				[StorySkills.effect(SkillEffectData.Kind.FREEZE, 1)]))
			var simulation: BattleSimulation = BattleSimulation.create(_stats(), STRIKE, [freeze],
				[StoryBattle.wave([StoryBattle.enemy(2)]), StoryBattle.wave([summoner])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var cast: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			tests.check(not _types(cast).has(Constants.BattleEventType.ACTOR_SPAWNED),
				"Charging and casting a player skill never executes an enemy's summon")
			var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(result.state.player.health == 20 and result.state.enemies[0].status_turns(SkillEffectData.Kind.FREEZE) == 0
				and _types(result).count(Constants.BattleEventType.ACTION_BLOCKED) == 1
				and not _types(result).has(Constants.BattleEventType.SKILL_USED)
				and not _types(result).has(Constants.BattleEventType.ACTOR_SPAWNED),
				"The frozen summoner skips the whole summon action and spends its freeze charge")
			var next: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(_types(next).count(Constants.BattleEventType.ACTOR_SPAWNED) == 5
				and next.state.player.health == 20,
				"A blocked summon does not start cooldown and new arrivals wait")
			var volley: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(volley.state.player.health == 14, "All five reinforcements join the following response")
		)

		await tests.it("waits for summoned guards before advancing to the next boss form", func() -> void:
			var boss: EnemyData = StoryBattle.enemy(2)
			boss.role = Constants.EnemyRole.BOSS
			boss.skills = [_summon_skill([StoryBattle.enemy(4)], 4)]
			var second: EnemyData = StoryBattle.enemy(4)
			second.role = Constants.EnemyRole.BOSS
			var strike: SkillData = _skill("boss_first", [StorySkills.damage(1)])
			strike.target_rule = Constants.TargetRule.LOWEST_HEALTH
			var basic: SkillData = strike
			var simulation: BattleSimulation = BattleSimulation.create(_stats(40), basic, [],
				[StoryBattle.wave([boss]), StoryBattle.wave([second])])
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var defeated: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(defeated.state.enemies[4].health == 0 and defeated.state.enemies[0].health == 4
				and defeated.state.wave_index == 0 and not _types(defeated).has(Constants.BattleEventType.WAVE_STARTED),
				"Defeating the boss leaves its final summoned guard and does not advance the wave")
			var mistake: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(not _types(mistake).has(Constants.BattleEventType.ACTOR_SPAWNED),
				"The surviving mini answers a mistake without refilling the dead boss's formation")
			for attack: int in 7:
				simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var next: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(next.state.wave_index == 1 and next.state.enemies[4].data == second
				and next.state.enemies[4].health == 4 and next.state.player.health == 16
				and _types(next).count(Constants.BattleEventType.WAVE_STARTED) == 1
				and _types(next).count(Constants.BattleEventType.ACTOR_SPAWNED) == 1,
				"Only defeating the final mini starts the next fresh form and preserves the player's wounds")
		)

		await tests.it("ends a lethal combined skill without summoning onto a finished battlefield", func() -> void:
			var summoner: EnemyData = StoryBattle.enemy(30, 25)
			var skill: SkillData = _summon_skill([StoryBattle.enemy(2)])
			skill.effects.append(StorySkills.damage(1))
			summoner.skills = [skill]
			var simulation: BattleSimulation = _start([summoner], [], 20)
			var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(result.state.outcome == Constants.BattleOutcome.DEFEAT
				and not _types(result).has(Constants.BattleEventType.ACTOR_SPAWNED)
				and _types(result).back() == Constants.BattleEventType.BATTLE_FINISHED,
				"A lethal counterattack goes straight to defeat rather than filling an already finished battlefield")
		)

		await tests.it("stops actions after victory or defeat", func() -> void:
			var simulation: BattleSimulation = _start([StoryBattle.enemy(2)])
			if simulation == null:
				return
			var victory: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(victory.state.is_finished() and victory.state.outcome == Constants.BattleOutcome.VICTORY
				and _types(victory).back() == Constants.BattleEventType.BATTLE_FINISHED,
				"A winning attack returns its terminal outcome in the same call")
			tests.check(victory.state.turn_number == 1 and victory.state.enemies[0].health == 0
				and not simulation.can_use_skill(0), "Victory gives the caller a final state with no further skill action")
			simulation = _start([StoryBattle.enemy(10, 25)])
			if simulation == null:
				return
			var defeat: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(defeat.state.player.health == 0 and defeat.state.outcome == Constants.BattleOutcome.DEFEAT
				and _types(defeat).back() == Constants.BattleEventType.BATTLE_FINISHED,
				"A lethal enemy turn returns defeat without any follow-up completion call")
			tests.check(defeat.state.is_finished() and defeat.state.enemies[0].health == 10 and defeat.state.turn_number == 1,
				"Defeat gives the caller a final state rather than another turn to execute")
		)

		await tests.it("finishes combat through periodic damage and reflection", func() -> void:
			var poison: SkillSlotData = _slot(_skill("lethal_poison", [StorySkills.damage(1.5, SkillEffectData.Kind.POISON, 2)]))
			var guard: SkillSlotData = _slot(_skill("finish_with_guard", [StorySkills.shield_effect(2, SkillEffectData.Target.SELF)]))
			var simulation: BattleSimulation = _start([StoryBattle.enemy(7)], [poison, guard])
			if simulation == null:
				return
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			var protected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(protected.state.outcome == Constants.BattleOutcome.ACTIVE and protected.state.enemies[0].health == 3
				and protected.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 2,
				"A support skill cannot trigger lethal poison or prematurely finish combat")
			var before: BattleSimulationState = simulation.snapshot()
			var finished: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(finished.state.turn_number == 3 and finished.state.enemies[0].health == 0
				and finished.state.outcome == Constants.BattleOutcome.VICTORY
				and _types(finished).back() == Constants.BattleEventType.BATTLE_FINISHED,
				"A poison kill after an ordinary player attack fully resolves victory before returning")
			_check_health_playback(before, finished)
			var reflect: SkillSlotData = _slot(_skill("mutual_defeat", [StorySkills.damage(5, SkillEffectData.Kind.REFLECT, 1, SkillEffectData.Target.SELF)]))
			simulation = _start([StoryBattle.enemy(5, 5)], [reflect], 8)
			if simulation == null:
				return
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 0)
			finished = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(finished.state.player.health == 0 and finished.state.enemies[0].health == 0
				and finished.state.outcome == Constants.BattleOutcome.DEFEAT,
				"If a lethal counter and reflection defeat both sides, player defeat takes precedence")
			tests.check(finished.state.is_finished() and finished.state.turn_number == 2 and not simulation.can_use_skill(0),
				"A simultaneous defeat tells the caller to stop offering combat actions")
		)

		await tests.it("accepts minimal explicit combat resources", func() -> void:
			var hit: SkillData = _skill("", [StorySkills.damage(1.5)])
			var enemy: EnemyData = EnemyData.new()
			enemy.max_health = 10
			enemy.strength = 2
			enemy.skills = [hit]
			var basic: SkillData = hit
			var simulation: BattleSimulation = BattleSimulation.create(_stats(), basic, [], [StoryBattle.wave([enemy])])
			if not tests.check(simulation != null, "Creation only needs combat inputs, not names, artwork, slot budgets or registry IDs"):
				return
			var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(result.state.enemies[0].health == 7 and result.events.size() == 4 and result.state.player.health == 17,
				"Minimal typed Resources can execute a complete turn without passing content validators")
		)

	)
	await tests.finish()


func _start(enemies: Array[EnemyData], extra: Array[SkillSlotData] = [], health: int = 20,
		strength: int = 2, defense: int = 0, attack: SkillData = STRIKE) -> BattleSimulation:
	var stats: CharacterData = _stats(health, strength, defense)
	var waves: Array[BattleWaveData] = [StoryBattle.wave(enemies)]
	var simulation: BattleSimulation = BattleSimulation.create(stats, attack, extra, waves)
	tests.check(simulation != null, "Explicit combat inputs create a simulation")
	return simulation


func _stats(health: int = 20, strength: int = 2, defense: int = 0) -> CharacterData:
	var stats: CharacterData = CharacterData.new()
	stats.max_health = health
	stats.strength = strength
	stats.physical_defense = defense
	return stats


func _slot(skill: SkillData, threshold: int = 1, kind: Constants.SkillKind = Constants.SkillKind.ATTACK) -> SkillSlotData:
	var rule: SkillSlotData = SkillSlotData.new()
	rule.id = skill.id
	rule.threshold = threshold
	rule.kind = kind
	rule.skill = skill
	return rule


func _skill(id: String, effects: Array[SkillEffectData]) -> SkillData:
	var skill: SkillData = SkillData.new()
	skill.id = id
	skill.effects = effects
	return skill


func _summon_skill(variants: Array[EnemyData], count: int = 1) -> SkillData:
	var skill: SkillData = _skill("fixture_summon", [StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
	skill.enemy_summon = EnemySummonData.new()
	skill.enemy_summon.variants = variants
	skill.enemy_summon.count = count
	return skill


func _types(result: BattleSimulationResult) -> Array[Constants.BattleEventType]:
	var types: Array[Constants.BattleEventType] = []
	for event: BattleSimulationResult.Event in result.events:
		types.append(event.type)
	return types


func _check_health_playback(initial: BattleSimulationState, result: BattleSimulationResult) -> void:
	var visible: Dictionary[int, int] = _health(initial)
	for event: BattleSimulationResult.Event in result.events:
		if event is BattleSimulationResult.HealthChanged:
			var changed: BattleSimulationResult.HealthChanged = event as BattleSimulationResult.HealthChanged
			tests.check(visible.get(changed.slot) == changed.previous_health,
				"Each playback health change starts at the preceding visible value")
			visible[changed.slot] = changed.health
		elif event is BattleSimulationResult.WaveStarted:
			for slot: int in Constants.MAX_ENEMIES:
				visible.erase(slot)
		elif event is BattleSimulationResult.ActorChanged:
			var changed: BattleSimulationResult.ActorChanged = event as BattleSimulationResult.ActorChanged
			visible[changed.slot] = changed.actor.health
		elif event is BattleSimulationResult.ActorDefeated:
			var defeated: BattleSimulationResult.ActorDefeated = event as BattleSimulationResult.ActorDefeated
			if defeated.slot == Constants.BATTLE_PET_SLOT:
				visible.erase(defeated.slot)
	tests.check(visible == _health(result.state),
		"Replaying only public events reaches final visible HP without asking the simulation how to resolve anything")


func _health(state: BattleSimulationState) -> Dictionary[int, int]:
	var health: Dictionary[int, int] = {Constants.BATTLE_PLAYER_SLOT: state.player.health}
	for slot: int in state.enemies.size():
		if state.enemies[slot].data != null:
			health[slot] = state.enemies[slot].health
	if state.player.pet != null:
		health[Constants.BATTLE_PET_SLOT] = state.player.pet.health
	return health


func _report(command: String, result: BattleSimulationResult) -> void:
	var names: Array[String] = []
	for event: BattleSimulationResult.Event in result.events:
		names.append(str(Constants.BattleEventType.find_key(event.type)))
	print("%s -> turn=%d player_hp=%d enemy_hp=%d combo=%d light=%d events=%s" % [command,
		result.state.turn_number, result.state.player.health, result.state.enemies[0].health,
		result.state.combo, result.state.light, names])
