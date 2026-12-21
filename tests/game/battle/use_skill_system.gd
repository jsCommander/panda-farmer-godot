extends Node

# --- @onready ---

@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await tests.describe("Skill mechanics", func() -> void:
		await tests.it("charges five slots using their own triggers", func() -> void:
			var player: PlayerData = preload("res://game_data/player/player.tres").create_state()
			player.skill_slot("attack").skill = DR.skill_by_id("mage_fireball")
			player.skill_slot("support").skill = DR.skill_by_id("common_heal")
			player.skill_slot("ultimate").skill = DR.skill_by_id("warrior_blade_whirlwind")
			tests.check(player.skill_slot("tactic").skill == null and not player.skill_slot("tactic").accepts(StorySkills.magic_guard()),
				"The pet slot starts empty and rejects non-summoning support cards")
			player.skill_slot("tactic").skill = DR.skill_by_id("summoner_first_helper")
			var simulation: BattleSimulation = BattleSimulation.create(player, player.skill_slots, [StoryBattle.wave([StoryBattle.enemy(500)])])
			tests.check(player.skill_slots.size() == 5 and simulation != null, "The game loadout has an ordinary attack and four skill slots")
			var attack: int = player.skill_slots.find(player.skill_slot("attack"))
			var tactic: int = player.skill_slots.find(player.skill_slot("tactic"))
			var support: int = player.skill_slots.find(player.skill_slot("support"))
			var ultimate: int = player.skill_slots.find(player.skill_slot("ultimate"))
			for answer: int in 3:
				simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.is_skill_ready(attack) and not simulation.is_skill_ready(tactic)
				and not simulation.is_skill_ready(support) and not simulation.is_skill_ready(ultimate),
				"Three correct answers charge only the attacking card; they never charge defensive support")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var state: BattleSimulationState = simulation.snapshot()
			tests.check(state.charges[attack] == 3 and state.charges[tactic] == 3 and state.charges[support] == 1
				and state.charges[ultimate] == 0, "A mistake preserves attack/tactic progress and resets the unfinished consecutive-answer charge")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.is_skill_ready(tactic), "The fourth accumulated correct answer readies the pet card")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, tactic)
			tests.check(simulation.snapshot().charges[tactic] == 0 and simulation.snapshot().charges[attack] == 3,
				"Summoning consumes only the pet card's charge and does not answer the question")
			for mistake: int in 2:
				simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(simulation.is_skill_ready(support), "Three mistakes charge defensive support")
			for answer: int in 5:
				simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.is_skill_ready(ultimate), "Five consecutive correct answers charge the ultimate")
			tests.check(player.skill_slot("attack").threshold == 3 and player.skill_slot("tactic").threshold == 4,
				"Execution leaves the authored thresholds unchanged")
		)

		await tests.it("uses separate defenses and minimum whole periodic damage", func() -> void:
			var stats: CharacterData = _stats(100, 10, 20)
			var enemy: EnemyData = StoryBattle.enemy(100)
			enemy.physical_defense = 10
			enemy.magic_defense = 0
			var simulation: BattleSimulation = _battle(stats, enemy, [
				_skill("physical", [StorySkills.damage(1.0)]),
				_skill("magic", [StorySkills.damage(1.0, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)]),
				_skill("bleed", [StorySkills.damage(0.1, SkillEffectData.Kind.POISON, 4)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var physical: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(physical.state.enemies[0].health == 98, "Ten physical defense subtracts ten from each strength-10 hit, leaving the one-HP floor")
			var magical: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(magical.state.enemies[0].health == 78, "Magic-20 damage ignores physical defense but still uses the magical defense channel")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			var waiting: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(waiting.state.enemies[0].health == 78 and waiting.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 4,
				"An enemy attack does not trigger or shorten its periodic damage")
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(first.state.enemies[0].health == 76,
				"A one-HP ordinary hit is followed by a minimum-one-HP periodic tick through ten defense")
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(second.state.enemies[0].health == 74,
				"The next ordinary attack again deals one HP plus one whole periodic HP without fractional carry")
			tests.check(first.state.enemies[0].health == 76,
				"Later periodic ticks cannot change a previous snapshot's HP")
			stats = _stats(100, 1, 1)
			stats.physical_defense = 1000
			stats.magic_defense = 1000
			enemy = StoryBattle.enemy(50)
			enemy.skills = [_skill("small_dots", [StorySkills.damage(0.1, SkillEffectData.Kind.POISON, 2),
				StorySkills.damage(0.1, SkillEffectData.Kind.BURN, 2, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])]
			simulation = _battle(stats, enemy, [_skill("shield", [StorySkills.shield_effect(1, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var shielded: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(shielded.state.player.health == 100 and shielded.state.player.shield_amount() == 1
				and shielded.state.player.status_turns(SkillEffectData.Kind.POISON) == 2
				and shielded.state.player.status_turns(SkillEffectData.Kind.BURN) == 2,
				"Using a shield leaves both tiny periodic effects at their full duration without dealing damage")
			var ticking: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(ticking.state.player.health == 99 and ticking.state.player.shield_amount() == 0,
				"Both periodic effects resolve after defense: the first spends the one shield HP and the second wounds the panda")
			var expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(expired.state.player.health == 97 and expired.state.player.shield_amount() == 0
				and expired.state.player.status_turns(SkillEffectData.Kind.POISON) == 0
				and expired.state.player.status_turns(SkillEffectData.Kind.BURN) == 0,
				"Both tiny effects deal one whole HP on each of their two ticks and then expire normally")
		)

		await tests.it("spends shield HP across damage records and reflection", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy(200, 10)
			enemy.skills = [_skill("double_record", [StorySkills.damage(10.0), StorySkills.damage(10.0)])]
			var simulation: BattleSimulation = _battle(_stats(), enemy, [_skill("shield", [StorySkills.shield_effect(150, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var blocked: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(blocked.state.player.health == 50 and blocked.state.player.shield_amount() == 0,
				"Two hundred damage across two records exhausts 150 shield HP and carries fifty through to health")
			var unprotected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(unprotected.state.outcome == Constants.BattleOutcome.DEFEAT,
				"The spent shield does not protect from the next attack")
			enemy = StoryBattle.enemy(200, 10)
			simulation = _battle(_stats(), enemy, [_skill("reflect", [StorySkills.damage(0.5, SkillEffectData.Kind.REFLECT, 2, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var reflected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(reflected.state.player.health == 90 and reflected.state.enemies[0].health == 185
				and reflected.state.player.status_turns(SkillEffectData.Kind.REFLECT) == 1,
				"Reflection deals its paid strength multiplier, consumes one response and does not prevent incoming damage")
			enemy.skills = [_skill("split_hit", [StorySkills.damage(0.5), StorySkills.damage(0.5)])]
			simulation = _battle(_stats(), enemy, [_skill("guard_and_reflect", [
				StorySkills.shield_effect(8, SkillEffectData.Target.SELF),
				StorySkills.damage(0.5, SkillEffectData.Kind.REFLECT, 2, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var protected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(protected.state.player.health == 98 and protected.state.enemies[0].health == 185
				and protected.state.player.status_turns(SkillEffectData.Kind.REFLECT) == 1,
				"A multi-record attack spends eight shield HP, carries two through and triggers one paid reflection response")
			enemy.skills = [_skill("enemy_reflect", [StorySkills.damage(1.0, SkillEffectData.Kind.REFLECT, 2, SkillEffectData.Target.SELF)])]
			simulation = _battle(_stats(), enemy, [_skill("shield", [StorySkills.shield_effect(8, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var response: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(response.state.player.health == 98 and response.state.player.shield_amount() == 0
				and response.state.enemies[0].status_turns(SkillEffectData.Kind.REFLECT) == 1,
				"An incoming ten-damage reflection spends eight shield HP and two health without cancelling its paid charge")
		)

		await tests.it("spends defensive modifier charges when shield HP absorb the hit", func() -> void:
			var stats: CharacterData = _stats()
			stats.physical_defense = 10
			var armor: SkillEffectData = StorySkills.stat_change(0.5, 2, SkillEffectData.Target.SELF)
			armor.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
			armor.modifier_sign = 1
			var enemy: EnemyData = StoryBattle.enemy(200, 20)
			enemy.skills = [_skill("double_hit", [StorySkills.damage(1.0), StorySkills.damage(1.0)])]
			var simulation: BattleSimulation = _battle(stats, enemy, [_skill("armored_shield", [armor,
				StorySkills.shield_effect(20, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(first.state.player.health == 100 and first.state.player.shield_amount() == 10
				and first.state.player.modifier_turns(Constants.CombatStat.PHYSICAL_DEFENSE, 1) == 1,
				"Both twenty-damage records use fifteen defense, spend ten shield HP and consume one armor charge together")
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(second.state.player.health == 100 and second.state.player.shield_amount() == 0
				and second.state.player.modifier_turns(Constants.CombatStat.PHYSICAL_DEFENSE, 1) == 0
				and second.state.player.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 10.0,
				"The second fully absorbed attack exhausts shield and armor without preserving a free defense charge")
			var third: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(third.state.player.health == 80 and first.state.player.shield_amount() == 10,
				"The next attack uses base defense and deals twenty health damage without mutating the earlier shield snapshot")
		)

		await tests.it("heals self and allies by their own maximum health", func() -> void:
			var stats: CharacterData = _stats()
			var simulation: BattleSimulation = _battle(stats, StoryBattle.enemy(200, 30), [
				_skill("heal", [StorySkills.healing(0.2, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(healed.state.player.health == 90, "Healing returns only 20% of recipient max HP, not a fraction of strength or missing HP")
			var caster: BattleCombatantState = StoryBattle.actor(100, 10)
			var ally: BattleCombatantState = StoryBattle.actor(40, 10)
			caster.health = 50
			ally.health = 10
			var heal: SkillData = _skill("party_heal", [StorySkills.healing(0.1, SkillEffectData.Target.ALL_ALLIES)])
			var result: SkillEffectResult = BattleBalance.apply(heal, caster, [], -1, 1, [caster, ally])
			tests.check(result.caster.health == 60 and result.allies[1].health == 14 and caster.health == 50 and ally.health == 10,
				"An enemy party heal restores each ally's own maximum-HP percentage and returns detached runtime state")
			var single: SkillData = _skill("ally_heal", [StorySkills.healing(0.1, SkillEffectData.Target.ALLY)])
			var one: SkillEffectResult = BattleBalance.apply(single, caster, [], -1, 1, [caster, ally])
			tests.check(one.caster.health == 50 and one.allies[1].health == 14 and one.ally_targets == [1],
				"A single allied heal chooses only the most injured ally by HP fraction and identifies that exact playback recipient")
			var enemies: Array[EnemyData] = [StoryBattle.enemy(100, 10), StoryBattle.enemy(40, 10)]
			enemies[0].skills = [heal]
			simulation = BattleSimulation.create(_stats(), [_basic()], [StoryBattle.wave(enemies)])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var enemy_heal: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(enemy_heal.state.enemies[0].health == 100 and enemy_heal.state.player.health == 100,
				"An enemy's allied effect reaches the squad rather than the opposing player")
		)

		await tests.it("cleanses negative effects without removing buffs", func() -> void:
			var buff: SkillEffectData = StorySkills.stat_change(0.2, 3, SkillEffectData.Target.SELF)
			buff.modified_stat = Constants.CombatStat.STRENGTH
			buff.modifier_sign = 1
			var weakness: SkillEffectData = StorySkills.stat_change(0.3, 2, SkillEffectData.Target.OPPONENT)
			weakness.modified_stat = Constants.CombatStat.STRENGTH
			var enemy: EnemyData = StoryBattle.enemy(200)
			enemy.skills = [_skill("curse", [StorySkills.damage(0.1, SkillEffectData.Kind.POISON, 2), weakness])]
			var recovery: SkillData = _skill("recovery", [StorySkills.healing(0.1, SkillEffectData.Target.SELF),
				StorySkills.effect(SkillEffectData.Kind.CLEANSE, 0, SkillEffectData.Target.SELF)])
			var simulation: BattleSimulation = _battle(_stats(), enemy, [_skill("buff", [buff]), recovery])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(not simulation.can_use_skill(2), "Recovery is unavailable at full HP without negative effects")
			var cursed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(simulation.can_use_skill(2) and cursed.state.player.health == 100 and cursed.state.player.has_debuff(),
				"Cleansing makes a charged recovery card usable at full HP when poisoned or weakened")
			var cleansed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(cleansed.state.player.health == 100 and not cleansed.state.player.has_debuff()
				and cleansed.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 3
				and cleansed.state.player.stat_value(Constants.CombatStat.STRENGTH) == 12.0
				and cursed.state.player.has_debuff() and cleansed.state.charges[2] == 0,
				"Cleansing removes poison and weakness, keeps beneficial charges and prior snapshots, and spends only its card")
			var removed: int = 0
			for event: BattleSimulationResult.Event in cleansed.events:
				if event.type == Constants.BattleEventType.STATUS_REMOVED:
					removed += 1
			tests.check(removed == 2, "Playback receives both exact negative-status removals")
			var caster: BattleCombatantState = StoryBattle.actor(100, 1)
			caster.health = 60
			var ally: BattleCombatantState = StoryBattle.actor(40, 1)
			ally.health = 10
			ally.apply_status(weakness, 0)
			var allied: SkillData = _skill("allied_recovery", [StorySkills.healing(0.5, SkillEffectData.Target.ALLY),
				StorySkills.effect(SkillEffectData.Kind.CLEANSE, 0, SkillEffectData.Target.ALLY)])
			var result: SkillEffectResult = BattleBalance.apply(allied, caster, [], -1, 1, [caster, ally])
			tests.check(result.caster.health == 60 and result.allies[1].health == 30 and not result.allies[1].has_debuff()
				and result.ally_targets == [1] and ally.has_debuff(),
				"Healing and cleansing keep the same chosen ally even after healing changes the lowest-health ordering")
		)

		await tests.it("offers allied recovery and shields only with a valid recipient", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(60)
			var summon: SkillData = _skill("summon", [StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var recovery: SkillData = _skill("allied_recovery", [StorySkills.healing(0.1, SkillEffectData.Target.ALLY),
				StorySkills.effect(SkillEffectData.Kind.CLEANSE, 0, SkillEffectData.Target.ALLY)])
			var shield: SkillData = _skill("allied_shield", [StorySkills.shield_effect(25, SkillEffectData.Target.ALLY)])
			var enemy: EnemyData = StoryBattle.enemy(500, 20)
			enemy.skills = [_skill("poison_hit", [StorySkills.damage(1.0), StorySkills.damage(0.1, SkillEffectData.Kind.POISON, 2)])]
			var simulation: BattleSimulation = _battle(_stats(100, 1, 0), enemy, [summon, recovery, shield])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(not simulation.can_use_skill(2), "Full-health panda and pet do not waste a charged allied recovery")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(simulation.can_use_skill(2) and simulation.snapshot().player.health == 100,
				"A wounded poisoned pet makes allied recovery available even while its owner is healthy")
			var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(healed.state.player.health == 100 and healed.state.player.pet.health == 46
				and not healed.state.player.pet.has_debuff()
				and (healed.events[0] as BattleSimulationResult.SkillUsed).target_slots == [Constants.BATTLE_PET_SLOT],
				"Allied recovery heals and cleanses the actual pet and names it as the playback recipient")
			var guarded: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			tests.check(guarded.state.player.shield_amount() == 0 and guarded.state.player.pet.shield_amount() == 25,
				"An allied shield protects the wounded pet instead of its full-health owner")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(not simulation.can_use_skill(3) and simulation.is_skill_ready(3),
				"A shielded chosen ally preserves the recharged shield card even if the owner has no shield")
			var blocked: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(blocked.state.player.pet.health == 46 and blocked.state.player.pet.shield_amount() == 5
				and simulation.can_use_skill(3), "Absorbing twenty damage leaves five shield HP and makes protection available again")
		)

		await tests.it("refreshes shield HP on allies and enemies without stacking", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(60)
			content.actor.skills = [_skill("rest", [StorySkills.healing(0.1, SkillEffectData.Target.SELF)])]
			var summon: SkillData = _skill("summon", [StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var enemy: EnemyData = StoryBattle.enemy(200, 1)
			enemy.skills = [_skill("guarded_hit", [StorySkills.shield_effect(2, SkillEffectData.Target.SELF),
				StorySkills.damage(1.0)])]
			var simulation: BattleSimulation = _battle(_stats(100, 10, 0), enemy, [summon,
				_skill("party_guard", [StorySkills.shield_effect(3, SkillEffectData.Target.ALL_ALLIES)]),
				_skill("weak_guard", [StorySkills.shield_effect(1, SkillEffectData.Target.SELF)]),
				_skill("smaller_pet_guard", [StorySkills.shield_effect(2, SkillEffectData.Target.PET)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var protected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var repeated: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(repeated.state.enemies[0].shield_amount() == 2 and repeated.state.enemies[0].statuses.size() == 1
				and repeated.state.player.shield_amount() == 3 and repeated.state.player.pet.shield_amount() == 1
				and repeated.state.player.pet.health == 60,
				"Two enemy guards retain one two-HP shield while their one-damage hits spend two of the pet's three shield HP")
			tests.check(repeated.state.player.pet.shield_capacity() == 3 and repeated.state.enemies[0].shield_capacity() == 2,
				"Damage preserves each shield's own applied capacity for its remaining-HP ring")
			var smaller: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 4)
			tests.check(smaller.state.player.pet.shield_amount() == 2 and smaller.state.player.pet.shield_capacity() == 2
				and repeated.state.player.pet.shield_capacity() == 3,
				"Replacing one remaining HP with a two-HP shield fills the new ring without using the previous three-HP capacity or changing old snapshots")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.can_use_skill(2) and not simulation.can_use_skill(3) and simulation.is_skill_ready(3),
				"A wounded shield makes the party guard useful, but a weaker self shield cannot add to existing protection or spend its charge")
			var refreshed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(refreshed.state.player.shield_amount() == 3 and refreshed.state.player.pet.shield_amount() == 3
				and refreshed.state.player.statuses.size() == 1 and refreshed.state.player.pet.statuses.size() == 1
				and protected.state.player.pet.shield_amount() == 3 and repeated.state.player.pet.shield_amount() == 1,
				"Refreshing keeps the panda at three shield HP and restores the pet to three rather than adding three, with detached earlier snapshots")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(not simulation.can_use_skill(2) and simulation.is_skill_ready(2),
				"A fully protected party keeps its recharged shield card instead of wasting it on a non-stacking refresh")
		)

		await tests.it("spends defensive charges on incoming hits", func() -> void:
			var armor: SkillEffectData = StorySkills.stat_change(0.5, 1, SkillEffectData.Target.SELF)
			armor.modified_stat = Constants.CombatStat.MAGIC_DEFENSE
			armor.modifier_sign = 1
			var stats: CharacterData = _stats()
			stats.magic_defense = 10
			var physical: EnemyData = StoryBattle.enemy(200, 10)
			var magical: EnemyData = StoryBattle.enemy(200)
			magical.magic = 20
			magical.skills = [_skill("split_spell", [StorySkills.damage(1.0, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL),
				StorySkills.damage(1.0, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])]
			var slot: SkillSlotData = SkillSlotData.new()
			slot.skill = _skill("armor", [armor])
			slot.threshold = 1
			var simulation: BattleSimulation = BattleSimulation.create(stats, [_basic(), slot], [StoryBattle.wave([physical, magical])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(first.state.player.health == 90 and first.state.player.modifier_turns(Constants.CombatStat.MAGIC_DEFENSE, 1) == 1,
				"A physical hit does not spend a magical-defense charge")
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(second.state.player.health == 80 and second.state.player.stat_value(Constants.CombatStat.MAGIC_DEFENSE) == 10.0
				and second.state.player.modifier_turns(Constants.CombatStat.MAGIC_DEFENSE, 1) == 0,
				"One magical attack uses boosted defense for both damage records, then spends exactly one charge")
		)

		await tests.it("resolves area damage and pet enhancement independently", func() -> void:
			var slot: SkillSlotData = SkillSlotData.new()
			slot.skill = _skill("small_area", [StorySkills.damage(0.2, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.ALL_OPPONENTS)])
			slot.threshold = 1
			var simulation: BattleSimulation = BattleSimulation.create(_stats(100, 1), [_basic(), slot],
				[StoryBattle.wave([StoryBattle.enemy(20), StoryBattle.enemy(20)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var mass: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check((mass.events[0] as BattleSimulationResult.SkillUsed).target_slots == [0, 1]
				and mass.state.enemies[0].health == 18 and mass.state.enemies[1].health == 19,
				"A small mass hit names every living recipient and immediately removes at least one HP from each")
			var crab: PetData = PetData.new()
			crab.actor = StoryBattle.enemy(80)
			crab.actor.physical_defense = 19
			var guard: SkillEffectData = StorySkills.stat_change(0.2, 2, SkillEffectData.Target.SELF)
			guard.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
			guard.modifier_sign = 1
			crab.actor.skills = [_skill("guarded_hit", [StorySkills.damage(0.6), guard])]
			var summon: SkillData = _skill("crab_summon", [StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
			summon.pet = crab
			var enemy: EnemyData = StoryBattle.enemy(200, 10)
			enemy.skills = [_skill("party_hit", [StorySkills.damage(1.0, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.ALL_OPPONENTS)])]
			var party_stats: CharacterData = _stats()
			party_stats.physical_defense = 30
			simulation = _battle(party_stats, enemy, [summon,
				_skill("heal_party", [StorySkills.healing(0.1, SkillEffectData.Target.ALL_ALLIES)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var attack: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(is_equal_approx(attack.state.player.pet.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 22.8),
				"A pet's self-targeted defensive rider reaches itself, not a nonexistent pet of the pet")
			var hurt: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(hurt.state.player.health == 99 and hurt.state.player.pet.health == 79,
				"A hostile mass hit wounds both panda and pet with their own defense; the owner's snapshot cannot restore the pet")
			var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(healed.state.player.health == 100 and healed.state.player.pet.health == 80
				and hurt.state.player.pet.health == 79 and crab.actor.max_health == 80,
				"A party heal updates the owner and its pet together, caps their own maxima and leaves earlier snapshots intact")
		)

		await tests.it("still damages enemies without a pet recipient", func() -> void:
			var buff: SkillEffectData = StorySkills.stat_change(0.5, 3, SkillEffectData.Target.PET)
			buff.modified_stat = Constants.CombatStat.STRENGTH
			buff.modifier_sign = 1
			var mixed: SkillData = _skill("mixed_attack", [StorySkills.damage(1.0), buff])
			var pet_only: SkillData = _skill("pet_enhancement", [buff])
			var summon: SkillData = _skill("summon", [StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
			summon.pet = PetData.new()
			summon.pet.actor = StoryBattle.enemy(80, 4)
			var simulation: BattleSimulation = _battle(_stats(), StoryBattle.enemy(1000, 90), [mixed, pet_only, summon])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.can_use_skill(1) and not simulation.can_use_skill(2) and simulation.snapshot().charges[2] == 1,
				"Without a pet, a mixed attack remains usable while a pet-only enhancement keeps its charge")
			var physical: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(physical.state.enemies[0].health == 980 and physical.state.player.pet == null,
				"Ten owner strength deals the fixture attack's ten damage even without a pet to buff")
			tests.check((physical.events[0] as BattleSimulationResult.SkillUsed).target_slots == [0]
				and physical.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 0,
				"Mixed-skill playback has no phantom pet recipient or fallback buff on the panda")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			tests.check(simulation.can_use_skill(2), "A living pet makes the pet-only enhancement available")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var boosted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(boosted.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 6.0
				and boosted.state.player.pet.modifier_turns(Constants.CombatStat.STRENGTH, 1, false) == 3
				and (boosted.events[0] as BattleSimulationResult.SkillUsed).target_slots == [0, Constants.BATTLE_PET_SLOT],
				"With a pet, the same attack still applies its full rider to the real pet recipient")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(simulation.snapshot().player.pet == null and not simulation.can_use_skill(2),
				"A defeated pet makes pet-only effects unavailable without consuming their charge")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.can_use_skill(1), "The damaging enhancement becomes usable again after the pet dies")
			var alone: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check((alone.events[0] as BattleSimulationResult.SkillUsed).target_slots == [0]
				and alone.state.player.pet == null and alone.state.charges[1] == 0,
				"After pet defeat the mixed skill consumes its charge for damage without a ghost pet target")
		)

		await tests.it("applies enemy debuffs to their authored recipients", func() -> void:
			var stats: CharacterData = _stats()
			stats.physical_defense = 10
			stats.magic_defense = 10
			var enemy: EnemyData = StoryBattle.enemy(500)
			enemy.physical_defense = 10
			enemy.magic_defense = 10
			var poison: SkillData = StorySkills.poison_volley()
			var weakening: SkillEffectData = StorySkills.modifier(Constants.CombatStat.PHYSICAL_DEFENSE, 0.2, 2, SkillEffectData.Target.OPPONENT)
			weakening.modifier_sign = -1
			poison.effects.append(weakening)
			var simulation: BattleSimulation = _battle(stats, enemy, [DR.skill_by_id("warrior_armor_piercing_strike"),
				DR.skill_by_id("mage_starfall"), StorySkills.magic_guard(), poison])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var pierced: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(is_equal_approx(pierced.state.enemies[0].stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 6.0)
				and pierced.state.player.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 12.0,
				"Common armor piercing lowers enemy physical defense by 40% and gives its caster a separate 20% guard")
			var eroded: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(is_equal_approx(eroded.state.enemies[0].stat_value(Constants.CombatStat.MAGIC_DEFENSE), 5.0)
				and eroded.state.player.stat_value(Constants.CombatStat.MAGIC_DEFENSE) == 10.0,
				"Uncommon starfall lowers enemy magical defense by 50% while leaving allied magical defense intact")
			var shielded: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			tests.check(is_equal_approx(shielded.state.player.stat_value(Constants.CombatStat.MAGIC_DEFENSE), 14.0)
				and is_equal_approx(shielded.state.enemies[0].stat_value(Constants.CombatStat.MAGIC_DEFENSE), 5.0),
				"Authored magic shield raises its owner's magical defense by 40%, not the enemy's")
			var poisoned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 4)
			tests.check(is_equal_approx(poisoned.state.enemies[0].stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 6.0)
				and poisoned.state.player.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 12.0
				and poisoned.state.player.stat_value(Constants.CombatStat.STRENGTH) == 10.0
				and poisoned.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 2,
				"Caustic spores keep the stronger forty-percent armor reduction instead of stacking their twenty percent, and poison only the enemy")
		)

		await tests.it("scales direct and periodic damage from the specified stats", func() -> void:
			var strength: SkillEffectData = StorySkills.stat_change(0.5, 10, SkillEffectData.Target.SELF)
			strength.modified_stat = Constants.CombatStat.STRENGTH
			strength.modifier_sign = 1
			var magic: SkillEffectData = StorySkills.stat_change(0.5, 10, SkillEffectData.Target.SELF)
			magic.modified_stat = Constants.CombatStat.MAGIC
			magic.modifier_sign = 1
			var simulation: BattleSimulation = _battle(_stats(200, 10, 20), StoryBattle.enemy(1000), [
				_skill("strength", [strength]), _skill("magic", [magic]), _skill("mixed_damage", [
					StorySkills.damage(1.0),
					StorySkills.damage(1.0, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL),
					StorySkills.damage(1.0, SkillEffectData.Kind.POISON, 2),
					StorySkills.damage(1.0, SkillEffectData.Kind.BURN, 2, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var physical_buff: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(physical_buff.state.player.stat_value(Constants.CombatStat.STRENGTH) == 15.0
				and physical_buff.state.player.stat_value(Constants.CombatStat.MAGIC) == 20.0,
				"A strength buff raises the effective strength stat without changing magic")
			var magic_buff: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(magic_buff.state.player.stat_value(Constants.CombatStat.MAGIC) == 30.0
				and magic_buff.state.player.stat_value(Constants.CombatStat.STRENGTH) == 15.0,
				"A magic buff raises the effective magic stat without adding a separate damage modifier")
			var hit: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			tests.check(hit.state.enemies[0].health == 945
				and hit.state.enemies[0].first_status(SkillEffectData.Kind.POISON).damage == 15.0
				and hit.state.enemies[0].first_status(SkillEffectData.Kind.BURN).damage == 30.0,
				"The same effective strength and magic drive both immediate hits and the corresponding newly applied periodic damage")
			var waiting: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(waiting.state.enemies[0].health == 945,
				"Enemy attacks do not trigger the existing physical or magical periodic damage")
			var ticked: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(ticked.state.enemies[0].health == 885,
				"A strength-fifteen ordinary hit is followed by the stat-scaled fifteen and thirty HP periodic ticks")
		)

		await tests.it("keeps a self-renewing attack buff for the next attack", func() -> void:
			var buff: SkillEffectData = StorySkills.stat_change(0.3, 1, SkillEffectData.Target.SELF)
			buff.modified_stat = Constants.CombatStat.STRENGTH
			buff.modifier_sign = 1
			var weakness: SkillEffectData = StorySkills.stat_change(0.3, 1, SkillEffectData.Target.OPPONENT, SkillEffectData.Kind.WEAKEN)
			weakness.modified_stat = Constants.CombatStat.STRENGTH
			var basic: SkillSlotData = _basic()
			basic.skill = _skill("renewing_strike", [StorySkills.damage(1.0), buff, weakness])
			var simulation: BattleSimulation = BattleSimulation.create(_stats(), [basic], [StoryBattle.wave([StoryBattle.enemy(200, 10)])])
			var applied: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var renewed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(renewed.state.enemies[0].health == 177 and renewed.state.player.stat_value(Constants.CombatStat.STRENGTH) == 13.0
				and renewed.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 1
				and renewed.state.player.statuses.size() == 1 and renewed.state.enemies[0].statuses.size() == 1
				and renewed.state.enemies[0].stat_value(Constants.CombatStat.STRENGTH) == 7.0,
				"The second strike uses the old buff, renews one buff and one weakness, and does not spend the freshly renewed charge")
			var changes: int = 0
			for event: BattleSimulationResult.Event in renewed.events:
				if event.type == Constants.BattleEventType.STATUS_CHANGED:
					changes += 1
			tests.check(changes == 2 and renewed.state.player.statuses.keys() == applied.state.player.statuses.keys()
				and renewed.state.enemies[0].statuses.keys() == applied.state.enemies[0].statuses.keys(),
				"Playback updates the same two status identities instead of allocating additional badges")
			var counter: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(counter.state.player.health == 93 and counter.state.enemies[0].statuses.is_empty()
				and counter.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 1
				and applied.state.enemies[0].health == 190,
				"The enemy spends its sole weakness on a seven-damage attack, preserving the panda's unused buff and earlier snapshots")
		)

		await tests.it("refreshes one modifier per stat and sign", func() -> void:
			var actor: BattleCombatantState = StoryBattle.actor(100, 10)
			var buff: SkillEffectData = StorySkills.stat_change(0.3, 3, SkillEffectData.Target.SELF)
			buff.modified_stat = Constants.CombatStat.STRENGTH
			buff.modifier_sign = 1
			actor.apply_status(buff, 1)
			actor.apply_status(buff, 2)
			tests.check(is_equal_approx(actor.stat_value(Constants.CombatStat.STRENGTH), 13.0)
				and actor.statuses.size() == 1 and actor.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 3,
				"Repeating a thirty-percent buff keeps one modifier at thirty percent and three charges")
			var physical: SkillEffectData = StorySkills.damage(1.0)
			var magic: SkillEffectData = StorySkills.damage(1.0, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)
			var bleed: SkillEffectData = StorySkills.damage(1.0, SkillEffectData.Kind.POISON, 2)
			var burn: SkillEffectData = StorySkills.damage(1.0, SkillEffectData.Kind.BURN, 2, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)
			tests.check(BattleBalance.damage(physical, actor) == 13.0 and BattleBalance.damage(bleed, actor) == 13.0
				and BattleBalance.damage(magic, actor) == 1.0 and BattleBalance.damage(burn, actor) == 1.0,
				"Strength raises both direct and periodic physical damage without changing either magical damage channel")
			var buffed: BattleCombatantState = actor.snapshot()
			var first_buff: int = actor.first_status(SkillEffectData.Kind.MODIFY_STAT).instance_id
			actor.remove_status(first_buff)
			actor.remove_status(first_buff)
			tests.check(BattleBalance.damage(physical, actor) == 10.0 and BattleBalance.damage(physical, buffed) == 13.0
				and actor.statuses.is_empty(),
				"Removing the sole buff restores base strength without revealing a hidden stack, changing snapshots or failing on repeated removal")
			actor.apply_snapshot(buffed)
			tests.check(BattleBalance.damage(physical, actor) == 13.0,
				"Restoring a combatant snapshot restores its ready-to-use effective damage")
			var debuff: SkillEffectData = buff.duplicate() as SkillEffectData
			debuff.modifier_sign = -1
			actor.clear_statuses()
			tests.check(BattleBalance.damage(physical, actor) == 10.0 and BattleBalance.damage(physical, buffed) == 13.0,
				"Clearing effects restores base damage without changing the snapshot's effective values")
			actor.apply_status(debuff, 1)
			actor.apply_status(debuff, 2)
			tests.check(BattleBalance.damage(physical, actor) == 7.0 and actor.statuses.size() == 1,
				"Repeated strength reduction remains one thirty-percent debuff instead of reaching fifty percent")
			actor.apply_status(buff, 3)
			tests.check(is_equal_approx(actor.stat_value(Constants.CombatStat.STRENGTH), 10.0)
				and actor.statuses.size() == 2,
				"One buff and one debuff coexist independently and their thirty-percent changes cancel")
			var stronger: SkillEffectData = buff.duplicate() as SkillEffectData
			stronger.id = "stronger_source"
			stronger.stat_change_fraction = 0.5
			stronger.duration = 1
			actor.apply_status(stronger, 4)
			actor.apply_status(buff, 5)
			tests.check(is_equal_approx(actor.stat_value(Constants.CombatStat.STRENGTH), 12.0)
				and actor.statuses.size() == 2 and actor.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 3,
				"Different sources still use one slot per sign, retaining the stronger buff and longer remaining duration without adding either")
			var armored: BattleCombatantState = StoryBattle.actor(100, 10, 1)
			var erosion: SkillEffectData = StorySkills.stat_change(0.2, 2, SkillEffectData.Target.OPPONENT)
			erosion.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
			armored.apply_status(erosion, 1)
			tests.check(is_equal_approx(armored.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 0.8),
				"A paid defense reduction remains meaningful even on a single defense point; modifiers are not rounded before mitigation")
			var replacement: CharacterData = _stats(200, 20, 30)
			replacement.physical_defense = 10
			replacement.magic_defense = 20
			armored.configure(replacement, [200], 0)
			tests.check(armored.statuses.is_empty() and armored.stat_value(Constants.CombatStat.STRENGTH) == 20.0
				and armored.stat_value(Constants.CombatStat.MAGIC) == 30.0
				and armored.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 10.0
				and armored.stat_value(Constants.CombatStat.MAGIC_DEFENSE) == 20.0,
				"Configuring another actor or form replaces every effective base stat and clears old modifiers")
		)

		await tests.it("restores effective stats when effects expire", func() -> void:
			var short: SkillEffectData = StorySkills.stat_change(0.3, 1, SkillEffectData.Target.SELF)
			short.modified_stat = Constants.CombatStat.STRENGTH
			short.modifier_sign = 1
			var long: SkillEffectData = short.duplicate() as SkillEffectData
			long.duration = 2
			var simulation: BattleSimulation = _battle(_stats(), StoryBattle.enemy(200), [_skill("renewed_buff", [short, long])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var applied: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(applied.state.player.stat_value(Constants.CombatStat.STRENGTH) == 13.0
				and applied.state.player.statuses.size() == 1 and applied.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 2,
				"Two applications create one thirty-percent buff with the longer two-attack duration, not fifty percent or three charges")
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(first.state.enemies[0].health == 177
				and is_equal_approx(first.state.player.stat_value(Constants.CombatStat.STRENGTH), 13.0),
				"The next attack deals thirteen damage and spends one of the sole buff's two charges")
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(second.state.enemies[0].health == 164
				and second.state.player.stat_value(Constants.CombatStat.STRENGTH) == 10.0,
				"The remaining buff supplies +30% to its final attack, then expiration restores base damage")
			var third: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(third.state.enemies[0].health == 154
				and applied.state.player.stat_value(Constants.CombatStat.STRENGTH) == 13.0
				and is_equal_approx(first.state.player.stat_value(Constants.CombatStat.STRENGTH), 13.0),
				"Following attacks use base damage and never change earlier snapshots' effective damage")
			var view: BattleCombatantState = simulation.opening_result().state.player.snapshot()
			for result: BattleSimulationResult in [applied, first, second]:
				for event: BattleSimulationResult.Event in result.events:
					if event is BattleSimulationResult.StatusChanged:
						var change: BattleSimulationResult.StatusChanged = event as BattleSimulationResult.StatusChanged
						if change.slot == Constants.BATTLE_PLAYER_SLOT:
							if change.type == Constants.BattleEventType.STATUS_REMOVED:
								view.remove_status(change.status.instance_id)
							else:
								view.apply_status_snapshot(change.status)
				tests.check(is_equal_approx(view.stat_value(Constants.CombatStat.STRENGTH),
					result.state.player.stat_value(Constants.CombatStat.STRENGTH)),
					"Playback applies actual status events to its own effective values at each stage")
		)

		await tests.it("advances status clocks on the correct side", func() -> void:
			var panda_buff: SkillEffectData = StorySkills.stat_change(0.2, 2, SkillEffectData.Target.SELF)
			panda_buff.modified_stat = Constants.CombatStat.STRENGTH
			panda_buff.modifier_sign = 1
			var panda_debuff: SkillEffectData = StorySkills.stat_change(0.3, 2, SkillEffectData.Target.SELF, SkillEffectData.Kind.WEAKEN)
			panda_debuff.modified_stat = Constants.CombatStat.MAGIC
			var enemy_buff: SkillEffectData = StorySkills.stat_change(0.1, 2, SkillEffectData.Target.OPPONENT)
			enemy_buff.modified_stat = Constants.CombatStat.STRENGTH
			enemy_buff.modifier_sign = 1
			var enemy_debuff: SkillEffectData = StorySkills.stat_change(0.3, 2, SkillEffectData.Target.OPPONENT)
			enemy_debuff.modified_stat = Constants.CombatStat.STRENGTH
			var simulation: BattleSimulation = _battle(_stats(), StoryBattle.enemy(500, 10), [
				_skill("mixed_statuses", [panda_buff, panda_debuff, enemy_buff, enemy_debuff,
					StorySkills.damage(0.5, SkillEffectData.Kind.POISON, 2),
					StorySkills.damage(0.1, SkillEffectData.Kind.POISON, 2, SkillEffectData.Target.SELF)]),
				_skill("guard", [StorySkills.shield_effect(1, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var applied: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(applied.state.player.stat_value(Constants.CombatStat.STRENGTH) == 12.0
				and applied.state.player.stat_value(Constants.CombatStat.MAGIC) == 7.0
				and is_equal_approx(applied.state.enemies[0].stat_value(Constants.CombatStat.STRENGTH), 8.0),
				"Both sides immediately use the newly applied positive and negative stat modifiers")
			var paused: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			var skill_ticks: int = 0
			for event: BattleSimulationResult.Event in paused.events:
				if event is BattleSimulationResult.EffectTicked:
					skill_ticks += 1
			tests.check(skill_ticks == 0 and paused.state.player.health == 100 and paused.state.enemies[0].health == 490
				and paused.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 2
				and paused.state.player.modifier_turns(Constants.CombatStat.MAGIC, -1) == 2
				and paused.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, 1) == 2
				and paused.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, -1) == 2
				and paused.state.player.status_turns(SkillEffectData.Kind.POISON) == 2
				and paused.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 2,
				"A second skill activation preserves poison HP and every positive and negative status timer on both sides")
			var player_turn: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(player_turn.state.player.health == 100 and player_turn.state.player.shield_amount() == 0
				and player_turn.state.enemies[0].health == 472
				and player_turn.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 1
				and player_turn.state.player.modifier_turns(Constants.CombatStat.MAGIC, -1) == 2
				and player_turn.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, 1) == 2
				and player_turn.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, -1) == 2
				and player_turn.state.player.status_turns(SkillEffectData.Kind.POISON) == 1
				and player_turn.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 1,
				"A physical player attack ticks poison and spends strength charges, preserving unused intellect charges")
			var enemy_turn: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(enemy_turn.state.player.health == 92 and enemy_turn.state.enemies[0].health == 472
				and enemy_turn.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 1
				and enemy_turn.state.player.modifier_turns(Constants.CombatStat.MAGIC, -1) == 2
				and enemy_turn.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, 1) == 1
				and enemy_turn.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, -1) == 1
				and enemy_turn.state.player.status_turns(SkillEffectData.Kind.POISON) == 1
				and enemy_turn.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 1,
				"After poison spent the shield, an enemy attack deals eight HP and spends only enemy stat duration, leaving panda modifiers and all poison unchanged")
			var player_expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(player_expired.state.player.health == 91 and player_expired.state.enemies[0].health == 454
				and player_expired.state.player.stat_value(Constants.CombatStat.STRENGTH) == 10.0
				and player_expired.state.player.stat_value(Constants.CombatStat.MAGIC) == 7.0
				and player_expired.state.player.status_turns(SkillEffectData.Kind.POISON) == 0
				and player_expired.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 0
				and is_equal_approx(player_expired.state.enemies[0].stat_value(Constants.CombatStat.STRENGTH), 8.0),
				"The panda's last boosted hit and both final poison ticks resolve before their own statuses expire; enemy modifiers remain")
			var enemy_expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(enemy_expired.state.player.health == 83
				and enemy_expired.state.enemies[0].stat_value(Constants.CombatStat.STRENGTH) == 10.0
				and enemy_expired.state.enemies[0].statuses.is_empty()
				and applied.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 2,
				"The enemy's second eight-damage attack uses its modifiers before they expire, without changing earlier snapshots")
		)

		await tests.it("publishes effective stats in detached snapshots", func() -> void:
			var actor: BattleCombatantState = StoryBattle.actor(100, 10, 10)
			var erosion: SkillEffectData = StorySkills.stat_change(0.2, 3, SkillEffectData.Target.OPPONENT)
			erosion.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
			actor.apply_status(erosion, 1)
			var view: BattleCombatantState = actor.snapshot()
			var change: BattleStatusEffect = actor.first_status(SkillEffectData.Kind.MODIFY_STAT).snapshot()
			change.stat_change_fraction = 0.4
			view.apply_status_snapshot(change)
			tests.check(is_equal_approx(view.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 6.0)
				and is_equal_approx(actor.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 8.0),
				"Replacing a status snapshot updates effective defense only on the receiving combatant")
			change.remaining = 1
			view.apply_status_snapshot(change)
			tests.check(is_equal_approx(view.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 6.0)
				and view.modifier_turns(Constants.CombatStat.PHYSICAL_DEFENSE, -1) == 1,
				"A duration-only status update keeps its stat change and changes the displayed duration")
			change.remaining = 0
			view.apply_status_snapshot(change)
			tests.check(view.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 10.0
				and view.statuses.is_empty() and actor.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 8.0,
				"A removed status snapshot restores the receiving actor's base defense without touching its source")
			actor.consume_status_instance(change.instance_id)
			tests.check(actor.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 8.0,
				"Decreasing an active modifier's duration retains its effective defense")
			actor.consume_status_instance(change.instance_id)
			actor.consume_status_instance(change.instance_id)
			tests.check(actor.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 10.0
				and actor.statuses.is_empty(),
				"Consuming the modifier's last turn immediately restores its effective base defense")
		)

		await tests.it("uses a healer pet on the injured panda or pet without extra damage", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(50)
			var heal: SkillData = _skill("pet_heal", [StorySkills.healing(0.1, SkillEffectData.Target.ALLY)])
			content.actor.skills = [heal]
			var summon: SkillData = _skill("summon_healer", [StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var simulation: BattleSimulation = _battle(_stats(100, 10, 0), StoryBattle.enemy(200, 4), [summon])
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var panda_healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(panda_healed.state.player.health == 100 and panda_healed.state.enemies[0].health == 180
				and panda_healed.state.player.pet.health == 50,
				"The healer restores missing panda HP up to its maximum and adds no pet damage")
			tests.check((panda_healed.events[2] as BattleSimulationResult.SkillUsed).target_slots == [Constants.BATTLE_PLAYER_SLOT],
				"Healing playback identifies the panda rather than the enemy")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var pet_healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(pet_healed.state.player.health == 100 and pet_healed.state.player.pet.health == 50
				and pet_healed.state.enemies[0].health == 170,
				"After intercepting four damage the healer restores ten percent of its own maximum, capped at full HP")
		)

		await tests.it("uses a pet buff for one real attack instead of dealing pet damage", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(20)
			var buff: SkillEffectData = StorySkills.stat_change(0.5, 1, SkillEffectData.Target.ALL_ALLIES)
			buff.modified_stat = Constants.CombatStat.STRENGTH
			buff.modifier_sign = 1
			content.actor.skills = [_skill("pet_rally", [buff])]
			var summon: SkillData = _skill("summon_buffer", [StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var strike: SkillData = _skill("charged_strike", [StorySkills.damage(1.0)])
			var simulation: BattleSimulation = _battle(_stats(100, 10, 0), StoryBattle.enemy(200), [summon, strike])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var rallied: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(rallied.state.enemies[0].health == 180
				and rallied.state.player.stat_value(Constants.CombatStat.STRENGTH) == 15.0,
				"The pet does not attack; its buff is applied after the panda's ten-damage ordinary strike")
			var struck: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(struck.state.enemies[0].health == 165
				and struck.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 0,
				"A charged attack uses the fifty-percent bonus once and consumes the buff")
			var refreshed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(refreshed.state.enemies[0].health == 155
				and refreshed.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 1
				and refreshed.state.player.pet.timed_statuses().size() == 1,
				"The next ordinary strike is unbuffed and the pet then prepares one new attack, without stacking charges")
		)

		await tests.it("weakens incoming attacks even while a pet intercepts them", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(60)
			var weakness: SkillEffectData = StorySkills.stat_change(0.3, 1, SkillEffectData.Target.ALL_OPPONENTS)
			weakness.modified_stat = Constants.CombatStat.STRENGTH
			content.actor.skills = [_skill("pet_disarm", [weakness])]
			var summon: SkillData = _skill("summon_disarmer", [StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var simulation: BattleSimulation = _battle(_stats(100, 10, 0), StoryBattle.enemy(200, 10), [summon])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var repeated: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(repeated.state.enemies[0].stat_value(Constants.CombatStat.STRENGTH) == 7.0
				and repeated.state.enemies[0].statuses.size() == 1
				and repeated.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, -1) == 1,
				"Repeated pet actions refresh one thirty-percent enemy weakness without increasing its power or duration")
			var reduced: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(reduced.state.player.health == 100 and reduced.state.player.pet.health == 53
				and reduced.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, -1) == 0,
				"Weakness reduces the intercepted attack from ten to seven damage and is consumed by that attack")
			var full: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(full.state.player.pet.health == 43,
				"A second mistake without a correct answer takes full damage instead of keeping free protection")
		)

		await tests.it("applies pet buffs to its own stats independently of owner buffs", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(60, 4)
			content.actor.magic = 3
			var summon: SkillData = _skill("summon", [StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var owner_magic: SkillEffectData = StorySkills.stat_change(0.5, 2, SkillEffectData.Target.SELF)
			owner_magic.modified_stat = Constants.CombatStat.MAGIC
			owner_magic.modifier_sign = 1
			var magic: SkillEffectData = StorySkills.stat_change(0.2, 4, SkillEffectData.Target.PET)
			magic.modified_stat = Constants.CombatStat.MAGIC
			magic.modifier_sign = 1
			var stats: CharacterData = _stats(100, 10, 4)
			content.actor.skills = [_skill("pet_spell", [StorySkills.damage(1.0, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])]
			var simulation: BattleSimulation = _battle(stats, StoryBattle.enemy(200), [summon,
				_skill("owner_magic_buff", [owner_magic]), _skill("pet_magic_buff", [magic])], true)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var spawned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(spawned.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 4.0
				and spawned.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 3.0
				and spawned.state.player.pet.data.max_health == 60,
				"Summoning uses exactly the pet's four strength, three intellect and sixty HP, not its owner's stats")
			var pet_buffed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			tests.check(not magic.hidden and pet_buffed.state.player.pet.timed_statuses().size() == 1,
				"The pet's own ordinary buff remains visible")
			var empowered: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(empowered.state.player.stat_value(Constants.CombatStat.MAGIC) == 6.0,
				"A magic buff immediately raises owner magic from four to six")
			var boosted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(boosted.state.enemies[0].health == 186 and boosted.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 4.0
				and is_equal_approx(boosted.state.player.pet.stat_value(Constants.CombatStat.MAGIC), 3.6),
				"An owner buff does not rescale the pet; its personal modifier applies only to its own intellect")
			var ordinary: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(ordinary.state.enemies[0].health == 176 and ordinary.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 4.0
				and is_equal_approx(ordinary.state.player.pet.stat_value(Constants.CombatStat.MAGIC), 3.6),
				"Owner buff expiration leaves pet stats and its own active buff unchanged")
			var lasting: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(is_equal_approx(lasting.state.player.pet.stat_value(Constants.CombatStat.MAGIC), 3.6),
				"The pet's four-turn modifier counts only ordinary player attacks, not the intervening skill activations")
			var expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(expired.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 3.0
				and spawned.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 3.0
				and is_equal_approx(boosted.state.player.pet.stat_value(Constants.CombatStat.MAGIC), 3.6)
				and content.actor.strength == 4 and content.actor.magic == 3,
				"Pet modifier expiration restores its own base intellect without editing old snapshots or shared content")
			var view: BattleCombatantState = spawned.state.player.pet.snapshot()
			for result: BattleSimulationResult in [pet_buffed, empowered, boosted, ordinary, lasting, expired]:
				for event: BattleSimulationResult.Event in result.events:
					if event is BattleSimulationResult.StatusChanged:
						var change: BattleSimulationResult.StatusChanged = event as BattleSimulationResult.StatusChanged
						if change.slot == Constants.BATTLE_PET_SLOT:
							view.apply_status_snapshot(change.status)
				tests.check(is_equal_approx(view.stat_value(Constants.CombatStat.STRENGTH), result.state.player.pet.stat_value(Constants.CombatStat.STRENGTH))
					and is_equal_approx(view.stat_value(Constants.CombatStat.MAGIC), result.state.player.pet.stat_value(Constants.CombatStat.MAGIC)),
					"Pet status events reproduce personal buff application and expiration on a detached playback state")
		)

		await tests.it("keeps wounds and statuses when upgrading a living pet", func() -> void:
			var summon: SkillData = StoryBattle.attacking_summon(preload("res://game_data/skill/forest/sprout.tres"))
			summon.pet.upgrades[0].physical_defense = 2
			summon.pet.upgrades[0].magic_defense = 6
			summon.pet.upgrades[1].physical_defense = 3
			summon.pet.upgrades[1].magic_defense = 7
			var other: SkillData = preload("res://game_data/skill/lava/coal_helper.tres")
			var strength: SkillEffectData = StorySkills.stat_change(0.5, 3, SkillEffectData.Target.PET)
			strength.modified_stat = Constants.CombatStat.STRENGTH
			strength.modifier_sign = 1
			var vulnerability: SkillEffectData = StorySkills.stat_change(0.2, 3, SkillEffectData.Target.PET)
			vulnerability.modified_stat = Constants.CombatStat.MAGIC_DEFENSE
			var weakness: SkillEffectData = StorySkills.stat_change(0.5, -1, SkillEffectData.Target.SELF)
			weakness.modified_stat = Constants.CombatStat.MAGIC
			weakness.modifier_sign = -1
			var owner: CharacterData = _stats(100, 1, 10)
			owner.magic_defense = 10
			var simulation: BattleSimulation = _battle(owner, StoryBattle.enemy(1000, 12),
				[summon, _skill("pet_strength", [strength, vulnerability]), other, _skill("owner_weakness", [weakness])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var spawned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 4)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.can_use_skill(1) and not simulation.can_use_skill(3),
				"A recharged summon offers the living pet's next form but cannot replace it with a different pet")
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var changed: BattleSimulationResult.ActorChanged = second.events[1] as BattleSimulationResult.ActorChanged
			tests.check(second.state.player.pet.form == 1 and second.state.player.pet.data.id == summon.pet.upgrades[0].id
				and second.state.player.pet.health == 2 and second.state.player.pet.data.max_health == 12,
				"The second form uses its own twelve-HP maximum and retains all ten wounds")
			tests.check(second.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 6.0
				and second.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 5.0
				and second.state.player.pet.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 2.0
				and second.state.player.pet.modifier_turns(Constants.CombatStat.STRENGTH, 1, false) == 2
				and is_equal_approx(second.state.player.pet.stat_value(Constants.CombatStat.MAGIC_DEFENSE), 4.8)
				and second.state.player.pet.modifier_turns(Constants.CombatStat.MAGIC_DEFENSE, -1, false) == 3,
				"An upgrade uses the next form's own five stats, preserving pet modifiers and ignoring owner weakness")
			tests.check(changed.type == Constants.BattleEventType.ACTOR_FORM_CHANGED
				and changed.slot == Constants.BATTLE_PET_SLOT and changed.actor.form == 1
				and changed.actor.health == 2 and changed.actor.data.max_health == 12
				and changed.actor.stat_value(Constants.CombatStat.STRENGTH) == 6.0,
				"Form playback receives the complete upgraded actor, including its wounds, effective stats and statuses")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var third: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(third.state.player.pet.form == 2 and third.state.player.pet.data.id == summon.pet.upgrades[1].id
				and third.state.player.pet.health == 3 and third.state.player.pet.data.max_health == 13
				and third.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 7.5
				and third.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 6.0
				and third.state.player.pet.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 3.0
				and is_equal_approx(third.state.player.pet.stat_value(Constants.CombatStat.MAGIC_DEFENSE), 5.6),
				"The third form uses its own new bases without losing wounds or modifiers")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.is_skill_ready(1) and simulation.can_use_skill(1) and not simulation.can_use_skill(3),
				"A wounded final-form pet offers its own charged empowerment but cannot be replaced by another summon")
			tests.check(spawned.state.player.pet.form == 0 and spawned.state.player.pet.health == 11
				and second.state.player.pet.form == 1 and second.state.player.pet.health == 2
				and changed.actor.form == 1,
				"Later evolutions leave earlier result and playback snapshots unchanged")
			var defeated: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(defeated.state.player.pet == null and simulation.can_use_skill(1),
				"The final form can die normally and only its defeat makes a new summon available")
			var renewed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(renewed.state.player.pet.form == 0 and renewed.state.player.pet.health == 11
				and renewed.state.player.pet.data.id == summon.pet.actor.id
				and renewed.state.player.pet.timed_statuses().is_empty()
				and (renewed.events[1] as BattleSimulationResult.ActorChanged).type == Constants.BattleEventType.ACTOR_SPAWNED,
				"Resummoning after final-form death starts from the first form's own stats and no old temporary buffs")
		)

		await tests.it("empowers an already final form through another summon", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(8, 12)
			content.upgrades = [StoryBattle.enemy(9, 14), StoryBattle.enemy(10, 20)]
			content.upgrades[1].magic = 40
			var attack: SkillData = _skill("mixed_pet_attack", [StorySkills.damage(1.0),
				StorySkills.damage(1.0, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])
			for form: EnemyData in [content.actor, content.upgrades[0], content.upgrades[1]]:
				form.skills = [attack]
			var summon: SkillData = _skill("summon", [StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var simulation: BattleSimulation = _battle(_stats(17, 33, 67), StoryBattle.enemy(1000, 2), [summon])
			for form: int in 3:
				simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
				simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var before: BattleSimulationState = simulation.snapshot()
			tests.check(simulation.can_use_skill(1) and before.player.pet.form == 2 and before.player.pet.health == 8,
				"A charged summon remains usable on a wounded third-form pet")
			var empowered: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(empowered.state.player.pet.form == 2 and empowered.state.player.pet.health == 8
				and empowered.state.player.pet.data.max_health == 10 and empowered.state.charges[1] == 0
				and empowered.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 30.0
				and empowered.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 60.0,
				"The final-form summon spends its charge for +50% strength and intellect without healing or replacing the pet")
			tests.check(empowered.events.size() == 3
				and (empowered.events[0] as BattleSimulationResult.SkillUsed).target_slots == [Constants.BATTLE_PET_SLOT]
				and (empowered.events[1] as BattleSimulationResult.StatusChanged).slot == Constants.BATTLE_PET_SLOT
				and (empowered.events[2] as BattleSimulationResult.StatusChanged).slot == Constants.BATTLE_PET_SLOT
				and empowered.state.player.pet.timed_statuses().size() == 2,
				"Empowerment emits two visible pet status applications, not a spawn, form change or healing event")
			var waiting: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(waiting.state.player.pet.health == 6
				and waiting.state.player.pet.modifier_turns(Constants.CombatStat.STRENGTH, 1, false) == 2
				and waiting.state.player.pet.modifier_turns(Constants.CombatStat.MAGIC, 1, false) == 2,
				"Enemy attacks can still wound the empowered pet and do not spend its two attack turns")
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(waiting.state.enemies[0].health - first.state.enemies[0].health == 123
				and first.state.enemies[0].health - second.state.enemies[0].health == 123
				and first.state.player.pet.modifier_turns(Constants.CombatStat.STRENGTH, 1, false) == 1
				and second.state.player.pet.timed_statuses().is_empty()
				and second.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 20.0
				and second.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 40.0,
				"Both following pet attacks use boosted physical and magical damage, then both buffs expire")
			var again: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var renewed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(renewed.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 30.0
				and renewed.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 60.0
				and renewed.state.player.pet.modifier_turns(Constants.CombatStat.STRENGTH, 1, false) == 2
				and renewed.state.player.pet.timed_statuses().size() == 2
				and renewed.state.player.pet.health == 6 and before.player.pet.timed_statuses().is_empty()
				and empowered.state.player.pet.health == 8 and again.state.player.pet.timed_statuses().size() == 2
				and content.upgrades[1].strength == 20 and content.final_form_effects[0].duration == 2,
				"Further charged uses renew the opportunity without exceeding +50%, healing, or mutating earlier snapshots and content")
		)

		await tests.it("heals using the health established at summoning", func() -> void:
			var summon: SkillData = StoryBattle.attacking_summon(preload("res://game_data/skill/forest/sprout.tres"))
			summon.pet.actor.max_health = 40
			summon.pet.actor.physical_defense = 0
			var heal: SkillData = _skill("heal_pet", [StorySkills.healing(0.2, SkillEffectData.Target.PET)])
			var party_heal: SkillData = _skill("heal_party", [StorySkills.healing(0.5, SkillEffectData.Target.ALL_ALLIES)])
			var simulation: BattleSimulation = _battle(_stats(100, 1, 10), StoryBattle.enemy(1000, 20), [summon, heal, party_heal])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(not simulation.can_use_skill(2) and not simulation.can_use_skill(3),
				"A full-health pet does not enable either pet-only or party healing")
			var hurt: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(simulation.can_use_skill(2) and simulation.can_use_skill(3) and not simulation.can_use_skill(1),
				"An injured pet enables healing but never free replacement by another summon")
			var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			var change: BattleSimulationResult.HealthChanged = healed.events[1] as BattleSimulationResult.HealthChanged
			tests.check(healed.state.player.pet.health == 28 and healed.state.player.pet.data.max_health == 40
				and change.slot == Constants.BATTLE_PET_SLOT and change.previous_health == 20 and change.health == 28
				and change.cause == SkillEffectData.Kind.HEAL,
				"Pet healing restores eight HP from its own forty-HP maximum, including playback")
			var full: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			tests.check(full.state.player.pet.health == 40 and full.state.player.health == 100
				and hurt.state.player.pet.health == 20 and summon.pet.actor.max_health == 40,
				"Party healing caps at the summoned maximum without overwriting earlier injury or shared base HP")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(not simulation.can_use_skill(2) and not simulation.can_use_skill(3),
				"Recharged healing cards remain unavailable once the pet has reached its runtime maximum")
		)

		await tests.it("summons the same five pet stats with weak and strong owners", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(7, 3)
			content.actor.magic = 2
			content.actor.physical_defense = 4
			content.actor.magic_defense = 5
			var summon: SkillData = _skill("summon", [StorySkills.effect(SkillEffectData.Kind.SUMMON, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var stats: CharacterData = _stats(41, 5, 19)
			stats.physical_defense = 8
			stats.magic_defense = 12
			var simulation: BattleSimulation = _battle(stats, StoryBattle.enemy(200), [summon])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var spawned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var pet: BattleCombatantState = spawned.state.player.pet
			tests.check(pet.health == 7 and pet.data.max_health == 7 and pet.attack_power() == 3
				and pet.stat_value(Constants.CombatStat.MAGIC) == 2.0
				and pet.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 4.0
				and pet.stat_value(Constants.CombatStat.MAGIC_DEFENSE) == 5.0,
				"All five pet stats remain its authored 7/3/2/4/5 despite the owner's higher 41/5/19/8/12 stats")
			tests.check(content.actor.max_health == 7 and content.actor.strength == 3 and content.actor.magic == 2
				and content.actor.physical_defense == 4 and content.actor.magic_defense == 5,
				"Summoning never modifies the shared form Resource")
			var low: BattleSimulation = _battle(_stats(1, 1, 0), StoryBattle.enemy(20), [summon])
			low.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var minimal: BattleSimulationResult = low.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(minimal.state.player.pet.health == 7 and minimal.state.player.pet.attack_power() == 3
				and minimal.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 2.0
				and minimal.state.player.pet.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 4.0
				and minimal.state.player.pet.stat_value(Constants.CombatStat.MAGIC_DEFENSE) == 5.0,
				"A weak owner summons exactly the same own pet stats as a strong owner")
		)

		await tests.it("preserves permanent and hidden modifiers", func() -> void:
			var permanent: SkillEffectData = StorySkills.stat_change(0.2, -1, SkillEffectData.Target.SELF)
			permanent.modified_stat = Constants.CombatStat.MAGIC
			permanent.modifier_sign = 1
			var hidden: SkillEffectData = StorySkills.stat_change(0.3, 1, SkillEffectData.Target.SELF)
			hidden.modified_stat = Constants.CombatStat.STRENGTH
			hidden.modifier_sign = 1
			hidden.hidden = true
			var temporary: SkillEffectData = permanent.duplicate() as SkillEffectData
			temporary.stat_change_fraction = 0.4
			temporary.duration = 2
			var simulation: BattleSimulation = _battle(_stats(), StoryBattle.enemy(200),
				[_skill("buffs", [permanent, hidden]), _skill("temporary_magic", [temporary])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var applied: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(applied.state.player.stat_value(Constants.CombatStat.STRENGTH) == 13.0
				and applied.state.player.stat_value(Constants.CombatStat.MAGIC) == 12.0
				and applied.state.player.timed_statuses().size() == 1
				and applied.state.player.timed_statuses()[0].remaining == -1,
				"Visibility and permanence are independent: a hidden timed buff works while a visible permanent buff is presented")
			var expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(expired.state.enemies[0].health == 177 and expired.state.player.stat_value(Constants.CombatStat.STRENGTH) == 10.0,
				"A hidden timed buff affects the next hit and expires normally rather than becoming permanent")
			var later: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(later.state.player.stat_value(Constants.CombatStat.MAGIC) == 12.0
				and later.state.player.statuses.size() == 1 and later.state.player.timed_statuses()[0].remaining == -1,
				"A visible permanent stat buff remains active without consuming turns")
			var renewed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(renewed.state.player.stat_value(Constants.CombatStat.MAGIC) == 14.0
				and renewed.state.player.statuses.size() == 1 and renewed.state.player.timed_statuses()[0].remaining == -1
				and renewed.state.player.timed_statuses()[0].stat_change_fraction == 0.4,
				"A stronger timed application shares the same slot and keeps the permanent duration rather than stacking or turning it finite")
		)

	)
	await tests.finish()


func _battle(stats: CharacterData, enemy: EnemyData, skills: Array[SkillData], magical_basic: bool = false) -> BattleSimulation:
	var slots: Array[SkillSlotData] = [_basic()]
	if magical_basic:
		slots[0].skill = _skill("spell", [StorySkills.damage(1.0, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])
	for skill: SkillData in skills:
		var slot: SkillSlotData = SkillSlotData.new()
		slot.skill = skill
		slot.threshold = 1
		slots.append(slot)
	return BattleSimulation.create(stats, slots, [StoryBattle.wave([enemy])])


func _stats(health: int = 100, strength: int = 10, magic: int = 10) -> CharacterData:
	var result: CharacterData = CharacterData.new()
	result.max_health = health
	result.strength = strength
	result.magic = magic
	return result


func _basic() -> SkillSlotData:
	var slot: SkillSlotData = SkillSlotData.new()
	slot.skill = preload("res://game_data/skill/basic_attack.tres")
	slot.trigger = Constants.SkillTrigger.CORRECT_ANSWER
	return slot


func _skill(id: String, effects: Array[SkillEffectData]) -> SkillData:
	var skill: SkillData = SkillData.new()
	skill.id = id
	skill.effects = effects
	return skill
