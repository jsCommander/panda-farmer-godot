extends Node

# --- State ---

var _checks: int = 0
var _failures: int = 0

# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile to protect real saves.")
		get_tree().quit(1)
		return
	_run.call_deferred()

# --- Private ---

func _run() -> void:
	_test_stat_modifiers()
	_test_targeting()
	_test_pet()
	_test_session()
	_test_pet_health()
	_test_pet_ailments()
	_test_boss_pet_targeting()
	_test_phase_persistence()
	_test_profile()
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Build effects: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _actor(attack: int = 4, defense: int = 0, magic: int = 3, summoning: int = 2) -> BattleCombatantState:
	var data: CombatantData = BattlePlayerAdapter.create(DR.player_template)
	data.max_health = 100
	data.attack = attack
	data.defense = defense
	data.magic = magic
	data.summoning = summoning
	var actor: BattleCombatantState = BattleCombatantState.new()
	var pool: Array[int] = [100]
	actor.configure(data, pool, 0, 20)
	return actor


func _effect(kind: SkillEffectData.Kind, amount: int = 1, duration: int = 2) -> SkillEffectData:
	var effect: SkillEffectData = SkillEffectData.new()
	effect.id = "fixture"
	effect.display_name = "Fixture"
	effect.kind = kind
	effect.power = amount
	effect.duration = duration
	return effect


func _skill(effects: Array[SkillEffectData]) -> SkillData:
	var skill: SkillData = SkillData.new()
	skill.effects = effects
	return skill


func _test_stat_modifiers() -> void:
	var caster: BattleCombatantState = _actor()
	var target: BattleCombatantState = _actor(7, 4)
	var opponents: Array[BattleCombatantState] = [target]
	var weaken: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 2, 3)
	weaken.modified_stat = Constants.CombatStat.STRENGTH
	var shred: SkillEffectData = weaken.duplicate()
	shred.modified_stat = Constants.CombatStat.DEFENSE
	SkillEffectResolver.apply(_skill([weaken, shred]), caster, opponents, 0, 1)
	_check(target.attack_power() == 5 and target.stat_value(Constants.CombatStat.DEFENSE) == 2,
		"One generic modifier handles independent strength and defense reductions")
	_check(target.statuses.size() == 2 and weaken.power == 2 and shred.power == 2,
		"Runtime statuses have separate keys and never mutate shared effect content")
	var hit: SkillEffectData = _effect(SkillEffectData.Kind.DAMAGE, 5, 0)
	var result: SkillEffectResult = SkillEffectResolver.apply(_skill([hit]), caster, opponents, 0, 1)
	_check(result.damage == [3], "Reduced defense participates in normal damage resolution")
	var before: Dictionary[int, BattleStatusEffect] = target.snapshot_statuses()
	SkillEffectResolver.tick_modifiers(target, before, 1)
	_check(target.first_status(SkillEffectData.Kind.MODIFY_STAT).remaining == 3, "New modifiers do not lose a turn on application")
	SkillEffectResolver.tick_modifiers(target, before, 2)
	_check(target.first_status(SkillEffectData.Kind.MODIFY_STAT).remaining == 2, "Modifiers expire on answers, not card clicks")
	var positive: SkillEffectData = weaken.duplicate()
	positive.modifier_sign = 1
	positive.power = 3
	target.apply_status(positive, 2)
	_check(target.attack_power() == 8, "A buff and debuff of the same stat can coexist")
	var spell: SkillEffectData = _effect(SkillEffectData.Kind.DAMAGE, 1, 0)
	spell.scaling_stat = Constants.CombatStat.MAGIC
	spell.scaling = 2.0
	_check(SkillEffectResolver.power(spell, caster) == 7, "Magic scaling reads only magic")
	caster.data.summoning = 100
	_check(SkillEffectResolver.power(spell, caster) == 7, "Summoning never strengthens an ordinary magic projectile")
	var venom: SkillEffectData = _effect(SkillEffectData.Kind.POISON)
	venom.scaling_stat = Constants.CombatStat.MAGIC
	venom.scaling = 1.0
	SkillEffectResolver.apply(_skill([venom]), caster, opponents, 0, 2)
	caster.data.magic = 20
	_check(target.status_power(SkillEffectData.Kind.POISON) == 4 and venom.power == 1,
		"Periodic damage snapshots application power without modifying its Resource")


func _test_targeting() -> void:
	var caster: BattleCombatantState = _actor()
	var opponents: Array[BattleCombatantState] = [_actor(), _actor(), _actor()]
	opponents[0].health = 1
	opponents[1].health = 30
	opponents[2].health = 10
	var hit: SkillEffectData = _effect(SkillEffectData.Kind.DAMAGE, 2, 0)
	var poison: SkillEffectData = _effect(SkillEffectData.Kind.POISON)
	poison.requires_wound = true
	var skill: SkillData = _skill([hit, poison])
	skill.ordinary_attack = true
	var result: SkillEffectResult = SkillEffectResolver.apply(skill, caster, opponents, 2, 1)
	_check(result.damage == [1, 0, 0] and opponents[1].status_turns(SkillEffectData.Kind.POISON) == 0,
		"Ordinary strike always hits the first living target; its debuff never jumps after a kill")
	skill.target_rule = Constants.TargetRule.HIGHEST_HEALTH
	_check(SkillEffectResolver.select_target(skill, opponents) == 1, "Heavy skill selects highest current HP")
	skill.target_rule = Constants.TargetRule.LOWEST_HEALTH
	_check(SkillEffectResolver.select_target(skill, opponents) == 2, "Finisher selects lowest current HP")
	skill.target_rule = Constants.TargetRule.UNAFFLICTED
	opponents[1].apply_status(poison, 1)
	_check(SkillEffectResolver.select_target(skill, opponents) == 2, "Infection prefers an uninfected target")
	poison.requires_wound = false
	opponents[2].apply_status(poison, 1)
	_check(SkillEffectResolver.select_target(skill, opponents) == 1, "Infection selects healthiest when everyone is infected")
	hit.target = SkillEffectData.Target.ALL_OPPONENTS
	result = SkillEffectResolver.apply(_skill([hit]), caster, opponents, 1, 2)
	_check(result.damage == [0, 2, 2], "An area effect hits each living combatant once")


func _pet_data() -> PetData:
	var data: PetData = PetData.new()
	data.id = "fixture_pet"
	data.display_name = "Fixture pet"
	for index: int in 3:
		var form: CombatantData = _actor(index + 1).data
		form.id = "fixture_pet_%d" % index
		form.max_health = index + 3
		form.texture = preload("res://assets/battle/icons/skills/renewal.png")
		data.forms.append(form)
	return data


func _test_pet() -> void:
	var owner: BattleCombatantState = _actor()
	var opponents: Array[BattleCombatantState] = [_actor()]
	var summon: SkillEffectData = _effect(SkillEffectData.Kind.SUMMON)
	summon.target = SkillEffectData.Target.SELF
	summon.pet = _pet_data()
	var skill: SkillData = _skill([summon])
	SkillEffectResolver.apply(skill, owner, opponents, 0, 1)
	var pet: BattlePetState = owner.pet
	_check(pet != null and pet.form == 0 and pet.actor.attack_power() == 3, "First cast creates exactly one first-form pet")
	_check(pet.actor.health == 3, "The first form starts with its small independent HP pool")
	var buff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 2, 3)
	buff.target = SkillEffectData.Target.PET
	buff.modified_stat = Constants.CombatStat.STRENGTH
	buff.modifier_sign = 1
	buff.scaling_stat = Constants.CombatStat.SUMMONING
	buff.scaling = 1.0
	SkillEffectResolver.apply(_skill([buff]), owner, opponents, 0, 1)
	_check(pet.form == 0 and pet.actor.attack_power() == 7, "Ultimate buff works on form one without evolving it")
	pet.actor.health = 1
	SkillEffectResolver.apply(skill, owner, opponents, 0, 1)
	_check(owner.pet == pet and pet.form == 1 and pet.actor.attack_power() == 8, "Second cast evolves the same pet and preserves its buff")
	_check(pet.actor.health == 4 and pet.actor.data.max_health == 4, "Evolution fully restores the next form's health")
	pet.actor.health = 1
	SkillEffectResolver.apply(skill, owner, opponents, 0, 1)
	_check(pet.form == 2 and pet.actor.health == 5, "Third form also restores health to its own maximum")
	pet.actor.health = 1
	SkillEffectResolver.apply(skill, owner, opponents, 0, 1)
	_check(owner.pet == pet and pet.form == 2 and pet.actor.health == 5 and pet.actor.attack_power() == 9,
		"Later casts only heal the same final-form pet, without permanent stat growth")
	for turn: int in range(2, 5):
		pet.finish_answer(turn, pet.actor.snapshot_statuses())
	_check(pet.actor.attack_power() == 5, "Temporary ultimate expires without leaving any extra growth")
	_check(summon.pet.forms[2].attack == 3 and summon.pet.forms[2].max_health == 5 and buff.power == 2,
		"Pet damage, healing and buffs do not mutate shared Resources")


func _test_session() -> void:
	var config: BattleData = DR.campaign.zones[0].levels[0].create_encounter()
	config.waves = null
	config.replenish_enemies = false
	config.hit_damage = 1
	config.enemies = []
	for index: int in 6:
		config.enemies.append(_actor().data)
	var summon: SkillEffectData = _effect(SkillEffectData.Kind.SUMMON)
	summon.target = SkillEffectData.Target.SELF
	summon.pet = _pet_data()
	var attack: SkillData = _skill([summon])
	attack.slot = DR.player_template.skill_slots[0]
	var buff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 2, 3)
	buff.target = SkillEffectData.Target.PET
	buff.modified_stat = Constants.CombatStat.STRENGTH
	buff.modifier_sign = 1
	var ultimate: SkillData = _skill([buff])
	ultimate.slot = DR.player_template.skill_slots[2]
	var loadout: Array[SkillData] = [attack, StateFixture.default_skills()[1], ultimate]
	var session: BattleSession = BattleSession.new()
	session.start(config, 1, 42, loadout, DR.player_template.skill_slots)
	session.charges[2] = session.slot_rules[2].threshold
	_check(session.use_skill(2) == null and session.is_skill_ready(2), "Pet ultimate cannot spend its stored charge without a pet")
	session.charges[0] = session.slot_rules[0].threshold
	session.use_skill(0)
	session.finish_turn()
	_check(session.pet != null and session.pet.form == 0, "Manual summon goes through the normal skill pipeline")
	var turn: BattleTurn = session.answer(session.options.find(session.entry))
	_check(turn.pet_target_slot == 0 and turn.pet_damage > 0 and turn.hit_damage == 1,
		"One correct answer causes ordinary attack then one pet attack on the front living enemy")
	session.finish_turn()
	turn = session.answer((session.options.find(session.entry) + 1) % session.options.size())
	_check(turn.pet_damage == 0 and turn.hit_damage == 0, "A mistake causes neither ordinary nor pet damage")
	_check(turn.counter_targets_pet and turn.pet_damage_taken == 3 and turn.player_damage == 0
		and session.pet == null, "A lethal enemy attack kills the pet instead of damaging the panda")
	session.finish_turn()
	session.start(config, 2, 42, loadout, DR.player_template.skill_slots)
	_check(session.pet == null, "Restart clears pet health, form and ultimate buffs")


func _test_profile() -> void:
	var profile: StateFixture = StateFixture.new()
	profile.restore({"version": 6, "player": {"basic_attack_id": "not_a_skill"}, "campaign": {}}, DR.campaign, DR.skills, DR.items)
	_check(profile.player.basic_attack_id == "basic_attack", "Invalid saved ordinary attack safely falls back")
	profile.restore({"version": 6, "player": {"basic_attack_id": "meteor"}, "campaign": {}}, DR.campaign, DR.skills, DR.items)
	_check(profile.player.basic_attack_id == "basic_attack", "A charged skill cannot be restored as an ordinary attack")
	_check(profile.serialize().player.basic_attack_id == "basic_attack" and profile.player.skill_slots.size() == 3,
		"Ordinary attack saves independently without introducing a fourth charged slot")


func _pet_session(enemy_skills: Array[SkillData], enemy_attack: int = 1) -> BattleSession:
	var config: BattleData = DR.campaign.zones[0].levels[0].create_encounter()
	config.player = _actor(1, 0, 1, 2).data
	config.waves = null
	config.replenish_enemies = false
	config.hit_damage = 1
	config.mistake_damage = 1
	config.enemies = [_actor(enemy_attack, 0).data]
	config.enemies[0].skills = enemy_skills
	var session: BattleSession = BattleSession.new()
	var loadout: Array[SkillData] = [DR.skills["basic_summon"], DR.skills["heal"], DR.skills["basic_pet_power"]]
	session.start(config, 1, 42, loadout, DR.player_template.skill_slots)
	session.charges[0] = 4
	session.use_skill(0)
	session.finish_turn()
	return session


func _test_pet_health() -> void:
	var session: BattleSession = _pet_session([DR.skills["basic_attack"]])
	var pet: BattlePetState = session.pet
	var panda_health: int = session.player_health
	session.shield = 5
	var reflect: SkillEffectData = _effect(SkillEffectData.Kind.REFLECT, 2, 3)
	session._player.apply_status(reflect, 0)
	for remaining: int in [2, 1, 0]:
		var turn: BattleTurn = session.answer((session.options.find(session.entry) + 1) % session.options.size())
		_check(turn.counter_targets_pet and turn.pet_damage_taken == 1 and turn.counter_pet_health == remaining
			and turn.pet_health == remaining and session.player_health == panda_health and turn.player_damage == 0,
			"Enemy attacks use the pet's independent HP until its lethal hit, without overflow")
		_check(session.shield == 5 and session.reflect_charges == 3 and turn.reflected_damage == 0,
			"The panda's personal shield and reflection are not spent by hits on the pet")
		session.finish_turn()
	_check(session.pet == null and pet.actor.health == 0 and session.state == Constants.BattleState.AWAITING_ANSWER,
		"Pet death removes it without ending the battle or resurrecting it automatically")
	session.charges[2] = 5
	_check(session.use_skill(2) == null and session.is_skill_ready(2), "A dead pet cannot receive the ultimate or consume its stored charge")
	var turn: BattleTurn = session.answer(session.options.find(session.entry))
	_check(turn.pet_target_slot == -1 and turn.pet_damage == 0, "A dead pet never attacks on later correct answers")
	session.finish_turn()
	turn = session.answer((session.options.find(session.entry) + 1) % session.options.size())
	_check(not turn.counter_targets_pet and turn.absorbed_damage == 1 and session.shield == 4
		and turn.reflected_damage == 2, "After pet death the next attack returns to the panda and its normal defenses")
	session.finish_turn()
	session.charges[0] = 4
	session.use_skill(0)
	session.finish_turn()
	_check(session.pet != pet and session.pet.form == 0 and session.pet.actor.health == 3
		and session.pet.actor.statuses.is_empty(), "A later summon creates a fresh first form, with full HP and no inherited buffs")
	var freeze: SkillEffectData = _effect(SkillEffectData.Kind.FREEZE, 0, 1)
	session._player.apply_status(freeze, session.turns)
	turn = session.answer((session.options.find(session.entry) + 1) % session.options.size())
	_check(turn.counter_targets_pet and turn.counter_frozen and session.pet.actor.health == 3 and session.freeze_charges == 0,
		"Freeze still cancels an enemy attack when the pet is its intended victim")
	session.finish_turn()
	for form: int in [1, 2]:
		session.pet.actor.health = 1
		session.charges[0] = 4
		var evolution: BattleTurn = session.use_skill(0)
		_check(evolution != null and session.pet.form == form and session.pet.actor.health == form + 3,
			"Even a nearly dead pet evolves and fully heals through the normal skill pipeline")
		session.finish_turn()
	session.charges[0] = 4
	_check(session.use_skill(0) == null and session.is_skill_ready(0), "A final-form pet at full HP cannot waste the summon/heal charge")
	var attack: int = session.pet.actor.attack_power()
	for cast: int in 10:
		session.pet.actor.health = 1
		session.charges[0] = 4
		var healing: BattleTurn = session.use_skill(0)
		_check(healing != null and healing.skills[0].pet_healing == 4 and session.pet.actor.health == 5
			and session.pet.form == 2 and session.pet.actor.attack_power() == attack,
			"Repeated final-form casts only heal, never accumulate stats or extra forms")
		session.finish_turn()
	var lethal: BattleSession = _pet_session([DR.skills["basic_attack"]], 100)
	turn = lethal.answer((lethal.options.find(lethal.entry) + 1) % lethal.options.size())
	_check(turn.pet_damage_taken == 3 and turn.player_damage == 0 and lethal.player_health == 100 and lethal.pet == null,
		"A huge lethal pet hit cannot spill its excess damage onto the panda")
	lethal.finish_turn()
	turn = lethal.answer((lethal.options.find(lethal.entry) + 1) % lethal.options.size())
	lethal.finish_turn()
	_check(turn.player_damage == 100 and lethal.state == Constants.BattleState.DEFEAT,
		"Without a pet the same enemy still deals normal lethal damage and defeat works")


func _test_pet_ailments() -> void:
	for kind: SkillEffectData.Kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN]:
		var hit: SkillEffectData = _effect(SkillEffectData.Kind.DAMAGE, 1, 0)
		var ailment: SkillEffectData = _effect(kind, 1, 3)
		ailment.requires_wound = true
		var session: BattleSession = _pet_session([_skill([hit, ailment])])
		var pet: BattlePetState = session.pet
		var turn: BattleTurn = session.answer((session.options.find(session.entry) + 1) % session.options.size())
		_check(pet.actor.health == 2 and pet.actor.status_turns(kind) == 3
			and session.player_poison_turns == 0 and session.player_burn_turns == 0
			and turn.pet_burn_damage == 0 and turn.pet_poison_damage == 0 and turn.applied_player_effects.is_empty(),
			"An enemy's attached ailment stays on the pet and waits until the next answer to tick")
		session.finish_turn()
		turn = session.answer(session.options.find(session.entry))
		_check(pet.actor.health == 1 and turn.pet_burn_damage + turn.pet_poison_damage == 1
			and pet.actor.status_turns(kind) == 2 and session.player_health == 100,
			"Pet ailments tick exactly once per answer, independently of panda health")
		session.finish_turn()
		turn = session.answer(session.options.find(session.entry))
		_check(session.pet == null and pet.actor.health == 0 and turn.pet_health == 0 and session.player_health == 100,
			"A lethal periodic ailment removes the pet, never transfers to the panda")
		session.finish_turn()
	var hit: SkillEffectData = _effect(SkillEffectData.Kind.DAMAGE, 100, 0)
	var poison: SkillEffectData = _effect(SkillEffectData.Kind.POISON, 1, 3)
	poison.requires_wound = true
	var session: BattleSession = _pet_session([_skill([hit, poison])])
	session.answer((session.options.find(session.entry) + 1) % session.options.size())
	_check(session.pet == null and session.player_poison_turns == 0 and session.player_health == 100,
		"A killing hit's attached debuff cannot jump from the dead pet to the panda")


func _test_boss_pet_targeting() -> void:
	for zone: ZoneData in DR.campaign.zones:
		var config: BattleData = zone.levels[6].create_encounter()
		var session: BattleSession = BattleSession.new()
		session.start(config, 1, 42)
		session.finish_boss_entry()
		for phase: int in config.boss_phases.size():
			SkillEffectResolver.apply(DR.skills["basic_summon"], session._player, session._enemies, 0, session.turns)
			var panda_health: int = session.player_health
			var turn: BattleTurn = session.answer((session.options.find(session.entry) + 1) % session.options.size())
			_check(turn.counter_slot == Constants.BOSS_SLOT and turn.counter_targets_pet and turn.player_damage == 0
				and session.player_health == panda_health and session.player_poison_turns == 0 and session.player_burn_turns == 0,
				"Every boss form prioritizes the pet, including its damage and ailments: %s/%d" % [zone.id, phase + 1])
			session.finish_turn()
			if phase < config.boss_phases.size() - 1:
				session.enemy_health.fill(0)
				session.state = Constants.BattleState.RESOLVING
				session.finish_turn()
				session.advance_boss_phase()
				session.finish_boss_entry()


func _test_phase_persistence() -> void:
	for boss: bool in [false, true]:
		var config: BattleData = DR.campaign.zones[0].levels[6 if boss else 0].create_encounter()
		var session: BattleSession = BattleSession.new()
		var loadout: Array[SkillData] = [DR.skills["basic_summon"], DR.skills["heal"], DR.skills["basic_pet_power"]]
		session.start(config, 1, 42, loadout, DR.player_template.skill_slots)
		if boss:
			session.finish_boss_entry()
		for cast_index: int in 3:
			session.charges[0] = 4
			session.use_skill(0)
			session.finish_turn()
		session.charges[2] = 5
		session.use_skill(2)
		session.finish_turn()
		var pet: BattlePetState = session.pet
		var power: int = pet.actor.attack_power()
		pet.actor.health = 2
		session.enemy_health.fill(0)
		session.state = Constants.BattleState.RESOLVING
		session.finish_turn()
		if boss:
			session.advance_boss_phase()
			session.finish_boss_entry()
		_check(session.pet == pet and pet.form == 2 and pet.actor.health == 2 and pet.actor.attack_power() == power,
			"A new wave or boss phase preserves pet form, current HP and unspent buff duration, without free healing")
		_check(session.skill_targets(0).is_empty() and session.skill_targets(2).is_empty(),
			"Summons and pet buffs cannot falsely highlight enemy targets")
		session.skills[0] = DR.skills["heavy_root"]
		var targets: Array[int] = session.skill_targets(0)
		var chosen: int = targets[0]
		_check(targets.size() == 1 and session.enemy_health[chosen] == session.enemy_health.max(),
			"The pre-cast heavy-hit highlight matches its highest-health resolver target")
		session.skills[0] = DR.skills["root_wave"]
		_check(session.skill_targets(0).size() == session.alive_count(), "An area preview highlights every living actor once")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
