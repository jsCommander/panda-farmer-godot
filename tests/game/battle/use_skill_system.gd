extends Node

# --- @onready ---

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
			player.skill_slot("attack").skill = DR.skills["mage_fireball"]
			player.skill_slot("support").skill = DR.skills["common_heal"]
			player.skill_slot("ultimate").skill = DR.skills["warrior_blade_whirlwind"]
			tests.check(player.skill_slot("tactic").skill == null and not player.skill_slot("tactic").accepts(DR.skills["mage_arcane_shield"]),
				"The pet slot starts empty and rejects non-summoning support cards")
			player.skill_slot("tactic").skill = DR.skills["summoner_first_helper"]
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
				_skill("physical", [_effect(SkillEffectData.Kind.DAMAGE, 1.0)]),
				_skill("magic", [_effect(SkillEffectData.Kind.DAMAGE, 1.0, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)]),
				_skill("bleed", [_effect(SkillEffectData.Kind.POISON, 0.1, 4)])])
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
			enemy.skills = [_skill("small_dots", [_effect(SkillEffectData.Kind.POISON, 0.1, 2),
				_effect(SkillEffectData.Kind.BURN, 0.1, 2, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])]
			simulation = _battle(stats, enemy, [_skill("shield", [_effect(SkillEffectData.Kind.SHIELD, 1.0, 0, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var shielded: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(shielded.state.player.health == 100 and shielded.state.player.shield_amount() == 1
				and shielded.state.player.status_turns(SkillEffectData.Kind.POISON) == 2
				and shielded.state.player.status_turns(SkillEffectData.Kind.BURN) == 2,
				"Using a shield leaves both tiny periodic effects at their full duration without dealing damage")
			var ticking: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(ticking.state.player.health == 98 and ticking.state.player.shield_amount() == 1,
				"Even very small physical poison and magical burn each tick for one HP through their matching defenses without spending a shield")
			var expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(expired.state.player.health == 96 and expired.state.player.shield_amount() == 1
				and expired.state.player.status_turns(SkillEffectData.Kind.POISON) == 0
				and expired.state.player.status_turns(SkillEffectData.Kind.BURN) == 0,
				"Both tiny effects deal one whole HP on each of their two ticks and then expire normally")
		)

		await tests.it("spends one shield on a complete attack before reflection", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy(200, 10)
			enemy.skills = [_skill("double_record", [_effect(SkillEffectData.Kind.DAMAGE, 10.0), _effect(SkillEffectData.Kind.DAMAGE, 10.0)])]
			var simulation: BattleSimulation = _battle(_stats(), enemy, [_skill("shield", [_effect(SkillEffectData.Kind.SHIELD, 1.0, 0, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var blocked: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(blocked.state.player.health == 100 and blocked.state.player.shield_amount() == 0,
				"One shield cancels the full 200-damage attack, including both of its damage records")
			var unprotected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(unprotected.state.outcome == Constants.BattleOutcome.DEFEAT,
				"The spent shield does not protect from the next attack")
			enemy = StoryBattle.enemy(200, 10)
			simulation = _battle(_stats(), enemy, [_skill("reflect", [_effect(SkillEffectData.Kind.REFLECT, 0.5, 2, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var reflected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(reflected.state.player.health == 90 and reflected.state.enemies[0].health == 185
				and reflected.state.player.status_turns(SkillEffectData.Kind.REFLECT) == 1,
				"Reflection deals its paid strength multiplier, consumes one response and does not prevent incoming damage")
			enemy.skills = [_skill("split_hit", [_effect(SkillEffectData.Kind.DAMAGE, 0.5), _effect(SkillEffectData.Kind.DAMAGE, 0.5)])]
			simulation = _battle(_stats(), enemy, [_skill("guard_and_reflect", [
				_effect(SkillEffectData.Kind.SHIELD, 1.0, 0, SkillEffectData.Target.SELF),
				_effect(SkillEffectData.Kind.REFLECT, 0.5, 2, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var protected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(protected.state.player.health == 100 and protected.state.enemies[0].health == 185
				and protected.state.player.status_turns(SkillEffectData.Kind.REFLECT) == 1,
				"A blocked multi-record attack consumes one shield and one paid reflection response, not two")
			enemy.skills = [_skill("enemy_reflect", [_effect(SkillEffectData.Kind.REFLECT, 1.0, 2, SkillEffectData.Target.SELF)])]
			simulation = _battle(_stats(), enemy, [_skill("shield", [_effect(SkillEffectData.Kind.SHIELD, 1.0, 0, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var response: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(response.state.player.health == 100 and response.state.player.shield_amount() == 0
				and response.state.enemies[0].status_turns(SkillEffectData.Kind.REFLECT) == 1,
				"The panda's shield also completely blocks one incoming reflection response without cancelling its paid charge")
		)

		await tests.it("heals self and allies by their own maximum health", func() -> void:
			var stats: CharacterData = _stats()
			var simulation: BattleSimulation = _battle(stats, StoryBattle.enemy(200, 30), [
				_skill("heal", [_effect(SkillEffectData.Kind.HEAL, 0.2, 0, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(healed.state.player.health == 90, "Healing returns 20% of recipient max HP, not a fraction of strength or missing HP")
			var caster: BattleCombatantState = StoryBattle.actor(100, 10)
			var ally: BattleCombatantState = StoryBattle.actor(40, 10)
			caster.health = 50
			ally.health = 10
			var heal: SkillData = _skill("party_heal", [_effect(SkillEffectData.Kind.HEAL, 0.1, 0, SkillEffectData.Target.ALL_ALLIES)])
			var result: SkillEffectResult = BattleBalance.apply(heal, caster, [], -1, 1, [caster, ally])
			tests.check(result.caster.health == 60 and result.allies[1].health == 14 and caster.health == 50 and ally.health == 10,
				"An enemy party heal uses each ally's own maximum HP and returns detached runtime state")
			var single: SkillData = _skill("ally_heal", [_effect(SkillEffectData.Kind.HEAL, 0.1, 0, SkillEffectData.Target.ALLY)])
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
			var buff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.2, 3, SkillEffectData.Target.SELF)
			buff.modified_stat = Constants.CombatStat.STRENGTH
			buff.modifier_sign = 1
			var weakness: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.3, 2)
			weakness.modified_stat = Constants.CombatStat.STRENGTH
			var enemy: EnemyData = StoryBattle.enemy(200)
			enemy.skills = [_skill("curse", [_effect(SkillEffectData.Kind.POISON, 0.1, 2), weakness])]
			var recovery: SkillData = _skill("recovery", [_effect(SkillEffectData.Kind.HEAL, 0.1, 0, SkillEffectData.Target.SELF),
				_effect(SkillEffectData.Kind.CLEANSE, 1.0, 0, SkillEffectData.Target.SELF)])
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
			var allied: SkillData = _skill("allied_recovery", [_effect(SkillEffectData.Kind.HEAL, 0.5, 0, SkillEffectData.Target.ALLY),
				_effect(SkillEffectData.Kind.CLEANSE, 1.0, 0, SkillEffectData.Target.ALLY)])
			var result: SkillEffectResult = BattleBalance.apply(allied, caster, [], -1, 1, [caster, ally])
			tests.check(result.caster.health == 60 and result.allies[1].health == 30 and not result.allies[1].has_debuff()
				and result.ally_targets == [1] and ally.has_debuff(),
				"Healing and cleansing keep the same chosen ally even after healing changes the lowest-health ordering")
		)

		await tests.it("offers allied recovery and shields only with a valid recipient", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(30)
			var summon: SkillData = _skill("summon", [_effect(SkillEffectData.Kind.SUMMON, 1.0, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var recovery: SkillData = _skill("allied_recovery", [_effect(SkillEffectData.Kind.HEAL, 0.1, 0, SkillEffectData.Target.ALLY),
				_effect(SkillEffectData.Kind.CLEANSE, 1.0, 0, SkillEffectData.Target.ALLY)])
			var shield: SkillData = _skill("allied_shield", [_effect(SkillEffectData.Kind.SHIELD, 5.0, 0, SkillEffectData.Target.ALLY)])
			var enemy: EnemyData = StoryBattle.enemy(500, 5)
			enemy.skills = [_skill("poison_hit", [_effect(SkillEffectData.Kind.DAMAGE, 1.0), _effect(SkillEffectData.Kind.POISON, 0.1, 2)])]
			var simulation: BattleSimulation = _battle(_stats(100, 1, 0), enemy, [summon, recovery, shield])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(not simulation.can_use_skill(2), "Full-health panda and pet do not waste a charged allied recovery")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(simulation.can_use_skill(2) and simulation.snapshot().player.health == 100,
				"A wounded poisoned pet makes allied recovery available even while its owner is healthy")
			var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(healed.state.player.health == 100 and healed.state.player.pet.health == 28
				and not healed.state.player.pet.has_debuff()
				and (healed.events[0] as BattleSimulationResult.SkillUsed).target_slots == [Constants.BATTLE_PET_SLOT],
				"Allied recovery heals and cleanses the actual pet and names it as the playback recipient")
			var guarded: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			tests.check(guarded.state.player.shield_amount() == 0 and guarded.state.player.pet.shield_amount() == 5,
				"An allied shield protects the wounded pet instead of its full-health owner")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(not simulation.can_use_skill(3) and simulation.is_skill_ready(3),
				"A shielded chosen ally preserves the recharged shield card even if the owner has no shield")
			var blocked: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(blocked.state.player.pet.health == 28 and blocked.state.player.pet.shield_amount() == 4
				and simulation.can_use_skill(3), "Blocking spends the pet's shield and makes protection available again")
		)

		await tests.it("refreshes one shield on allies and enemies without adding blocks", func() -> void:
			var content: PetData = PetData.new()
			content.magic_scaling = 0.0
			content.actor = StoryBattle.enemy(30)
			content.actor.skills = [_skill("rest", [_effect(SkillEffectData.Kind.HEAL, 0.1, 0, SkillEffectData.Target.SELF)])]
			var summon: SkillData = _skill("summon", [_effect(SkillEffectData.Kind.SUMMON, 1.0, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var enemy: EnemyData = StoryBattle.enemy(200, 10)
			enemy.skills = [_skill("guarded_hit", [_effect(SkillEffectData.Kind.SHIELD, 2.0, 0, SkillEffectData.Target.SELF),
				_effect(SkillEffectData.Kind.DAMAGE, 1.0)])]
			var simulation: BattleSimulation = _battle(_stats(100, 10, 0), enemy, [summon,
				_skill("party_guard", [_effect(SkillEffectData.Kind.SHIELD, 3.0, 0, SkillEffectData.Target.ALL_ALLIES)]),
				_skill("weak_guard", [_effect(SkillEffectData.Kind.SHIELD, 1.0, 0, SkillEffectData.Target.SELF)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var protected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var repeated: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(repeated.state.enemies[0].shield_amount() == 2 and repeated.state.enemies[0].statuses.size() == 1
				and repeated.state.player.shield_amount() == 3 and repeated.state.player.pet.shield_amount() == 1
				and repeated.state.player.pet.health == 30,
				"Two enemy guards retain one two-block shield while their hits spend two of the pet's three paid blocks")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.can_use_skill(2) and not simulation.can_use_skill(3) and simulation.is_skill_ready(3),
				"A wounded shield makes the party guard useful, but a weaker self shield cannot add to existing protection or spend its charge")
			var refreshed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(refreshed.state.player.shield_amount() == 3 and refreshed.state.player.pet.shield_amount() == 3
				and refreshed.state.player.statuses.size() == 1 and refreshed.state.player.pet.statuses.size() == 1
				and protected.state.player.pet.shield_amount() == 3 and repeated.state.player.pet.shield_amount() == 1,
				"Refreshing keeps the panda at three blocks and restores the pet to three rather than adding three, with detached earlier snapshots")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(not simulation.can_use_skill(2) and simulation.is_skill_ready(2),
				"A fully protected party keeps its recharged shield card instead of wasting it on a non-stacking refresh")
		)

		await tests.it("spends defensive charges on incoming hits", func() -> void:
			var armor: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.5, 1, SkillEffectData.Target.SELF)
			armor.modified_stat = Constants.CombatStat.MAGIC_DEFENSE
			armor.modifier_sign = 1
			var stats: CharacterData = _stats()
			stats.magic_defense = 10
			var physical: EnemyData = StoryBattle.enemy(200, 10)
			var magical: EnemyData = StoryBattle.enemy(200)
			magical.magic = 20
			magical.skills = [_skill("split_spell", [_effect(SkillEffectData.Kind.DAMAGE, 1.0, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL),
				_effect(SkillEffectData.Kind.DAMAGE, 1.0, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])]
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
			slot.skill = _skill("small_area", [_effect(SkillEffectData.Kind.DAMAGE, 0.2, 0, SkillEffectData.Target.ALL_OPPONENTS)])
			slot.threshold = 1
			var simulation: BattleSimulation = BattleSimulation.create(_stats(100, 1), [_basic(), slot],
				[StoryBattle.wave([StoryBattle.enemy(20), StoryBattle.enemy(20)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var mass: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check((mass.events[0] as BattleSimulationResult.SkillUsed).target_slots == [0, 1]
				and mass.state.enemies[0].health == 18 and mass.state.enemies[1].health == 19,
				"A small mass hit names every living recipient and immediately removes at least one HP from each")
			var crab: PetData = PetData.new()
			crab.actor = StoryBattle.enemy(50)
			crab.actor.physical_defense = 10
			var guard: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.2, 2, SkillEffectData.Target.SELF)
			guard.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
			guard.modifier_sign = 1
			crab.actor.skills = [_skill("guarded_hit", [_effect(SkillEffectData.Kind.DAMAGE, 0.6), guard])]
			var summon: SkillData = _skill("crab_summon", [_effect(SkillEffectData.Kind.SUMMON, 1.0, 0, SkillEffectData.Target.SELF)])
			summon.pet = crab
			var enemy: EnemyData = StoryBattle.enemy(200, 10)
			enemy.skills = [_skill("party_hit", [_effect(SkillEffectData.Kind.DAMAGE, 1.0, 0, SkillEffectData.Target.ALL_OPPONENTS)])]
			simulation = _battle(_stats(), enemy, [summon,
				_skill("heal_party", [_effect(SkillEffectData.Kind.HEAL, 0.1, 0, SkillEffectData.Target.ALL_ALLIES)])])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var attack: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(is_equal_approx(attack.state.player.pet.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 12.0),
				"A pet's self-targeted defensive rider reaches itself, not a nonexistent pet of the pet")
			var hurt: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(hurt.state.player.health == 90 and hurt.state.player.pet.health == 59,
				"A hostile mass hit wounds both panda and pet with their own defense; the owner's snapshot cannot restore the pet")
			var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(healed.state.player.health == 100 and healed.state.player.pet.health == 60
				and hurt.state.player.pet.health == 59 and crab.actor.max_health == 50,
				"A party heal updates the owner and its pet together, caps their own maxima and leaves earlier snapshots intact")
		)

		await tests.it("still damages enemies without a pet recipient", func() -> void:
			var summon: SkillData = preload("res://game_data/skill/district/yard_pigeon.tres")
			var simulation: BattleSimulation = _battle(_stats(), StoryBattle.enemy(1000, 30), [
				DR.skills["summoner_pet_strength"], DR.skills["summoner_grove_bond"],
				DR.skills["summoner_stellar_resonance"], DR.skills["summoner_dark_power"], summon])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.can_use_skill(1) and simulation.can_use_skill(2) and simulation.can_use_skill(3)
				and not simulation.can_use_skill(4) and simulation.snapshot().charges[4] == 1,
				"Without a pet, damaging pet enhancements are usable while a pet-only ultimate keeps its charge")
			var physical: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var grove: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			var magical: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			tests.check(physical.state.enemies[0].health == 985 and grove.state.enemies[0].health == 977
				and magical.state.enemies[0].health == 972 and magical.state.player.pet == null,
				"The three authored mixed skills deal their five, eight and five damage even before the first summon")
			tests.check((physical.events[0] as BattleSimulationResult.SkillUsed).target_slots == [0]
				and (grove.events[0] as BattleSimulationResult.SkillUsed).target_slots == [0]
				and (magical.events[0] as BattleSimulationResult.SkillUsed).target_slots == [0]
				and magical.state.player.statuses.is_empty(),
				"Mixed-skill playback has no phantom pet recipient or fallback buff on the panda")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 5)
			tests.check(simulation.can_use_skill(4), "A living pet makes the pet-only ultimate available")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var boosted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(boosted.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 16.5
				and boosted.state.player.pet.modifier_turns(Constants.CombatStat.STRENGTH, 1, false) == 3
				and (boosted.events[0] as BattleSimulationResult.SkillUsed).target_slots == [0, Constants.BATTLE_PET_SLOT],
				"With a pet, the same attack still applies its full rider to the real pet recipient")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(simulation.snapshot().player.pet == null and not simulation.can_use_skill(4),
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
			var simulation: BattleSimulation = _battle(stats, enemy, [DR.skills["warrior_armor_piercing_strike"],
				DR.skills["mage_starfall"], DR.skills["mage_arcane_shield"], DR.skills["poisoner_caustic_spores"]])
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
			var strength: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.5, 10, SkillEffectData.Target.SELF)
			strength.modified_stat = Constants.CombatStat.STRENGTH
			strength.modifier_sign = 1
			var magic: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.5, 10, SkillEffectData.Target.SELF)
			magic.modified_stat = Constants.CombatStat.MAGIC
			magic.modifier_sign = 1
			var simulation: BattleSimulation = _battle(_stats(200, 10, 20), StoryBattle.enemy(1000), [
				_skill("strength", [strength]), _skill("magic", [magic]), _skill("mixed_damage", [
					_effect(SkillEffectData.Kind.DAMAGE, 1.0),
					_effect(SkillEffectData.Kind.DAMAGE, 1.0, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL),
					_effect(SkillEffectData.Kind.POISON, 1.0, 2),
					_effect(SkillEffectData.Kind.BURN, 1.0, 2, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])])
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
				and hit.state.enemies[0].first_status(SkillEffectData.Kind.POISON).power == 15.0
				and hit.state.enemies[0].first_status(SkillEffectData.Kind.BURN).power == 30.0,
				"The same effective strength and magic drive both immediate hits and the corresponding newly applied periodic damage")
			var waiting: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(waiting.state.enemies[0].health == 945,
				"Enemy attacks do not trigger the existing physical or magical periodic damage")
			var ticked: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(ticked.state.enemies[0].health == 885,
				"A strength-fifteen ordinary hit is followed by the stat-scaled fifteen and thirty HP periodic ticks")
		)

		await tests.it("keeps a self-renewing attack buff for the next attack", func() -> void:
			var buff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.3, 1, SkillEffectData.Target.SELF)
			buff.modified_stat = Constants.CombatStat.STRENGTH
			buff.modifier_sign = 1
			var weakness: SkillEffectData = _effect(SkillEffectData.Kind.WEAKEN, 0.3, 1)
			weakness.modified_stat = Constants.CombatStat.STRENGTH
			var basic: SkillSlotData = _basic()
			basic.skill = _skill("renewing_strike", [_effect(SkillEffectData.Kind.DAMAGE, 1.0), buff, weakness])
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
			var buff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.3, 3, SkillEffectData.Target.SELF)
			buff.modified_stat = Constants.CombatStat.STRENGTH
			buff.modifier_sign = 1
			actor.apply_status(buff, 1)
			actor.apply_status(buff, 2)
			tests.check(is_equal_approx(actor.stat_value(Constants.CombatStat.STRENGTH), 13.0)
				and actor.statuses.size() == 1 and actor.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 3,
				"Repeating a thirty-percent buff keeps one modifier at thirty percent and three charges")
			var physical: SkillEffectData = _effect(SkillEffectData.Kind.DAMAGE, 1.0)
			var magic: SkillEffectData = _effect(SkillEffectData.Kind.DAMAGE, 1.0, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)
			var bleed: SkillEffectData = _effect(SkillEffectData.Kind.POISON, 1.0, 2)
			var burn: SkillEffectData = _effect(SkillEffectData.Kind.BURN, 1.0, 2, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)
			tests.check(BattleBalance.power(physical, actor) == 13.0 and BattleBalance.power(bleed, actor) == 13.0
				and BattleBalance.power(magic, actor) == 1.0 and BattleBalance.power(burn, actor) == 1.0,
				"Strength raises both direct and periodic physical damage without changing either magical damage channel")
			var buffed: BattleCombatantState = actor.snapshot()
			var first_buff: int = actor.first_status(SkillEffectData.Kind.MODIFY_STAT).instance_id
			actor.remove_status(first_buff)
			actor.remove_status(first_buff)
			tests.check(BattleBalance.power(physical, actor) == 10.0 and BattleBalance.power(physical, buffed) == 13.0
				and actor.statuses.is_empty(),
				"Removing the sole buff restores base strength without revealing a hidden stack, changing snapshots or failing on repeated removal")
			actor.apply_snapshot(buffed)
			tests.check(BattleBalance.power(physical, actor) == 13.0,
				"Restoring a combatant snapshot restores its ready-to-use effective damage")
			var debuff: SkillEffectData = buff.duplicate() as SkillEffectData
			debuff.modifier_sign = -1
			actor.clear_statuses()
			tests.check(BattleBalance.power(physical, actor) == 10.0 and BattleBalance.power(physical, buffed) == 13.0,
				"Clearing effects restores base damage without changing the snapshot's effective values")
			actor.apply_status(debuff, 1)
			actor.apply_status(debuff, 2)
			tests.check(BattleBalance.power(physical, actor) == 7.0 and actor.statuses.size() == 1,
				"Repeated strength reduction remains one thirty-percent debuff instead of reaching fifty percent")
			actor.apply_status(buff, 3)
			tests.check(is_equal_approx(actor.stat_value(Constants.CombatStat.STRENGTH), 10.0)
				and actor.statuses.size() == 2,
				"One buff and one debuff coexist independently and their thirty-percent changes cancel")
			var stronger: SkillEffectData = buff.duplicate() as SkillEffectData
			stronger.id = "stronger_source"
			stronger.magnitude = 0.5
			stronger.duration = 1
			actor.apply_status(stronger, 4)
			actor.apply_status(buff, 5)
			tests.check(is_equal_approx(actor.stat_value(Constants.CombatStat.STRENGTH), 12.0)
				and actor.statuses.size() == 2 and actor.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 3,
				"Different sources still use one slot per sign, retaining the stronger buff and longer remaining duration without adding either")
			var armored: BattleCombatantState = StoryBattle.actor(100, 10, 1)
			var erosion: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.2, 2)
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
			var short: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.3, 1, SkillEffectData.Target.SELF)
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
			var panda_buff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.2, 2, SkillEffectData.Target.SELF)
			panda_buff.modified_stat = Constants.CombatStat.STRENGTH
			panda_buff.modifier_sign = 1
			var panda_debuff: SkillEffectData = _effect(SkillEffectData.Kind.WEAKEN, 0.3, 2, SkillEffectData.Target.SELF)
			panda_debuff.modified_stat = Constants.CombatStat.MAGIC
			var enemy_buff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.1, 2)
			enemy_buff.modified_stat = Constants.CombatStat.STRENGTH
			enemy_buff.modifier_sign = 1
			var enemy_debuff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.3, 2)
			enemy_debuff.modified_stat = Constants.CombatStat.STRENGTH
			var simulation: BattleSimulation = _battle(_stats(), StoryBattle.enemy(500, 10), [
				_skill("mixed_statuses", [panda_buff, panda_debuff, enemy_buff, enemy_debuff,
					_effect(SkillEffectData.Kind.POISON, 0.5, 2),
					_effect(SkillEffectData.Kind.POISON, 0.1, 2, SkillEffectData.Target.SELF)]),
				_skill("guard", [_effect(SkillEffectData.Kind.SHIELD, 1.0, 0, SkillEffectData.Target.SELF)])])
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
			tests.check(player_turn.state.player.health == 99 and player_turn.state.enemies[0].health == 472
				and player_turn.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 1
				and player_turn.state.player.modifier_turns(Constants.CombatStat.MAGIC, -1) == 2
				and player_turn.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, 1) == 2
				and player_turn.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, -1) == 2
				and player_turn.state.player.status_turns(SkillEffectData.Kind.POISON) == 1
				and player_turn.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 1,
				"A physical player attack ticks poison and spends strength charges, preserving unused intellect charges")
			var enemy_turn: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(enemy_turn.state.player.health == 99 and enemy_turn.state.enemies[0].health == 472
				and enemy_turn.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 1
				and enemy_turn.state.player.modifier_turns(Constants.CombatStat.MAGIC, -1) == 2
				and enemy_turn.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, 1) == 1
				and enemy_turn.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, -1) == 1
				and enemy_turn.state.player.status_turns(SkillEffectData.Kind.POISON) == 1
				and enemy_turn.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 1,
				"An enemy attack consumes the shield and only enemy stat duration, leaving panda modifiers and all poison unchanged")
			var player_expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(player_expired.state.player.health == 98 and player_expired.state.enemies[0].health == 454
				and player_expired.state.player.stat_value(Constants.CombatStat.STRENGTH) == 10.0
				and player_expired.state.player.stat_value(Constants.CombatStat.MAGIC) == 7.0
				and player_expired.state.player.status_turns(SkillEffectData.Kind.POISON) == 0
				and player_expired.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 0
				and is_equal_approx(player_expired.state.enemies[0].stat_value(Constants.CombatStat.STRENGTH), 8.0),
				"The panda's last boosted hit and both final poison ticks resolve before their own statuses expire; enemy modifiers remain")
			var enemy_expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(enemy_expired.state.player.health == 90
				and enemy_expired.state.enemies[0].stat_value(Constants.CombatStat.STRENGTH) == 10.0
				and enemy_expired.state.enemies[0].statuses.is_empty()
				and applied.state.player.modifier_turns(Constants.CombatStat.STRENGTH, 1) == 2,
				"The enemy's second eight-damage attack uses its modifiers before they expire, without changing earlier snapshots")
		)

		await tests.it("publishes effective stats in detached snapshots", func() -> void:
			var actor: BattleCombatantState = StoryBattle.actor(100, 10, 10)
			var erosion: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.2, 3)
			erosion.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
			actor.apply_status(erosion, 1)
			var view: BattleCombatantState = actor.snapshot()
			var change: BattleStatusEffect = actor.first_status(SkillEffectData.Kind.MODIFY_STAT).snapshot()
			change.power = 0.4
			view.apply_status_snapshot(change)
			tests.check(is_equal_approx(view.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 6.0)
				and is_equal_approx(actor.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 8.0),
				"Replacing a status snapshot updates effective defense only on the receiving combatant")
			change.remaining = 1
			view.apply_status_snapshot(change)
			tests.check(is_equal_approx(view.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE), 6.0)
				and view.modifier_turns(Constants.CombatStat.PHYSICAL_DEFENSE, -1) == 1,
				"A duration-only status update keeps its effective magnitude and changes the displayed duration")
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
			content.magic_scaling = 0.0
			content.actor = StoryBattle.enemy(20)
			var heal: SkillData = _skill("pet_heal", [_effect(SkillEffectData.Kind.HEAL, 0.1, 0, SkillEffectData.Target.ALLY)])
			content.actor.skills = [heal]
			var summon: SkillData = _skill("summon_healer", [_effect(SkillEffectData.Kind.SUMMON, 1.0, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var simulation: BattleSimulation = _battle(_stats(100, 10, 0), StoryBattle.enemy(200, 4), [summon])
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var panda_healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(panda_healed.state.player.health == 100 and panda_healed.state.enemies[0].health == 180
				and panda_healed.state.player.pet.health == 20,
				"The healer restores missing panda HP up to its maximum and adds no pet damage")
			tests.check((panda_healed.events[2] as BattleSimulationResult.SkillUsed).target_slots == [Constants.BATTLE_PLAYER_SLOT],
				"Healing playback identifies the panda rather than the enemy")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var pet_healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(pet_healed.state.player.health == 100 and pet_healed.state.player.pet.health == 18
				and pet_healed.state.enemies[0].health == 170,
				"After intercepting four damage the healer restores two HP from its own 20-HP maximum")
		)

		await tests.it("uses a pet buff for one real attack instead of dealing pet damage", func() -> void:
			var content: PetData = PetData.new()
			content.magic_scaling = 0.0
			content.actor = StoryBattle.enemy(20)
			var buff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.5, 1, SkillEffectData.Target.ALL_ALLIES)
			buff.modified_stat = Constants.CombatStat.STRENGTH
			buff.modifier_sign = 1
			content.actor.skills = [_skill("pet_rally", [buff])]
			var summon: SkillData = _skill("summon_buffer", [_effect(SkillEffectData.Kind.SUMMON, 1.0, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var strike: SkillData = _skill("charged_strike", [_effect(SkillEffectData.Kind.DAMAGE, 1.0)])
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
			content.magic_scaling = 0.0
			content.actor = StoryBattle.enemy(30)
			var weakness: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.3, 1, SkillEffectData.Target.ALL_OPPONENTS)
			weakness.modified_stat = Constants.CombatStat.STRENGTH
			content.actor.skills = [_skill("pet_disarm", [weakness])]
			var summon: SkillData = _skill("summon_disarmer", [_effect(SkillEffectData.Kind.SUMMON, 1.0, 0, SkillEffectData.Target.SELF)])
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
			tests.check(reduced.state.player.health == 100 and reduced.state.player.pet.health == 23
				and reduced.state.enemies[0].modifier_turns(Constants.CombatStat.STRENGTH, -1) == 0,
				"Weakness reduces the intercepted attack from ten to seven damage and is consumed by that attack")
			var full: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(full.state.player.pet.health == 13,
				"A second mistake without a correct answer takes full damage instead of keeping free protection")
		)

		await tests.it("derives pet strength and magic from owner intellect", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(30, 1)
			content.actor.magic = 2
			var summon: SkillData = _skill("summon", [_effect(SkillEffectData.Kind.SUMMON, 1.0, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var owner_magic: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.5, 2, SkillEffectData.Target.SELF)
			owner_magic.modified_stat = Constants.CombatStat.MAGIC
			owner_magic.modifier_sign = 1
			var magic: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.2, 4, SkillEffectData.Target.PET)
			magic.modified_stat = Constants.CombatStat.MAGIC
			magic.modifier_sign = 1
			var stats: CharacterData = _stats(100, 10, 4)
			content.actor.skills = [_skill("pet_spell", [_effect(SkillEffectData.Kind.DAMAGE, 1.0, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])]
			var simulation: BattleSimulation = _battle(stats, StoryBattle.enemy(200), [summon,
				_skill("owner_magic_buff", [owner_magic]), _skill("pet_magic_buff", [magic])], true)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var spawned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(spawned.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 5.0
				and spawned.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 6.0,
				"Four owner magic adds four strength and magic to the pet without using the owner's ten strength")
			tests.check(spawned.state.player.pet.statuses.size() == 2 and spawned.state.player.pet.timed_statuses().is_empty(),
				"Summoning grants two real active buffs without showing them among the pet's visible statuses")
			for status: BattleStatusEffect in spawned.state.player.pet.statuses.values():
				tests.check(status.data.kind == SkillEffectData.Kind.ADD_STAT and status.data.hidden
					and status.remaining == -1 and status.is_active() and status.power == 4.0,
					"Each owner-magic bonus is an independent hidden permanent flat-stat effect")
			var pet_buffed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			tests.check(not magic.hidden and pet_buffed.state.player.pet.timed_statuses().size() == 1,
				"Ordinary buffs remain visible by default alongside hidden owner-magic bonuses")
			var empowered: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			tests.check(empowered.state.player.stat_value(Constants.CombatStat.MAGIC) == 6.0,
				"A magic buff immediately raises owner magic from four to six")
			var boosted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(boosted.state.enemies[0].health == 180 and boosted.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 7.0
				and is_equal_approx(boosted.state.player.pet.stat_value(Constants.CombatStat.MAGIC), 9.6),
				"Refreshing pet scaling rebuilds both effective stats while preserving the pet's own magical modifier")
			var ordinary: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(ordinary.state.enemies[0].health == 167 and ordinary.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 5.0
				and is_equal_approx(ordinary.state.player.pet.stat_value(Constants.CombatStat.MAGIC), 7.2),
				"The next pet attack uses restored owner magic and keeps its still-active personal buff")
			var lasting: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(is_equal_approx(lasting.state.player.pet.stat_value(Constants.CombatStat.MAGIC), 7.2),
				"The pet's four-turn modifier counts only ordinary player attacks, not the intervening skill activations")
			var expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(expired.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 6.0
				and spawned.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 6.0
				and is_equal_approx(boosted.state.player.pet.stat_value(Constants.CombatStat.MAGIC), 9.6)
				and content.actor.strength == 1 and content.actor.magic == 2,
				"Pet modifier expiration restores scaled magic without editing old effective snapshots or shared content")
			for status: BattleStatusEffect in spawned.state.player.pet.statuses.values():
				var refreshed: BattleStatusEffect = boosted.state.player.pet.statuses.get(status.instance_id)
				var restored: BattleStatusEffect = expired.state.player.pet.statuses.get(status.instance_id)
				tests.check(refreshed != null and restored != null and refreshed.power == 6.0 and restored.power == 4.0
					and restored.remaining == -1 and status.power == 4.0,
					"Owner magic changes update the same permanent buff instance without stacking or changing old snapshots")
			var view: BattleCombatantState = spawned.state.player.pet.snapshot()
			for result: BattleSimulationResult in [pet_buffed, empowered, boosted, ordinary, lasting, expired]:
				for event: BattleSimulationResult.Event in result.events:
					if event is BattleSimulationResult.StatusChanged:
						var change: BattleSimulationResult.StatusChanged = event as BattleSimulationResult.StatusChanged
						if change.slot == Constants.BATTLE_PET_SLOT:
							view.apply_status_snapshot(change.status)
				tests.check(is_equal_approx(view.stat_value(Constants.CombatStat.STRENGTH), result.state.player.pet.stat_value(Constants.CombatStat.STRENGTH))
					and is_equal_approx(view.stat_value(Constants.CombatStat.MAGIC), result.state.player.pet.stat_value(Constants.CombatStat.MAGIC)),
					"Pet status events reproduce hidden bonus updates and temporary buff expiration on a detached playback state")
		)

		await tests.it("keeps wounds and statuses when upgrading a living pet", func() -> void:
			var summon: SkillData = StoryBattle.attacking_summon(preload("res://game_data/skill/district/yard_pigeon.tres"))
			var other: SkillData = preload("res://game_data/skill/lava/coal_helper.tres")
			var strength: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.5, 3, SkillEffectData.Target.PET)
			strength.modified_stat = Constants.CombatStat.STRENGTH
			strength.modifier_sign = 1
			var vulnerability: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.2, 3, SkillEffectData.Target.PET)
			vulnerability.modified_stat = Constants.CombatStat.MAGIC_DEFENSE
			var weakness: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.5, -1, SkillEffectData.Target.SELF)
			weakness.modified_stat = Constants.CombatStat.MAGIC
			weakness.modifier_sign = -1
			var simulation: BattleSimulation = _battle(_stats(100, 1, 10), StoryBattle.enemy(1000, 8),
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
			tests.check(second.state.player.pet.form == 1 and second.state.player.pet.data.display_name == "Голубь-спортсмен"
				and second.state.player.pet.health == 7 and second.state.player.pet.data.max_health == 14,
				"The second pigeon form gains one base HP while retaining seven wounds and its original ten-intellect health bonus")
			tests.check(second.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 10.5
				and second.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 7.0
				and second.state.player.pet.modifier_turns(Constants.CombatStat.STRENGTH, 1, false) == 2
				and is_equal_approx(second.state.player.pet.stat_value(Constants.CombatStat.MAGIC_DEFENSE), 0.8)
				and second.state.player.pet.modifier_turns(Constants.CombatStat.MAGIC_DEFENSE, -1, false) == 3,
				"An upgrade uses current owner intellect for offense and preserves the pet's own buff, debuff and remaining durations")
			tests.check(changed.type == Constants.BattleEventType.ACTOR_FORM_CHANGED
				and changed.slot == Constants.BATTLE_PET_SLOT and changed.actor.form == 1
				and changed.actor.health == 7 and changed.actor.data.max_health == 14
				and changed.actor.stat_value(Constants.CombatStat.STRENGTH) == 10.5,
				"Form playback receives the complete upgraded actor, including its wounds, effective stats and statuses")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var third: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(third.state.player.pet.form == 2 and third.state.player.pet.data.display_name == "Чемпион двора"
				and third.state.player.pet.health == 8 and third.state.player.pet.data.max_health == 15
				and third.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 12.0,
				"The next activation reaches the third form without losing wounds or the remaining strength buff")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(simulation.is_skill_ready(1) and simulation.can_use_skill(1) and not simulation.can_use_skill(3),
				"A wounded final-form pet offers its own charged empowerment but cannot be replaced by another summon")
			tests.check(spawned.state.player.pet.form == 0 and spawned.state.player.pet.health == 13
				and second.state.player.pet.form == 1 and second.state.player.pet.health == 7
				and changed.actor.form == 1 and summon.pet.actor.max_health == 3
				and summon.pet.upgrades[0].max_health == 4 and summon.pet.upgrades[1].max_health == 5,
				"Later evolutions leave earlier result/event snapshots and every authored form unchanged")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var defeated: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(defeated.state.player.pet == null and simulation.can_use_skill(1),
				"The final form can die normally and only its defeat makes a new summon available")
			var renewed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(renewed.state.player.pet.form == 0 and renewed.state.player.pet.health == 8
				and renewed.state.player.pet.data.id == summon.pet.actor.id
				and renewed.state.player.pet.timed_statuses().is_empty()
				and (renewed.events[1] as BattleSimulationResult.ActorChanged).type == Constants.BattleEventType.ACTOR_SPAWNED,
				"Resummoning after final-form death starts from the first form with current owner intellect and no old temporary buffs")
		)

		await tests.it("empowers an already final form through another summon", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(3, 2)
			content.upgrades = [StoryBattle.enemy(4, 4), StoryBattle.enemy(5, 10)]
			content.upgrades[1].magic = 20
			content.magic_scaling = 0.0
			var attack: SkillData = _skill("mixed_pet_attack", [_effect(SkillEffectData.Kind.DAMAGE, 1.0),
				_effect(SkillEffectData.Kind.DAMAGE, 1.0, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])
			for form: EnemyData in [content.actor, content.upgrades[0], content.upgrades[1]]:
				form.skills = [attack]
			var summon: SkillData = _skill("summon", [_effect(SkillEffectData.Kind.SUMMON, 1.0, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var simulation: BattleSimulation = _battle(_stats(100, 1, 0), StoryBattle.enemy(1000, 2), [summon])
			for form: int in 3:
				simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
				simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var before: BattleSimulationState = simulation.snapshot()
			tests.check(simulation.can_use_skill(1) and before.player.pet.form == 2 and before.player.pet.health == 3,
				"A charged summon remains usable on a wounded third-form pet")
			var empowered: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(empowered.state.player.pet.form == 2 and empowered.state.player.pet.health == 3
				and empowered.state.player.pet.data.max_health == 5 and empowered.state.charges[1] == 0
				and empowered.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 15.0
				and empowered.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 30.0,
				"The final-form summon spends its charge for +50% strength and intellect without healing or replacing the pet")
			tests.check(empowered.events.size() == 3
				and (empowered.events[0] as BattleSimulationResult.SkillUsed).target_slots == [Constants.BATTLE_PET_SLOT]
				and (empowered.events[1] as BattleSimulationResult.StatusChanged).slot == Constants.BATTLE_PET_SLOT
				and (empowered.events[2] as BattleSimulationResult.StatusChanged).slot == Constants.BATTLE_PET_SLOT
				and empowered.state.player.pet.timed_statuses().size() == 2,
				"Empowerment emits two visible pet status applications, not a spawn, form change or healing event")
			var waiting: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(waiting.state.player.pet.health == 1
				and waiting.state.player.pet.modifier_turns(Constants.CombatStat.STRENGTH, 1, false) == 2
				and waiting.state.player.pet.modifier_turns(Constants.CombatStat.MAGIC, 1, false) == 2,
				"Enemy attacks can still wound the empowered pet and do not spend its two attack turns")
			var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(waiting.state.enemies[0].health - first.state.enemies[0].health == 46
				and first.state.enemies[0].health - second.state.enemies[0].health == 46
				and first.state.player.pet.modifier_turns(Constants.CombatStat.STRENGTH, 1, false) == 1
				and second.state.player.pet.timed_statuses().is_empty()
				and second.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 10.0
				and second.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 20.0,
				"Both following pet attacks use boosted physical and magical damage, then both buffs expire")
			var again: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var renewed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(renewed.state.player.pet.stat_value(Constants.CombatStat.STRENGTH) == 15.0
				and renewed.state.player.pet.stat_value(Constants.CombatStat.MAGIC) == 30.0
				and renewed.state.player.pet.modifier_turns(Constants.CombatStat.STRENGTH, 1, false) == 2
				and renewed.state.player.pet.timed_statuses().size() == 2
				and renewed.state.player.pet.health == 1 and before.player.pet.timed_statuses().is_empty()
				and empowered.state.player.pet.health == 3 and again.state.player.pet.timed_statuses().size() == 2
				and content.upgrades[1].strength == 10 and content.final_form_effects[0].duration == 2,
				"Further charged uses renew the opportunity without exceeding +50%, healing, or mutating earlier snapshots and content")
		)

		await tests.it("lets a summoned pet survive a late-zone hit", func() -> void:
			var pigeon: SkillData = preload("res://game_data/skill/district/yard_pigeon.tres")
			var simulation: BattleSimulation = _battle(_stats(100, 1, 10),
				preload("res://game_data/enemy/district/gopnik.tres"), [pigeon])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var spawned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var arrival: BattleSimulationResult.ActorChanged = spawned.events[1] as BattleSimulationResult.ActorChanged
			tests.check(spawned.state.player.pet.health == 13 and spawned.state.player.pet.data.max_health == 13
				and arrival.actor.health == 13 and arrival.actor.data.max_health == 13,
				"Ten intellect summons a fully healed thirteen-HP pigeon in both simulation and spawn playback")
			tests.check(spawned.state.player.pet.data != pigeon.pet.actor and pigeon.pet.actor.max_health == 3
				and spawned.state.player.pet.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 1.0
				and spawned.state.player.pet.stat_value(Constants.CombatStat.MAGIC_DEFENSE) == 1.0,
				"Summoning copies runtime HP without changing authored content or granting extra defenses")
			var hurt: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(hurt.state.player.pet != null and hurt.state.player.pet.health == 3 and hurt.state.player.health == 100,
				"The pigeon survives the district enemy's ten-damage skill and protects its owner")
			var defeated: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(defeated.state.player.pet == null and defeated.state.player.health == 100
				and spawned.state.player.pet.health == 13 and arrival.actor.health == 13,
				"The next authored heavy hit can still kill the pet without overflow or mutations to earlier spawn snapshots")
			var coal: SkillData = preload("res://game_data/skill/lava/coal_helper.tres")
			var caster: EnemyData = StoryBattle.enemy(50)
			caster.magic = 9
			caster.skills = [_skill("spell", [_effect(SkillEffectData.Kind.DAMAGE, 1.0, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])]
			simulation = _battle(_stats(100, 1, 10), caster, [coal])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			var scorched: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(scorched.state.player.pet != null and scorched.state.player.pet.health == 5
				and scorched.state.player.pet.data.max_health == 13 and scorched.state.player.health == 100,
				"Coal survives the authored lava mage's eight-damage ordinary spell using its unchanged one magic defense")
		)

		await tests.it("heals using the health established at summoning", func() -> void:
			var summon: SkillData = preload("res://game_data/skill/district/yard_pigeon.tres")
			var heal: SkillData = _skill("heal_pet", [_effect(SkillEffectData.Kind.HEAL, 0.2, 0, SkillEffectData.Target.PET)])
			var party_heal: SkillData = _skill("heal_party", [_effect(SkillEffectData.Kind.HEAL, 0.5, 0, SkillEffectData.Target.ALL_ALLIES)])
			var simulation: BattleSimulation = _battle(_stats(100, 1, 10), StoryBattle.enemy(1000, 8), [summon, heal, party_heal])
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(not simulation.can_use_skill(2) and not simulation.can_use_skill(3),
				"A full-health scaled pet does not enable either pet-only or party healing")
			var hurt: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(simulation.can_use_skill(2) and simulation.can_use_skill(3) and not simulation.can_use_skill(1),
				"An injured scaled pet enables healing but never free replacement by another summon")
			var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			var change: BattleSimulationResult.HealthChanged = healed.events[1] as BattleSimulationResult.HealthChanged
			tests.check(healed.state.player.pet.health == 9 and healed.state.player.pet.data.max_health == 13
				and change.slot == Constants.BATTLE_PET_SLOT and change.previous_health == 6 and change.health == 9
				and change.cause == SkillEffectData.Kind.HEAL,
				"Twenty-percent pet healing restores three HP from its summoned maximum of thirteen, including playback")
			var full: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			tests.check(full.state.player.pet.health == 13 and full.state.player.health == 100
				and hurt.state.player.pet.health == 6 and summon.pet.actor.max_health == 3,
				"Party healing caps at the summoned maximum without overwriting earlier injury or shared base HP")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(not simulation.can_use_skill(2) and not simulation.can_use_skill(3),
				"Recharged healing cards remain unavailable once the pet has reached its runtime maximum")
		)

		await tests.it("keeps pet maximum health fixed until resummoning", func() -> void:
			var summon: SkillData = StoryBattle.attacking_summon(preload("res://game_data/skill/district/yard_pigeon.tres"))
			var buff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.5, 1, SkillEffectData.Target.SELF)
			buff.modified_stat = Constants.CombatStat.MAGIC
			buff.modifier_sign = 1
			var debuff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.5, -1, SkillEffectData.Target.SELF)
			debuff.modified_stat = Constants.CombatStat.MAGIC
			debuff.modifier_sign = -1
			var simulation: BattleSimulation = _battle(_stats(100, 1, 10), StoryBattle.enemy(1000, 8),
				[summon, _skill("owner_magic_buff", [buff]), _skill("owner_magic_debuff", [debuff])], true)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			var spawned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(spawned.state.player.pet.health == 18 and spawned.state.player.pet.data.max_health == 18,
				"Summoned health includes the owner's effective fifteen intellect, including a temporary pre-summon buff")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(expired.state.player.stat_value(Constants.CombatStat.MAGIC) == 10.0
				and expired.state.player.pet.health == 11 and expired.state.player.pet.data.max_health == 18,
				"Expiration of the owner's intellect buff neither wounds nor heals the existing pet")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
			var weakened: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(weakened.state.player.stat_value(Constants.CombatStat.MAGIC) == 5.0
				and weakened.state.player.pet.attack_power() == 6
				and weakened.state.player.pet.health == 11 and weakened.state.player.pet.data.max_health == 18,
				"An intellect debuff refreshes offensive pet stats without changing current or maximum HP")
			simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			var defeated: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
			tests.check(defeated.state.player.pet == null and simulation.can_use_skill(1),
				"The pet's defeat enables a fresh summon rather than another living-form upgrade")
			var renewed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(renewed.state.player.pet.health == 8 and renewed.state.player.pet.data.max_health == 8
				and renewed.state.player.pet.data != spawned.state.player.pet.data
				and spawned.state.player.pet.health == 18 and spawned.state.player.pet.data.max_health == 18
				and summon.pet.actor.max_health == 3,
				"A new summon uses current reduced intellect and its own runtime stats without accumulating HP or editing old snapshots")
		)

		await tests.it("supports a summon without an intellect bonus", func() -> void:
			var content: PetData = PetData.new()
			content.actor = StoryBattle.enemy(30, 1)
			content.magic_scaling = 0.75
			var summon: SkillData = _skill("summon", [_effect(SkillEffectData.Kind.SUMMON, 1.0, 0, SkillEffectData.Target.SELF)])
			summon.pet = content
			var owner_magic: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.5, 2, SkillEffectData.Target.SELF)
			owner_magic.modified_stat = Constants.CombatStat.MAGIC
			owner_magic.modifier_sign = 1
			var stats: CharacterData = _stats(100, 10, 1)
			var simulation: BattleSimulation = _battle(stats, StoryBattle.enemy(200), [summon, _skill("owner_magic_buff", [owner_magic])], true)
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			var spawned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
			tests.check(spawned.state.player.pet.statuses.is_empty() and spawned.state.player.pet.attack_power() == 1
				and spawned.state.player.pet.health == 30 and spawned.state.player.pet.data.max_health == 30,
				"An owner-magic bonus rounded down to zero does not create an inactive or negative-power permanent buff")
			simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
			var boosted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(boosted.state.player.pet.statuses.size() == 2 and boosted.state.player.pet.attack_power() == 2,
				"A temporary owner magic buff creates pet bonuses when scaled magic reaches one whole point")
			tests.check(boosted.state.player.pet.health == 30 and boosted.state.player.pet.data.max_health == 30,
				"Fractional scaling is floored at summoning and later crossing a whole point never grants free health")
			var restored: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
			tests.check(restored.state.player.pet.statuses.is_empty() and restored.state.player.pet.attack_power() == 1
				and boosted.state.player.pet.statuses.size() == 2,
				"Returning to a zero owner-magic bonus removes both effects without altering earlier snapshots")
			var removed: int = 0
			for event: BattleSimulationResult.Event in restored.events:
				if event is BattleSimulationResult.StatusChanged:
					var change: BattleSimulationResult.StatusChanged = event as BattleSimulationResult.StatusChanged
					if change.slot == Constants.BATTLE_PET_SLOT and change.type == Constants.BattleEventType.STATUS_REMOVED:
						removed += 1
			tests.check(removed == 2, "Zeroing the owner-magic bonus reports both hidden effect removals for playback")
		)

		await tests.it("preserves permanent and hidden modifiers", func() -> void:
			var permanent: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.2, -1, SkillEffectData.Target.SELF)
			permanent.modified_stat = Constants.CombatStat.MAGIC
			permanent.modifier_sign = 1
			var hidden: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 0.3, 1, SkillEffectData.Target.SELF)
			hidden.modified_stat = Constants.CombatStat.STRENGTH
			hidden.modifier_sign = 1
			hidden.hidden = true
			var temporary: SkillEffectData = permanent.duplicate() as SkillEffectData
			temporary.magnitude = 0.4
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
				and renewed.state.player.timed_statuses()[0].power == 0.4,
				"A stronger timed application shares the same slot and keeps the permanent duration rather than stacking or turning it finite")
		)

	)
	await tests.finish()


func _battle(stats: CharacterData, enemy: EnemyData, skills: Array[SkillData], magical_basic: bool = false) -> BattleSimulation:
	var slots: Array[SkillSlotData] = [_basic()]
	if magical_basic:
		slots[0].skill = _skill("spell", [_effect(SkillEffectData.Kind.DAMAGE, 1.0, 0, SkillEffectData.Target.OPPONENT, SkillEffectData.DamageType.MAGICAL)])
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


func _effect(kind: SkillEffectData.Kind, magnitude: float, duration: int = 0,
		target: SkillEffectData.Target = SkillEffectData.Target.OPPONENT,
		damage_type: SkillEffectData.DamageType = SkillEffectData.DamageType.PHYSICAL) -> SkillEffectData:
	var effect: SkillEffectData = SkillEffectData.new()
	effect.id = "fixture_effect"
	effect.display_name = "Fixture effect"
	effect.kind = kind
	effect.magnitude = magnitude
	effect.duration = duration
	effect.target = target
	effect.damage_type = damage_type
	return effect
