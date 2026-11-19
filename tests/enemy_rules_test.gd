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
	_test_fixed_stats()
	_test_traits()
	_test_shared_effects()
	_test_codex()
	AM.shutdown()
	print("Enemy rules: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_fixed_stats() -> void:
	var source: CombatantData = DR.enemies["forest_goblin"]
	for level: CampaignLevelData in DR.campaign.all_levels():
		var encounter: BattleData = level.create_encounter()
		for enemy: CombatantData in encounter.enemies:
			var entry: CombatantData = DR.enemies[enemy.id]
			_check(enemy != entry and enemy.max_health == entry.max_health and enemy.attack == entry.attack
				and enemy.defense == entry.defense and enemy.skills == entry.skills,
				"Every appearance matches the fixed codex stats: %s / %s" % [level.id, enemy.id])
			for skill: SkillData in enemy.skills:
				_check(DR.skills.get(skill.id) == skill and skill.icon_texture != null and not skill.description.is_empty(),
					"The codex uses the actual skill GameData: " + enemy.id)
		if level.is_boss:
			var entry: CombatantData = level.boss_entry()
			for part: CombatantData in encounter.boss_enemies:
				_check(part.id == level.id and part.max_health == entry.max_health
					and part.attack == entry.attack and part.defense == entry.defense and part.skills == entry.skills,
					"Boss parts and book share identity and stats: " + level.id)
	_check(DR.enemies["necropolis_skeleton"].max_health > source.max_health
		and DR.enemies["necropolis_skeleton"].attack > source.attack,
		"Later islands introduce stronger species, not scaled versions of the same enemy")
	_check(source.max_health == 10 and source.defense == 0, "Authored templates are not mutated")


func _test_traits() -> void:
	var session: BattleSession = _session("forest_spores")
	var turn: BattleTurn = _answer(session, false)
	_check(turn.player_damage == 1 and turn.player_poison_damage == 0 and session.player_poison_turns == 2,
		"A poisoning counter hits first; new poison does not tick immediately")
	turn = _answer(session, true)
	_check(turn.player_poison_damage == 1 and session.player_poison_turns == 1 and session.player_health == 3,
		"Poison ticks after a correct answer, too")
	turn = _answer(session, true)
	_check(turn.player_poison_damage == 1 and session.player_poison_turns == 0, "Poison expires after two answers")
	turn = _answer(session, true)
	_check(turn.player_poison_damage == 0, "Expired poison causes no extra damage")
	for skill_id: String in ["forest_spores", "short_circuit", "root_snare"]:
		session = _session(skill_id, 1)
		session.shield = 1
		turn = _answer(session, false)
		_check(turn.player_damage == 0 and turn.applied_player_effects.is_empty() and session.armor == 1 and session.shield == 0,
			"A hit fully blocked by a separate skill shield does not inflict a debuff")
		session = _session(skill_id, 1)
		turn = _answer(session, false)
		_check(turn.player_damage == 1 and not turn.applied_player_effects.is_empty() and session.armor == 1,
			"Permanent defense leaves minimum damage, so wound-dependent effects still apply")
		session = _session(skill_id)
		session._activate_skill(DR.skills["ice"], 2, 0)
		turn = _answer(session, false)
		_check(turn.counter_frozen and turn.player_damage == 0 and turn.applied_player_effects.is_empty(),
			"Freeze blocks the enemy ability")
	session = _session("short_circuit")
	_answer(session, false)
	session.shield = 1
	turn = _answer(session, true)
	_check(turn.player_burn_damage == 0 and session.player_burn_turns == 1 and session.shield == 0,
		"A skill shield absorbs existing burn, without extending it")
	session = _session("short_circuit", 10)
	_answer(session, false)
	turn = _answer(session, true)
	_check(turn.player_burn_damage == 1 and session.armor == 10,
		"Periodic burn bypasses permanent defense but never consumes it")
	session = _session("magnetic_interference")
	_answer(session, false)
	_check(session.hit_damage() == 3, "Weakness reduces the next ordinary attacks")
	_answer(session, true)
	_answer(session, true)
	_check(session.hit_damage() == 5 and session.player_weakness_turns == 0, "Weakness expires without changing content")
	session = _session("acorn_strike", 1)
	turn = _answer(session, false)
	_check(turn.player_damage == 1 and session.armor == 1, "Piercing bypasses one armor without consuming it")
	session = _session("acorn_strike", 2)
	session.config.enemies[0].attack = 3
	session.start(session.config, 2, 42)
	turn = _answer(session, false)
	_check(turn.player_damage == 2 and session.armor == 2,
		"Piercing ignores part of permanent defense without removing it")
	session = _session("infinite_recount")
	session.enemy_health[0] = 40
	turn = _answer(session, false)
	_check(turn.enemy_healing == 1 and session.enemy_health[0] == 41, "Regeneration heals the counterattacker")
	session = _session("basic_attack")
	session.config.enemies[0].defense = 99
	turn = _answer(session, true)
	_check(turn.hit_damage == 1 and turn.base_enemy_health[0] == 99, "Enemy armor never reduces a correct hit below one")


func _test_codex() -> void:
	PD.restore({})
	_check(PD.campaign.encountered_enemy_ids.is_empty(), "A new book has no spoilers")
	var encounter: BattleData = DR.level_by_id("meadow").create_encounter()
	var session: BattleSession = BattleSession.new()
	session.start(encounter, 1, 42)
	PD.record_encounters(session)
	_check(PD.campaign.encountered_enemy_ids.size() == 1 and PD.campaign.encountered_enemy_ids.has(session.enemy_data(0).id),
		"Only the enemy actually present in the first pack is recorded")
	_check(not PD.campaign.encountered_enemy_ids.has("forest_mushroom_round") and not PD.campaign.encountered_enemy_ids.has("forest_boss"),
		"Later pack enemies and the boss remain undiscovered")
	for level: CampaignLevelData in DR.campaign.zones[0].levels:
		PD.campaign.level_ratings[level.id] = 2
	encounter = DR.level_by_id("forest_boss").create_encounter()
	session.start(encounter, 2, 42)
	_check(session.enemy_health[Constants.BOSS_SLOT] > 0, "The new forest boss is present from its opening summon")
	PD.record_encounters(session)
	_check(PD.campaign.encountered_enemy_ids.has("forest_boss"), "Boss is discovered when its actual first form appears")
	var restored: StateFixture = StateFixture.new()
	restored.restore(PD.serialize(), DR.campaign, DR.skills, DR.items)
	_check(restored.campaign.encountered_enemy_ids == PD.campaign.encountered_enemy_ids, "Book survives save/restore")
	restored.restore({"version": 5, "coins": 123, "stars": {"pastures": 2}}, DR.campaign, DR.skills, DR.items)
	_check(restored.player.money == 123 and restored.campaign.level_ratings["pastures"] == 2 and restored.campaign.encountered_enemy_ids.is_empty(),
		"Older profiles retain money and results, with an initially empty book")
	_check(not restored.campaign.is_level_unlocked("pastures"), "Old results cannot bypass a closed island")
	restored.restore({"version": 5, "coins": 123, "encountered_enemies": {"forest_goblin": 35}},
		DR.campaign, DR.skills, DR.items)
	_check(restored.player.money == 123 and restored.campaign.encountered_enemy_ids.has("forest_goblin"),
		"Old strongest-version values retain discovery without changing a monster's stats")
	restored.restore({"version": 5, "coins": 123, "owned_skills": ["forest_spores", "lightning"],
		"skill_slots": ["forest_spores", "heal", "meteor"]}, DR.campaign, DR.skills, DR.items)
	_check(restored.campaign.owned_skill_ids.has("lightning") and not restored.campaign.owned_skill_ids.has("forest_spores")
		and restored.player.skill_slots[0].skill_id == "fireball" and restored.player.money == 123,
		"Save restoration preserves real purchases and rejects combat-only skills in the player's loadout")


func _session(skill_id: String, armor: int = 0) -> BattleSession:
	var config: BattleData = DR.level_by_id("meadow").create_encounter()
	config.waves = null
	config.replenish_enemies = false
	config.defeat_target = 1
	config.equipment_armor = armor
	var enemy: CombatantData = config.enemies[0].duplicate()
	enemy.max_health = 100
	enemy.attack = 1
	enemy.defense = 0
	enemy.skills = [DR.skills[skill_id]]
	config.enemies = [enemy]
	var session: BattleSession = BattleSession.new()
	session.start(config, 1, 42)
	return session


func _test_shared_effects() -> void:
	_check(DR.skills["fireball"].effects[1] == DR.skills["short_circuit"].effects[1],
		"Panda fireball and monster short circuit reference the exact same burn resource")
	_check(DR.skills["heal"].effects[0] == DR.skills["living_bark"].effects[1],
		"Panda healing and monster regeneration reference the exact same healing resource")
	for skill: SkillData in DR.skills.values():
		_check(skill.validate().is_empty(), "Shared skill validates: " + skill.id)
		for effect: SkillEffectData in skill.effects:
			_check(DR.skill_effects.get(effect.id) == effect, "Effect is authored GameData, not a runtime copy: " + effect.id)
	# The same data can be used from either side without changing a side flag or
	# selecting an enemy-only implementation. These are isolated runtime actors.
	for skill_id: String in ["fireball", "poison", "drain", "shield", "heal", "ice", "thorns", "root_snare", "acorn_strike"]:
		var left: Array[BattleCombatantState] = _mirrored_actors()
		var right: Array[BattleCombatantState] = _mirrored_actors()
		var targets: Array[BattleCombatantState] = [left[1]]
		var mirrored_targets: Array[BattleCombatantState] = [right[0]]
		var skill: SkillData = DR.skills[skill_id]
		var original_power: int = skill.effects[0].power
		var applied: SkillEffectResult = SkillEffectResolver.apply(skill, left[0], targets, 0, 1)
		var mirrored: SkillEffectResult = SkillEffectResolver.apply(skill, right[1], mirrored_targets, 0, 1)
		_check(applied.damage == mirrored.damage and applied.healing == mirrored.healing
			and applied.shielding == mirrored.shielding and left[0].health == right[1].health
			and left[1].health == right[0].health and applied.applied == mirrored.applied,
			"The same effect resolver works in both directions: " + skill_id)
		for kind: SkillEffectData.Kind in [SkillEffectData.Kind.BURN, SkillEffectData.Kind.POISON, SkillEffectData.Kind.WEAKEN]:
			var snapshot: Dictionary[int, BattleStatusEffect] = left[1].snapshot_statuses()
			var mirrored_snapshot: Dictionary[int, BattleStatusEffect] = right[0].snapshot_statuses()
			_check(SkillEffectResolver.tick(left[1], kind, snapshot, 2)
				== SkillEffectResolver.tick(right[0], kind, mirrored_snapshot, 2), "Identical status ticks on both sides")
		_check(skill.effects[0].power == original_power, "Runtime never edits effect content: " + skill_id)
	# Repeated harmful applications coexist; shared content remains immutable.
	var pair: Array[BattleCombatantState] = _mirrored_actors()
	var burn: SkillEffectData = DR.skill_effects["burn"]
	pair[1].apply_status(burn, 1)
	var before: Dictionary[int, BattleStatusEffect] = pair[1].snapshot_statuses()
	pair[1].apply_status(burn, 2)
	_check(SkillEffectResolver.tick(pair[1], SkillEffectData.Kind.BURN, before, 2) == 1
		and pair[1].status_turns(SkillEffectData.Kind.BURN) == 2 and burn.duration == 2
		and pair[1].timed_statuses().size() == 2 and pair[1].timed_statuses()[0].remaining == 1,
		"The old burn ticks independently while the new instance keeps its own complete duration")
	_check(SkillEffectResolver.tick(pair[1], SkillEffectData.Kind.BURN, pair[1].snapshot_statuses(), 3) == 2
		and pair[1].timed_statuses().size() == 1 and pair[1].status_turns(SkillEffectData.Kind.BURN) == 1,
		"Both burns tick next time; only the first expires")
	var reflected: BattleSession = _session("living_bark")
	reflected.enemy_health[0] = 1
	reflected._activate_skill(DR.skills["thorns"], 2, 0)
	var turn: BattleTurn = _answer(reflected, false)
	_check(turn.reflected_damage == 1 and turn.enemy_healing == 0 and reflected.enemy_health[0] == 0,
		"A reflected kill prevents the remaining heal effect from resurrecting the caster")


func _mirrored_actors() -> Array[BattleCombatantState]:
	var data: CombatantData = DR.enemies["forest_goblin"].duplicate()
	data.max_health = 100
	data.attack = 5
	data.defense = 0
	var pool: Array[int] = [50, 50]
	var result: Array[BattleCombatantState] = []
	for slot: int in 2:
		var actor: BattleCombatantState = BattleCombatantState.new()
		actor.configure(data, pool, slot, 5)
		result.append(actor)
	return result


func _answer(session: BattleSession, correct: bool) -> BattleTurn:
	var slot: int = session.options.find(session.entry)
	var turn: BattleTurn = session.answer(slot if correct else (slot + 1) % session.options.size())
	session.finish_turn()
	return turn


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + description)
