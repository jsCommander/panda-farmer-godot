extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	if OS.get_cmdline_user_args().has("--failure-paths"):
		_check_missing_combat_data()
		await story.finish()
		return
	_check_command_sequence()
	_check_skill_availability()
	_check_ready_combo_charge()
	_check_automatic_targets()
	_check_poison_ticks_on_skill_turns()
	_check_independent_poison_instances()
	_check_shield_freeze_and_reflection()
	_check_healing_and_modifiers()
	_check_burning_and_enemy_skill_sequence()
	_check_pet_actions()
	_check_pet_statuses_and_snapshots()
	_check_wave_transition()
	_check_forms_and_summons()
	_check_terminal_turns()
	_check_status_and_reflection_outcomes()
	_check_minimal_combat_data()
	await story.finish()


func _check_command_sequence() -> void:
	var attack: SkillSlotData = _slot(_skill("strike", [_effect(SkillEffectData.Kind.DAMAGE, 6)]),
		Constants.SkillTrigger.CORRECT_CHARGE, 2)
	var combo: SkillSlotData = _slot(_skill("combo", [_effect(SkillEffectData.Kind.DAMAGE, 4)]),
		Constants.SkillTrigger.COMBO_CHARGE, 3)
	var support: SkillSlotData = _slot(_skill("guard", [_effect(SkillEffectData.Kind.SHIELD, 5, 0, SkillEffectData.Target.SELF)]),
		Constants.SkillTrigger.MISTAKE_CHARGE, 1, Constants.SkillKind.SUPPORT)
	var simulation: BattleSimulation = _start([StoryBattle.enemy(30, 4)], [attack, combo, support], 20, 3, 1)
	if simulation == null:
		return
	var opening: BattleSimulationResult = simulation.opening_result()
	story.check(opening.state.turn_number == 0 and opening.state.enemies[0].health == 30
		and _types(opening) == [Constants.BattleEventType.WAVE_STARTED, Constants.BattleEventType.ACTOR_SPAWNED],
		"The opening result contains initial actors and no executed combat turn")
	var first: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	_report("PLAYER_ATTACK", first)
	story.check(first.state.turn_number == 1 and first.state.enemies[0].health == 27
		and first.state.combo == 1 and first.state.successful_turns == 1 and first.state.charges == [0, 1, 1, 0],
		"A player attack resolves damage, successful turns, combo and charges without a question or presenter")
	story.check(get_tree().get_nodes_in_group("level").is_empty(), "Command-only tests never instantiate a map or battle level")
	story.check(_types(first) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.HEALTH_CHANGED],
		"An ordinary hit returns only skill-used and health-changed events")
	var used: BattleSimulationResult.SkillUsed = first.events[0] as BattleSimulationResult.SkillUsed
	var health: BattleSimulationResult.HealthChanged = first.events[1] as BattleSimulationResult.HealthChanged
	story.check(used.source_slot == Constants.BATTLE_PLAYER_SLOT and used.skill.id == "basic_attack"
		and used.target_slots == [0] and health.slot == 0 and health.previous_health == 30 and health.health == 27,
		"Playback receives the chosen skill, concrete target and already calculated HP values")
	var second: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(opening.state.enemies[0].health == 30 and opening.state.turn_number == 0,
		"Later turns do not mutate the opening result used for arrival playback")
	_report("PLAYER_ATTACK", second)
	story.check(second.state.enemies[0].health == 24 and second.state.combo == 2
		and second.state.charges == [0, 2, 2, 0] and simulation.is_skill_ready(1),
		"A second successful turn makes the charged attack available")
	var counter: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	_report("ENEMY_ATTACK", counter)
	story.check(counter.state.player.health == 17 and counter.state.combo == 0
		and counter.state.successful_turns == 2 and counter.state.charges == [0, 2, 0, 1],
		"An enemy turn applies defense, resets the unfinished combo charge and charges support")
	var skill: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	_report("PLAYER_SKILL(1)", skill)
	story.check(skill.state.turn_number == 4 and skill.state.enemies[0].health == 18
		and skill.state.combo == 0 and skill.state.successful_turns == 2 and skill.state.charges == [0, 0, 0, 1],
		"A skill consumes its charge and executes one complete turn without adding a successful basic attack")
	story.check(_types(skill) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.HEALTH_CHANGED]
		and (skill.events[0] as BattleSimulationResult.SkillUsed).skill == attack.skill,
		"A skill turn reports exactly the assigned skill and its calculated consequences, without a usage counter")
	story.check(first.state.enemies[0].health == 27 and health.health == 27 and first.state.charges == [0, 1, 1, 0],
		"Later commands never change an earlier result or its playback events")
	first.state.enemies[0].health = 0
	first.state.charges[1] = 99
	used.target_slots.clear()
	var detached: BattleSimulationState = simulation.snapshot()
	detached.player.health = 0
	story.check(simulation.snapshot().enemies[0].health == 18 and simulation.snapshot().player.health == 17
		and simulation.snapshot().charges == [0, 0, 0, 1],
		"Editing returned runtime snapshots and event collections cannot mutate the simulation")
	story.check(attack.threshold == 2 and attack.skill.effects[0].power == 6,
		"Execution leaves the supplied content Resources unchanged")


func _check_skill_availability() -> void:
	var attack: SkillSlotData = _slot(_skill("unready", [_effect(SkillEffectData.Kind.DAMAGE, 4)]))
	var simulation: BattleSimulation = _start([StoryBattle.enemy(20, 3)], [attack])
	if simulation == null:
		return
	story.check(not simulation.is_skill_ready(1) and not simulation.can_use_skill(1),
		"An uncharged skill is unavailable before the caller offers the action")
	story.check(not simulation.can_use_skill(0) and not simulation.can_use_skill(-1) and not simulation.can_use_skill(20),
		"Only assigned charged skill slots can be offered as skill actions")
	story.check(simulation.snapshot().turn_number == 0 and simulation.snapshot().charges == [0, 0],
		"Reading available actions does not execute a turn")
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(simulation.can_use_skill(1), "The caller can offer a skill as soon as its charge completes")
	var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	story.check(result.state.turn_number == 2 and result.state.enemies[0].health == 14
		and not simulation.can_use_skill(1), "An offered action executes and returns its consequences directly")


func _check_automatic_targets() -> void:
	var skill: SkillData = _skill("weakest", [_effect(SkillEffectData.Kind.DAMAGE, 4)])
	skill.target_rule = Constants.TargetRule.LOWEST_HEALTH
	var simulation: BattleSimulation = _start([StoryBattle.enemy(12), StoryBattle.enemy(8)], [_slot(skill)])
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	var used: BattleSimulationResult.SkillUsed = result.events[0] as BattleSimulationResult.SkillUsed
	story.check(result.state.enemies[0].health == 10 and result.state.enemies[1].health == 4 and used.target_slots == [1],
		"A skill automatically chooses the lowest-health enemy without a target argument")
	var area: SkillData = _skill("area", [_effect(SkillEffectData.Kind.DAMAGE, 3, 0, SkillEffectData.Target.ALL_OPPONENTS)])
	simulation = _start([StoryBattle.enemy(12), StoryBattle.enemy(8)], [_slot(area)])
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	result = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	used = result.events[0] as BattleSimulationResult.SkillUsed
	story.check(result.state.enemies[0].health == 7 and result.state.enemies[1].health == 5
		and used.target_slots == [0, 1] and result.events.size() == 3,
		"An area skill returns one skill event and two explicit health changes")
	var shielded: EnemyData = StoryBattle.enemy(8)
	shielded.skills = [_skill("enemy_shield", [_effect(SkillEffectData.Kind.SHIELD, 5, 0, SkillEffectData.Target.SELF)])]
	simulation = _start([shielded, shielded], [_slot(area)])
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	# The first actor shields itself, then the ordinary attack consumes part of it.
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	result = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	used = result.events[0] as BattleSimulationResult.SkillUsed
	story.check(used.target_slots == [0, 1] and result.state.enemies[0].health == 8 and result.state.enemies[1].health == 5,
		"Area playback includes a shielded recipient as well as the unshielded recipient")


func _check_ready_combo_charge() -> void:
	var combo: SkillSlotData = _slot(_skill("ready_combo", [_effect(SkillEffectData.Kind.DAMAGE, 4)]),
		Constants.SkillTrigger.COMBO_CHARGE, 2)
	var simulation: BattleSimulation = _start([StoryBattle.enemy(30)], [combo])
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	var capped: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(capped.state.charges == [0, 2] and capped.state.combo == 3,
		"A ready card's charge is capped even when the success combo continues growing")
	var failure: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(failure.state.combo == 0 and failure.state.successful_turns == 3 and failure.state.charges == [0, 2],
		"An enemy turn resets the combo but preserves an already completed combo card")
	var used: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	story.check(used.state.charges == [0, 0] and used.state.successful_turns == 3,
		"Using the completed combo card consumes it without counting another successful attack")


func _check_poison_ticks_on_skill_turns() -> void:
	var poison: SkillSlotData = _slot(_skill("poison", [_effect(SkillEffectData.Kind.POISON, 2, 2)]))
	var shield: SkillSlotData = _slot(_skill("shield", [_effect(SkillEffectData.Kind.SHIELD, 3, 0, SkillEffectData.Target.SELF)]),
		Constants.SkillTrigger.CORRECT_CHARGE, 1, Constants.SkillKind.SUPPORT)
	var simulation: BattleSimulation = _start([StoryBattle.enemy(20)], [poison, shield])
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	var applied: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	story.check(applied.state.enemies[0].health == 18
		and applied.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 2
		and _types(applied) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.STATUS_APPLIED],
		"New poison is applied but does not immediately tick on its application turn")
	var status: BattleSimulationResult.StatusChanged = applied.events[1] as BattleSimulationResult.StatusChanged
	status.status.power = 99
	var tick: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
	story.check(tick.state.turn_number == 3 and tick.state.enemies[0].health == 16
		and tick.state.enemies[0].status_turns(SkillEffectData.Kind.POISON) == 1 and tick.state.player.shield_amount() == 3,
		"Using another skill is a complete turn: old poison deals two damage and loses one turn")
	story.check(_types(tick) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.STATUS_APPLIED,
		Constants.BattleEventType.EFFECT_TICKED, Constants.BattleEventType.HEALTH_CHANGED, Constants.BattleEventType.STATUS_CHANGED],
		"Playback sees the skill, its status, the poison tick, the new HP and the remaining duration in order")
	var damage: BattleSimulationResult.HealthChanged = tick.events[3] as BattleSimulationResult.HealthChanged
	story.check(damage.previous_health == 18 and damage.health == 16 and damage.cause == SkillEffectData.Kind.POISON,
		"Poison playback carries final HP and its cause, not a calculation to run")
	var expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(expired.state.enemies[0].health == 12 and expired.state.enemies[0].statuses.is_empty()
		and _types(expired).has(Constants.BattleEventType.STATUS_REMOVED),
		"The second poison tick deals its damage and expires independently")


func _check_independent_poison_instances() -> void:
	var enemy: EnemyData = StoryBattle.enemy(30)
	enemy.skills = [_skill("enemy_poison", [_effect(SkillEffectData.Kind.POISON, 1, 2)])]
	var simulation: BattleSimulation = _start([enemy])
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	var reapplied: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(reapplied.state.player.health == 19 and reapplied.state.player.statuses.size() == 2,
		"A second enemy poison creates a separate instance while the first poison ticks")
	var tick: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(tick.state.player.health == 17 and tick.state.player.statuses.size() == 1
		and tick.state.player.status_turns(SkillEffectData.Kind.POISON) == 1,
		"Both existing poisons tick and only the older instance expires")


func _check_shield_freeze_and_reflection() -> void:
	var shield: SkillSlotData = _slot(_skill("barrier", [_effect(SkillEffectData.Kind.SHIELD, 4, 0, SkillEffectData.Target.SELF)]))
	var freeze: SkillSlotData = _slot(_skill("freeze", [_effect(SkillEffectData.Kind.FREEZE, 1, 1, SkillEffectData.Target.SELF)]))
	var reflect: SkillSlotData = _slot(_skill("reflect", [_effect(SkillEffectData.Kind.REFLECT, 3, 1, SkillEffectData.Target.SELF)]))
	var simulation: BattleSimulation = _start([StoryBattle.enemy(30, 5)], [shield, freeze, reflect], 20, 2, 1)
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	var blocked: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(blocked.state.player.health == 20 and blocked.state.player.shield_amount() == 0
		and _types(blocked).has(Constants.BattleEventType.DAMAGE_ABSORBED)
		and not _types(blocked).has(Constants.BattleEventType.HEALTH_CHANGED),
		"Defense reduces a five-point hit to four and the four-point shield absorbs it completely")
	var absorbed: BattleSimulationResult.DamageAbsorbed = blocked.events[1] as BattleSimulationResult.DamageAbsorbed
	story.check(absorbed.slot == Constants.BATTLE_PLAYER_SLOT and absorbed.amount == 4,
		"Shield playback receives the exact amount absorbed by the concrete recipient")
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
	blocked = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(blocked.state.player.health == 20 and blocked.state.player.status_turns(SkillEffectData.Kind.FREEZE) == 0
		and _types(blocked) == [Constants.BattleEventType.ACTION_BLOCKED, Constants.BattleEventType.STATUS_REMOVED],
		"Freeze cancels the entire enemy action and reports only the block and consumed status")
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
	var reflected: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(reflected.state.player.health == 16 and reflected.state.enemies[0].health == 25
		and reflected.state.player.status_turns(SkillEffectData.Kind.REFLECT) == 0,
		"Reflection is resolved inside the same enemy turn and consumes its charge")
	var found: bool = false
	for event: BattleSimulationResult.Event in reflected.events:
		if event is BattleSimulationResult.HealthChanged:
			var changed: BattleSimulationResult.HealthChanged = event as BattleSimulationResult.HealthChanged
			found = found or (changed.slot == 0 and changed.health == 25 and changed.cause == SkillEffectData.Kind.REFLECT)
	story.check(found, "The presenter's health event identifies reflected damage without exposing the solver")


func _check_healing_and_modifiers() -> void:
	var heal: SkillSlotData = _slot(_skill("heal", [_effect(SkillEffectData.Kind.HEAL, 3, 0, SkillEffectData.Target.SELF)]))
	var buff: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 3, 1, SkillEffectData.Target.SELF)
	buff.modified_stat = Constants.CombatStat.STRENGTH
	buff.modifier_sign = 1
	var simulation: BattleSimulation = _start([StoryBattle.enemy(30, 4)], [heal, _slot(_skill("strength", [buff]))])
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(simulation.is_skill_ready(1) and not simulation.can_use_skill(1)
		and simulation.snapshot().turn_number == 1 and simulation.snapshot().charges[1] == 1,
		"A charged pure heal is not offered at full health; querying availability keeps the charge")
	simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(simulation.can_use_skill(1), "Taking damage makes the charged heal available to the caller")
	var healed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	story.check(healed.state.player.health == 19 and (healed.events[1] as BattleSimulationResult.HealthChanged).cause == SkillEffectData.Kind.HEAL,
		"A healing turn returns the already healed HP and the healing cause")
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
	var boosted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(boosted.state.enemies[0].health == 23 and boosted.state.player.stat_value(Constants.CombatStat.STRENGTH) == 2,
		"A one-turn strength modifier affects the next attack then expires")
	var ordinary: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(ordinary.state.enemies[0].health == 21, "The following attack uses base strength after modifier expiry")


func _check_pet_actions() -> void:
	var pet: PetData = PetData.new()
	pet.id = "fixture_pet"
	pet.display_name = "Fixture pet"
	pet.summoning_scaling = 0.0
	pet.forms = [StoryBattle.enemy(4, 3), StoryBattle.enemy(6, 4), StoryBattle.enemy(8, 5)]
	var summon: SkillData = _skill("summon", [_effect(SkillEffectData.Kind.SUMMON, 1, 0, SkillEffectData.Target.SELF)])
	summon.pet = pet
	var freeze: SkillSlotData = _slot(_skill("pet_freeze", [_effect(SkillEffectData.Kind.FREEZE, 1, 1, SkillEffectData.Target.SELF)]))
	var simulation: BattleSimulation = _start([StoryBattle.enemy(40, 5)], [_slot(summon), freeze])
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	var spawned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	story.check(spawned.state.player.pet != null and spawned.state.player.pet.health == 4
		and _types(spawned) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.ACTOR_SPAWNED],
		"A summon turn creates a pet and gives playback a concrete actor-spawn event")
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
	var frozen: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(frozen.state.player.health == 20 and frozen.state.player.pet.health == 4,
		"Player freeze cancels the enemy action even when the pet would be its target")
	var assisted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(assisted.state.enemies[0].health == 33 and assisted.events.size() == 4
		and (assisted.events[2] as BattleSimulationResult.SkillUsed).source_slot == Constants.BATTLE_PET_SLOT,
		"A successful basic attack is followed by the pet's independently calculated attack")
	var transformed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	story.check(transformed.state.player.pet.form == 1 and transformed.state.player.pet.health == 6
		and _types(transformed).has(Constants.BattleEventType.ACTOR_FORM_CHANGED),
		"A charged resummon advances the pet's form during the same turn")
	var hit: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(hit.state.player.health == 20 and hit.state.player.pet.health == 1,
		"A living pet automatically receives the enemy attack instead of the player")
	var dead: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(dead.state.player.health == 20 and dead.state.player.pet == null
		and _types(dead).has(Constants.BattleEventType.ACTOR_DEFEATED),
		"A defeated pet is removed without dealing excess damage to the player")
	var alone: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(alone.state.player.health == 15, "The next enemy turn automatically targets the unprotected player")


func _check_pet_statuses_and_snapshots() -> void:
	var content: PetData = PetData.new()
	content.forms = [StoryBattle.enemy(10, 2), StoryBattle.enemy(12, 3), StoryBattle.enemy(14, 4)]
	var summon: SkillData = _skill("summon", [_effect(SkillEffectData.Kind.SUMMON, 1, 0, SkillEffectData.Target.SELF)])
	summon.pet = content
	var modifier: SkillEffectData = _effect(SkillEffectData.Kind.MODIFY_STAT, 3, 2, SkillEffectData.Target.PET)
	modifier.modified_stat = Constants.CombatStat.STRENGTH
	modifier.modifier_sign = 1
	var boost: SkillData = _skill("boost", [modifier])
	var guard: SkillData = _skill("guard", [_effect(SkillEffectData.Kind.SHIELD, 4, 0, SkillEffectData.Target.PET)])
	var enemy: EnemyData = StoryBattle.enemy(100, 2)
	enemy.skills = [_skill("poison", [_effect(SkillEffectData.Kind.DAMAGE, 2), _effect(SkillEffectData.Kind.POISON, 1, 2)])]
	var stats: CharacterData = _stats()
	stats.summoning = 3
	var slots: Array[SkillSlotData] = [_basic_slot(), _slot(summon), _slot(boost), _slot(guard)]
	var simulation: BattleSimulation = BattleSimulation.create(stats, slots, [StoryBattle.wave([enemy])])
	if not story.check(simulation != null, "The shared-combatant fixture creates a simulation"):
		return
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	var spawned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	var actor: BattleCombatantState = spawned.state.actor(Constants.BATTLE_PET_SLOT)
	story.check(actor == spawned.state.player.pet and actor.health == 10 and actor.attack_power() == 5,
		"The pet slot contains the same ordinary combatant, with summon scaling applied to its base strength")
	var poisoned: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(poisoned.state.player.pet.health == 8 and poisoned.state.player.pet.status_turns(SkillEffectData.Kind.POISON) == 2,
		"The shared damage and status paths wound and poison the pet")
	var shielded: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 3)
	story.check(shielded.state.player.pet.health == 8 and shielded.state.player.pet.shield_amount() == 3
		and shielded.state.player.pet.status_turns(SkillEffectData.Kind.POISON) == 1,
		"A pet-targeted shield absorbs the next poison tick through the ordinary combatant API")
	var boosted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
	story.check(boosted.state.player.pet.attack_power() == 8 and boosted.state.player.pet.shield_amount() == 2
		and boosted.state.player.pet.status_turns(SkillEffectData.Kind.POISON) == 0,
		"A pet-targeted modifier adds to scaled strength while poison expires normally")
	var assisted: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(assisted.state.enemies[0].health == 88 and assisted.state.player.pet.attack_power() == 8,
		"The boosted pet deals eight damage after the player's two damage")
	var expired: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(expired.state.enemies[0].health == 78 and expired.state.player.pet.attack_power() == 5,
		"The second boosted attack spends the last modifier turn without changing scaled base strength")
	story.check(actor.health == 10 and actor.statuses.is_empty() and actor.attack_power() == 5,
		"Later pet damage and statuses never mutate an earlier combatant snapshot")
	actor.health = 1
	story.check(simulation.snapshot().player.pet.health == 8 and content.forms[0].strength == 2,
		"Changing a pet snapshot cannot alter live health or shared summon content")
	var transformed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	story.check(transformed.state.player.pet.data == content.forms[1] and transformed.state.player.pet.health == 12
		and transformed.state.player.pet.attack_power() == 6 and transformed.state.player.pet.shield_amount() == 2,
		"Changing form updates the shared combatant's data and scaled strength without losing its surviving shield")


func _check_burning_and_enemy_skill_sequence() -> void:
	var enemy: EnemyData = StoryBattle.enemy(30, 1)
	enemy.skills = [_skill("enemy_hit", [_effect(SkillEffectData.Kind.DAMAGE, 2)]),
		_skill("enemy_burn", [_effect(SkillEffectData.Kind.BURN, 2, 2)])]
	var guard: SkillSlotData = _slot(_skill("small_guard", [_effect(SkillEffectData.Kind.SHIELD, 2, 0, SkillEffectData.Target.SELF)]))
	var simulation: BattleSimulation = _start([enemy], [guard])
	if simulation == null:
		return
	var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(result.state.player.health == 18 and _types(result) == [Constants.BattleEventType.SKILL_USED,
		Constants.BattleEventType.HEALTH_CHANGED, Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.STATUS_APPLIED],
		"An enemy's multiple skills produce individual playback events and intermediate values in authored order")
	result = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(result.state.player.health == 16 and result.state.player.status_turns(SkillEffectData.Kind.BURN) == 1,
		"An existing burn ticks on the next complete turn, not on application")
	result = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	story.check(result.state.player.health == 16 and result.state.player.shield_amount() == 0
		and result.state.player.statuses.is_empty() and _types(result).has(Constants.BattleEventType.DAMAGE_ABSORBED),
		"A shield used this turn can absorb an existing burn tick and the burn still expires")
	var freeze: SkillSlotData = _slot(_skill("cancel_sequence", [_effect(SkillEffectData.Kind.FREEZE, 1, 1, SkillEffectData.Target.SELF)]))
	simulation = _start([enemy], [freeze])
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	result = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(result.state.player.health == 20 and result.state.player.statuses.is_empty()
		and _types(result) == [Constants.BattleEventType.ACTION_BLOCKED, Constants.BattleEventType.STATUS_REMOVED],
		"One freeze charge cancels the whole enemy skill sequence rather than only its first skill")


func _check_wave_transition() -> void:
	var stats: CharacterData = _stats(20, 2)
	var first: EnemyData = StoryBattle.enemy(2, 3)
	var second: EnemyData = StoryBattle.enemy(5, 2)
	var slots: Array[SkillSlotData] = [_basic_slot()]
	var waves: Array[BattleWaveData] = [StoryBattle.wave([first]), StoryBattle.wave([second])]
	var simulation: BattleSimulation = BattleSimulation.create(stats, slots, waves)
	if not story.check(simulation != null, "A two-wave simulation can be created without a level scene"):
		return
	simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	var before: BattleSimulationState = simulation.snapshot()
	var next: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	_check_health_playback(before, next)
	story.check(next.state.wave_index == 1 and next.state.player.health == 17
		and next.state.enemies[0].health == 5 and next.state.outcome == Constants.BattleOutcome.ACTIVE,
		"A lethal hit fully starts the next wave without resetting player health or waiting for animation")
	story.check(_types(next) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.HEALTH_CHANGED,
		Constants.BattleEventType.ACTOR_DEFEATED, Constants.BattleEventType.WAVE_STARTED, Constants.BattleEventType.ACTOR_SPAWNED],
		"Playback can distinguish the old actor's defeat and the new actor occupying the same slot")
	var old_hit: BattleSimulationResult.HealthChanged = next.events[1] as BattleSimulationResult.HealthChanged
	var spawned: BattleSimulationResult.ActorChanged = next.events[4] as BattleSimulationResult.ActorChanged
	story.check(old_hit.health == 0 and spawned.slot == 0 and spawned.actor.health == 5,
		"The defeat and arrival keep their own values despite slot reuse")
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(spawned.actor.health == 5 and next.state.enemies[0].health == 5,
		"A later hit cannot mutate the saved spawn event or previous final state")
	spawned.actor.health = 0
	story.check(simulation.snapshot().enemies[0].health == 3, "Spawn-event runtime data is independent of the live actor")
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	var final: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(final.state.wave_index == 1 and final.state.outcome == Constants.BattleOutcome.VICTORY
		and not _types(final).has(Constants.BattleEventType.WAVE_STARTED)
		and _types(final).count(Constants.BattleEventType.BATTLE_FINISHED) == 1,
		"The last wave finishes from its current index without a separate completed-wave counter")


func _check_forms_and_summons() -> void:
	var boss: EnemyData = StoryBattle.enemy(2, 3)
	boss.id = "fixture_boss"
	var helper: EnemyData = StoryBattle.enemy(2, 1)
	var final_form: EnemyData = StoryBattle.enemy(3, 4)
	final_form.id = "final_form"
	final_form.summons = [StoryBattle.enemy(2, 1)]
	boss.phases = [final_form]
	boss.summons = [helper]
	var simulation: BattleSimulation = _start([boss])
	if simulation == null:
		return
	var initial: BattleSimulationState = simulation.snapshot()
	story.check(initial.enemies[Constants.FORM_ACTOR_SLOT].data.id == "fixture_boss"
		and initial.enemies[0].health == 2, "Creation reserves the boss slot and resolves its opening summon immediately")
	var counter: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(counter.state.player.health == 17
		and (counter.events[0] as BattleSimulationResult.SkillUsed).source_slot == Constants.FORM_ACTOR_SLOT,
		"The boss acts automatically while its helper occupies the first ordinary slot")
	var first_helper: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(_types(first_helper).count(Constants.BattleEventType.ACTOR_DEFEATED) == 1
		and (first_helper.events[2] as BattleSimulationResult.ActorDefeated).slot == 0,
		"Defeating the opening helper reports its slot once")
	var changed: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(changed.state.outcome == Constants.BattleOutcome.ACTIVE
		and changed.state.enemies[Constants.FORM_ACTOR_SLOT].health == 3 and changed.state.enemies[0].health == 2
		and changed.state.enemy_forms[Constants.FORM_ACTOR_SLOT] == 0,
		"Defeating the first form immediately resolves the next form and its summon")
	story.check(_types(changed) == [Constants.BattleEventType.SKILL_USED, Constants.BattleEventType.HEALTH_CHANGED,
		Constants.BattleEventType.ACTOR_DEFEATED, Constants.BattleEventType.ACTOR_FORM_CHANGED, Constants.BattleEventType.ACTOR_SPAWNED]
		and (changed.events[2] as BattleSimulationResult.ActorDefeated).slot == Constants.FORM_ACTOR_SLOT,
		"Form and summon playback is returned before any terminal event")
	var form_change: BattleSimulationResult.ActorChanged = changed.events[3] as BattleSimulationResult.ActorChanged
	var summon: BattleSimulationResult.ActorChanged = changed.events[4] as BattleSimulationResult.ActorChanged
	story.check(form_change.previous_actor.data == boss and form_change.previous_actor.health == 0
		and summon.source_slot == Constants.FORM_ACTOR_SLOT,
		"Playback receives the outgoing form and the summoner explicitly, without querying newer battle state")
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	var wounded: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(wounded.state.enemies[Constants.FORM_ACTOR_SLOT].health == 1
		and not _types(wounded).has(Constants.BattleEventType.ACTOR_DEFEATED),
		"A nonlethal hit does not repeat the previously defeated helper's event")
	var victory: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(victory.state.outcome == Constants.BattleOutcome.VICTORY and victory.state.wave_index == 0
		and victory.state.enemies[Constants.FORM_ACTOR_SLOT].health == 0 and victory.state.enemies[0].health == 0
		and _types(victory).count(Constants.BattleEventType.ACTOR_DEFEATED) == 1,
		"Only the final form and all helpers complete the wave, reporting each defeat once")


func _check_terminal_turns() -> void:
	var simulation: BattleSimulation = _start([StoryBattle.enemy(2)])
	if simulation == null:
		return
	var victory: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(victory.state.is_finished() and victory.state.outcome == Constants.BattleOutcome.VICTORY
		and _types(victory).back() == Constants.BattleEventType.BATTLE_FINISHED,
		"A winning attack returns its terminal outcome in the same call")
	story.check(victory.state.turn_number == 1 and victory.state.enemies[0].health == 0
		and not simulation.can_use_skill(0), "Victory gives the caller a final state with no further skill action")
	simulation = _start([StoryBattle.enemy(10, 25)])
	if simulation == null:
		return
	var defeat: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(defeat.state.player.health == 0 and defeat.state.outcome == Constants.BattleOutcome.DEFEAT
		and _types(defeat).back() == Constants.BattleEventType.BATTLE_FINISHED,
		"A lethal enemy turn returns defeat without any follow-up completion call")
	story.check(defeat.state.is_finished() and defeat.state.enemies[0].health == 10 and defeat.state.turn_number == 1,
		"Defeat gives the caller a final state rather than another turn to execute")


func _check_missing_combat_data() -> void:
	var stats: CharacterData = _stats()
	var slots: Array[SkillSlotData] = [_basic_slot()]
	var waves: Array[BattleWaveData] = [StoryBattle.wave([StoryBattle.enemy()])]
	story.check(BattleSimulation.create(null, slots, waves) == null
		and BattleSimulation.create(stats, [], waves) == null and BattleSimulation.create(stats, slots, []) == null,
		"Missing player, skill slots or waves log an error and cannot create a battle")
	var empty: BattleWaveData = BattleWaveData.new()
	story.check(BattleSimulation.create(stats, slots, [empty]) == null,
		"A wave without enemies logs an error and cannot create a battle")
	var unassigned: SkillSlotData = SkillSlotData.new()
	story.check(BattleSimulation.create(stats, [unassigned], waves) == null,
		"A missing basic attack logs an error and cannot create a battle")
	var too_many: Array[EnemyData] = []
	for index: int in Constants.MAX_ENEMIES + 1:
		too_many.append(StoryBattle.enemy())
	story.check(BattleSimulation.create(stats, slots, [StoryBattle.wave(too_many)]) == null,
		"A setup exceeding the available slots cannot start")
	var cycle: EnemyData = StoryBattle.enemy()
	cycle.summons = [cycle]
	story.check(BattleSimulation.create(stats, slots, [StoryBattle.wave([cycle])]) == null,
		"An invalid summon chain logs a slot exhaustion error rather than recursing indefinitely")
	cycle.summons.clear()


func _check_minimal_combat_data() -> void:
	var hit: SkillData = _skill("", [_effect(SkillEffectData.Kind.DAMAGE, 3)])
	var enemy: EnemyData = EnemyData.new()
	enemy.max_health = 10
	enemy.skills = [hit]
	var basic: SkillSlotData = SkillSlotData.new()
	basic.trigger = Constants.SkillTrigger.CORRECT_ANSWER
	basic.skill = hit
	var simulation: BattleSimulation = BattleSimulation.create(_stats(), [basic], [StoryBattle.wave([enemy])])
	if not story.check(simulation != null, "Creation only needs combat inputs, not names, artwork, slot budgets or registry IDs"):
		return
	var result: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	story.check(result.state.enemies[0].health == 7 and result.events.size() == 2,
		"Minimal typed Resources can execute a complete turn without passing content validators")


func _check_status_and_reflection_outcomes() -> void:
	var poison: SkillSlotData = _slot(_skill("lethal_poison", [_effect(SkillEffectData.Kind.POISON, 3, 2)]))
	var guard: SkillSlotData = _slot(_skill("finish_with_guard", [_effect(SkillEffectData.Kind.SHIELD, 2, 0, SkillEffectData.Target.SELF)]))
	var simulation: BattleSimulation = _start([StoryBattle.enemy(5)], [poison, guard])
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	var before: BattleSimulationState = simulation.snapshot()
	var finished: BattleSimulationResult = simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 2)
	story.check(finished.state.turn_number == 3 and finished.state.enemies[0].health == 0
		and finished.state.outcome == Constants.BattleOutcome.VICTORY
		and _types(finished).back() == Constants.BattleEventType.BATTLE_FINISHED,
		"A poison kill during a support-skill turn fully resolves victory before returning")
	_check_health_playback(before, finished)
	var reflect: SkillSlotData = _slot(_skill("mutual_defeat", [_effect(SkillEffectData.Kind.REFLECT, 10, 1, SkillEffectData.Target.SELF)]))
	simulation = _start([StoryBattle.enemy(5, 5)], [reflect], 3)
	if simulation == null:
		return
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_ATTACK)
	simulation.execute_turn(Constants.BattleTurnType.PLAYER_SKILL, 1)
	finished = simulation.execute_turn(Constants.BattleTurnType.ENEMY_ATTACK)
	story.check(finished.state.player.health == 0 and finished.state.enemies[0].health == 0
		and finished.state.outcome == Constants.BattleOutcome.DEFEAT,
		"If a lethal counter and reflection defeat both sides, player defeat takes precedence")
	story.check(finished.state.is_finished() and finished.state.turn_number == 3 and not simulation.can_use_skill(1),
		"A simultaneous defeat tells the caller to stop offering combat actions")


func _start(enemies: Array[EnemyData], extra: Array[SkillSlotData] = [], health: int = 20,
		strength: int = 2, defense: int = 0) -> BattleSimulation:
	var slots: Array[SkillSlotData] = [_basic_slot()]
	slots.append_array(extra)
	var stats: CharacterData = _stats(health, strength, defense)
	var waves: Array[BattleWaveData] = [StoryBattle.wave(enemies)]
	var simulation: BattleSimulation = BattleSimulation.create(stats, slots, waves)
	story.check(simulation != null, "Explicit combat inputs create a simulation")
	return simulation


func _stats(health: int = 20, strength: int = 2, defense: int = 0) -> CharacterData:
	var stats: CharacterData = CharacterData.new()
	stats.max_health = health
	stats.strength = strength
	stats.defense = defense
	return stats


func _basic_slot() -> SkillSlotData:
	var rule: SkillSlotData = SkillSlotData.new()
	rule.id = "basic"
	rule.trigger = Constants.SkillTrigger.CORRECT_ANSWER
	rule.skill = preload("res://game_data/skill/basic_attack.tres")
	return rule


func _slot(skill: SkillData, trigger: Constants.SkillTrigger = Constants.SkillTrigger.CORRECT_CHARGE,
		threshold: int = 1, kind: Constants.SkillKind = Constants.SkillKind.ATTACK) -> SkillSlotData:
	var rule: SkillSlotData = SkillSlotData.new()
	rule.id = skill.id
	rule.trigger = trigger
	rule.threshold = threshold
	rule.kind = kind
	rule.skill = skill
	return rule


func _skill(id: String, effects: Array[SkillEffectData]) -> SkillData:
	var skill: SkillData = SkillData.new()
	skill.id = id
	skill.effects = effects
	return skill


func _effect(kind: SkillEffectData.Kind, power: int, duration: int = 0,
		target: SkillEffectData.Target = SkillEffectData.Target.OPPONENT) -> SkillEffectData:
	var effect: SkillEffectData = SkillEffectData.new()
	effect.id = "fixture_effect_" + str(kind)
	effect.display_name = "Fixture effect"
	effect.kind = kind
	effect.power = power
	effect.duration = duration
	effect.target = target
	return effect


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
			story.check(visible.get(changed.slot) == changed.previous_health,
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
	story.check(visible == _health(result.state),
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
	print("%s -> turn=%d player_hp=%d enemy_hp=%d combo=%d charges=%s events=%s" % [command,
		result.state.turn_number, result.state.player.health, result.state.enemies[0].health,
		result.state.combo, result.state.charges, names])
