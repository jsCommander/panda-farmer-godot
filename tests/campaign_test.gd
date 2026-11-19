extends Node

# --- State ---

var _checks: int = 0
var _failures: int = 0


# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Run campaign tests with -- --test-profile to protect real progress.")
		get_tree().quit(1)
		return
	_run.call_deferred()


# --- Private ---

func _run() -> void:
	_test_content()
	_test_player_data()
	_test_skills()
	_test_combos_and_shield()
	_test_special_effects()
	_test_ailments()
	_test_balance_simulation()
	_test_rewards()
	_test_profile_codec()
	_test_shop_and_loadout()
	_test_campaign_progress()
	_test_star_gates()
	_test_progress_display()
	_test_panda_status()
	_test_reward_messages()
	_test_save_roundtrip()
	await _test_navigation()
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Campaign tests: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + description)


func _wait_for(condition: Callable, timeout_seconds: float = 3.0) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(timeout_seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return condition.call()


func _fresh_profile() -> void:
	PD.profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	PD.selected_zone_id = ""
	PD.selected_level_id = ""


func _large_session(skill: SkillData = null) -> BattleSession:
	var config: BattleData = DR.campaign.zones[0].levels[0].create_encounter().duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	config.defeat_target = 0
	config.replenish_enemies = false
	config.waves = null
	config.hit_damage = 1
	# Skill-unit fixtures use three neutral targets, not campaign abilities/armor.
	config.enemies = config.enemies.slice(0, 3)
	for enemy: CombatantData in config.enemies:
		enemy.max_health = 100
		enemy.attack = 1
		enemy.defense = 0
		enemy.skills = [DR.skills["basic_attack"]]
	var session: BattleSession = BattleSession.new()
	var loadout: Array[SkillData] = DR.player.default_skills.duplicate()
	if skill != null:
		loadout[skill.slot.kind] = skill
	session.start(config, 1, 42, loadout, DR.player.skill_slots)
	return session


func _correct(session: BattleSession, count: int = 1) -> BattleTurn:
	var last: BattleTurn
	for index: int in count:
		last = session.answer(session.options.find(session.entry))
		session.finish_turn()
	return last


func _wrong(session: BattleSession) -> BattleTurn:
	for slot: int in session.options.size():
		if session.enemy_health[slot] > 0 and session.options[slot] != session.entry:
			var result: BattleTurn = session.answer(slot)
			session.finish_turn()
			return result
	return null


func _cast(session: BattleSession, slot: int) -> BattleTurn:
	var action: BattleTurn = session.use_skill(slot)
	session.finish_turn()
	return action


func _use_ready_cards(session: BattleSession) -> void:
	for slot: int in session.skills.size():
		if session.can_use_skill(slot):
			_cast(session, slot)


func _won_session(zone: ZoneData, mistakes: int = 0) -> BattleSession:
	return _won_level(zone.levels[0], mistakes)


func _won_level(level: CampaignLevelData, mistakes: int = 0) -> BattleSession:
	var session: BattleSession = BattleSession.new()
	session.start(level.create_encounter(), 1, 42, DR.player.default_skills, DR.player.skill_slots)
	for index: int in mistakes:
		_wrong(session)
	var safety: int = 0
	# Even minimum one-damage attacks must finish within this content-derived cap.
	var highest_health: int = 0
	for enemy: CombatantData in session.config.enemies + session.config.boss_enemies:
		highest_health = maxi(highest_health, enemy.max_health)
	for phase: BossPhaseData in session.config.boss_phases:
		highest_health = maxi(highest_health, phase.boss.max_health)
	var turn_limit: int = 2 + mistakes
	turn_limit += session.config.enemy_goal() * highest_health
	while not session.is_finished() and safety < turn_limit:
		if session.state == Constants.BattleState.BOSS_SUMMONING:
			session.finish_boss_entry()
		elif session.state == Constants.BattleState.BOSS_TRANSITION:
			session.advance_boss_phase()
		else:
			_correct(session)
			_use_ready_cards(session)
		safety += 1
	return session


func _test_content() -> void:
	_check(DR.campaign.validate().is_empty(), "Campaign validates")
	_check(DR.campaign.zones.size() == 5 and DR.campaign.all_levels().size() == 35, "Five zones with thirty-five locations")
	_check(DR.loadout_skills().size() == 54 and DR.cosmetics.size() == 51, "Legacy content plus forty zonal and three free skills, and thirty-five new items")
	var cyrillic: RegEx = RegEx.new()
	cyrillic.compile("[А-Яа-яЁё]")
	var english_word: RegEx = RegEx.new()
	english_word.compile("^[A-Za-z]+$")
	var decks: Dictionary = {}
	for zone: ZoneData in DR.campaign.zones:
		_check(zone.levels.size() == 7 and zone.levels.back().is_boss, "Six lessons and a boss per zone")
		var gap_lessons: int = 0
		for level: CampaignLevelData in zone.levels:
			decks[level.deck.id] = true
			_check(level.deck.question_entries().size() >= 8, "Complete lesson deck: " + level.id)
			var battle: BattleData = level.create_encounter()
			_check(battle.id == level.id and battle.deck == level.deck, "Each lesson gets its own encounter")
			_check(battle.victory_target() == (3 if level.is_boss else 9) and battle.hit_damage == 5,
				"Every boss has three phases; ordinary encounters retain nine packs and five base damage: " + level.id)
			if level.id.ends_with("_quiz"):
				for question: LearningEntry in level.deck.question_entries():
					_check(cyrillic.search(question.answer) == null, "Quiz answers are in English: " + question.id)
			if level.id.ends_with("_gaps"):
				gap_lessons += 1
				for question: LearningEntry in level.deck.question_entries():
					_check(question.prompt.count("___") == 1 and cyrillic.search(question.prompt) != null,
						"Russian phrase has exactly one missing word: " + question.id)
					_check(english_word.search(question.answer) != null,
						"Missing-word answer is one English word, not a number: " + question.id)
			if level.is_boss:
				_check(battle.boss_phases.size() == 3 and battle.boss_phases[0].helpers.size() == 2
					and battle.boss_phases[1].helpers.size() == 3 and battle.boss_phases[2].helpers.size() == 4,
					"Every boss has three distinct forms, each with its own helper group")
				for phase: BossPhaseData in battle.boss_phases:
					_check(phase.boss.texture != null and phase.boss.defeated_texture != null and phase.boss.tint == Color.WHITE,
						"Every boss form has complete untinted active and weakened artwork: " + level.id)
		_check(gap_lessons == 1 and zone.levels[zone.levels.size() - 2].id == zone.id + "_gaps",
			"Each zone has a missing-word lesson immediately before its boss")
		var encounter: BattleData = zone.levels[0].encounter
		var hit_time: float = encounter.approach_duration + encounter.impact_duration + encounter.return_duration
		_check(hit_time + encounter.feedback_duration >= 0.6 and hit_time + encounter.feedback_duration <= 0.8, "Standard hit has a readable pace without a long wait")
		_check(hit_time * 2 + encounter.feedback_duration >= 1.0 and hit_time * 2 + encounter.feedback_duration <= 1.4, "Mistake gives both attacks time to read")
		for enemy: CombatantData in encounter.enemies:
			_check(enemy.max_health == DR.enemies[enemy.id].max_health,
				"Encounter preserves the species' authored HP: " + enemy.id)
			_check(enemy.id.begins_with("necropolis" if zone.id == "numbers" else zone.id.trim_suffix("s")),
				"Enemy belongs to its zone: " + enemy.id)
	_check(decks.size() == 35, "Every location has its own deck")


func _test_player_data() -> void:
	_check(DR.player.validate().is_empty(), "The independent player configuration validates")
	var player: PlayerData = DR.player.duplicate()
	player.starting_coins = 123
	player.default_skills = DR.player.default_skills.duplicate()
	player.default_skills[0] = DR.skills["lightning"].duplicate()
	player.default_skills[0].price = 0
	var profile: CampaignProfile = CampaignProfile.new()
	profile.restore({}, DR.campaign, DR.skills, DR.cosmetics, player)
	_check(profile.coins == 123 and profile.skill_slots[0] == "lightning" and profile.owned_skills.has("lightning"),
		"Starting coins and build come from the supplied player, not the campaign")
	profile.owned_cosmetics.append("sword")
	profile.equipped_cosmetics[Constants.CosmeticSlot.HAND] = "sword"
	var stats: CombatantData = EquipmentUtils.player_stats(DR.player, profile, DR.cosmetics)
	for level: CampaignLevelData in DR.campaign.all_levels():
		_check(level.encounter.player == DR.player, "Every encounter uses the player resource directly: " + level.id)
		var battle: BattleData = EquipmentUtils.apply(level.create_encounter(), profile, DR.cosmetics)
		_check(battle.player.max_health == stats.max_health and battle.hit_damage == stats.attack
			and battle.player.magic == stats.magic and battle.player.summoning == stats.summoning
			and battle.player.defense + battle.equipment_armor == stats.defense + EquipmentUtils.defense(profile, DR.cosmetics),
			"Every battle agrees with the map/shop stat calculation: " + level.id)
	_check(DR.player.starting_coins == 0 and DR.player.default_skills[0].id == "fireball"
		and DR.player.max_health == 5 and DR.player.attack == 5,
		"Configuring another player or applying equipment never mutates shared player data")
	var restored: CampaignProfile = CampaignProfile.new()
	restored.restore(profile.serialize(), DR.campaign, DR.skills, DR.cosmetics, player)
	_check(restored.serialize() == profile.serialize(), "The player configuration refactor preserves the current save format")


func _test_skills() -> void:
	for skill: SkillData in DR.loadout_skills():
		_check(skill.validate().is_empty(), "Content validates: " + skill.id)
		_check(is_equal_approx(skill.point_cost(), skill.slot.power_budget), "Exact point budget: " + skill.id)
		var session: BattleSession = _large_session(skill)
		if skill.effects.any(func(effect: SkillEffectData) -> bool: return effect.target == SkillEffectData.Target.PET):
			SkillEffectResolver.apply(DR.skills["basic_summon"], session._player, session._enemies, 0, 0)
		session.player_health = 4
		var turn: BattleTurn
		if skill.slot.kind == Constants.SkillKind.SUPPORT:
			for index: int in skill.slot.threshold:
				turn = _wrong(session)
		else:
			turn = _correct(session, skill.slot.threshold)
		_check(turn.skills.is_empty() and session.is_skill_ready(skill.slot.kind), "Typed charge without automatic activation: " + skill.id)
		var action: BattleTurn = _cast(session, skill.slot.kind)
		_check(action != null and action.skills[0].skill == skill, "Typed manual activation: " + skill.id)
		var effect: SkillActivation = action.skills[0]
		_check(effect.healing == mini(3 if skill.slot.kind == Constants.SkillKind.SUPPORT else 1,
			skill.effect_power(SkillEffectData.Kind.HEAL)), "Skill healing matches data: " + skill.id)
		var shielding: int = 0
		for entry: SkillEffectData in skill.effects:
			if entry.kind == SkillEffectData.Kind.SHIELD:
				shielding += SkillEffectResolver.power(entry, session._player)
		_check(effect.shielding == shielding, "Skill shield matches data and scaling: " + skill.id)
		var damage: int = 0
		for amount: int in effect.enemy_damage:
			damage += amount
		var authored_damage: int = 0
		for entry: SkillEffectData in skill.effects:
			if entry.kind == SkillEffectData.Kind.DAMAGE:
				authored_damage += SkillEffectResolver.power(entry, session._player) * (3 if entry.target == SkillEffectData.Target.ALL_OPPONENTS else 1)
		_check(damage == authored_damage, "Skill damage matches data: " + skill.id)
		_check(effect.freeze_charges == skill.effect_duration(SkillEffectData.Kind.FREEZE)
			and effect.reflect_charges == skill.effect_duration(SkillEffectData.Kind.REFLECT), "Special charges match data")
		_check(session.turns == skill.slot.threshold and session.correct_answers <= session.turns, "Skills do not generate answers")
	var lightning: BattleSession = _large_session(DR.skills["lightning"])
	_correct(lightning, 4)
	var bolt: BattleTurn = _cast(lightning, 0)
	_check(bolt.skills[0].enemy_damage == [2, 1, 1], "Lightning divides a fixed budget among living enemies")
	var fireball: BattleSession = _large_session(DR.skills["fireball"])
	_correct(fireball, 3)
	var target: int = fireball.target_slot()
	fireball.enemy_health[target] = 1
	_correct(fireball)
	var fire: BattleTurn = _cast(fireball, 0)
	_check(fire.skills[0].enemy_damage[target] == 0 and fire.skills[0].enemy_damage.has(2), "Manual fireball targets the next living enemy after a basic kill")
	var invalid: SkillData = DR.skills["fireball"].duplicate()
	invalid.effects = invalid.effects.duplicate()
	invalid.effects[0] = invalid.effects[0].duplicate()
	invalid.effects[0].power += 1
	_check(not invalid.validate().is_empty(), "Over-budget skill rejected")
	invalid.effects[0].power = 1
	_check(not invalid.validate().is_empty(), "Under-budget skill rejected too")


func _test_combos_and_shield() -> void:
	var session: BattleSession = _large_session(DR.skills["shield"])
	_correct(session, 2)
	_wrong(session)
	_check(session.charges == [2, 1, 0] and session.combo == 0, "Mistake preserves attack charge, charges support, resets only ult")
	_correct(session, 2)
	_check(session.offensive_skills_triggered == 0 and session.charges == [4, 1, 2], "Four total correct answers store attack across mistakes")
	_cast(session, 0)
	_wrong(session)
	_correct(session)
	var saved_hp: int = session.player_health
	var mistake: BattleTurn = _wrong(session)
	_check(mistake.skills.is_empty() and session.is_skill_ready(1), "Support counts separated errors without auto-rescue")
	var rescue: BattleTurn = _cast(session, 1)
	_check(rescue.skills[0].skill.id == "shield" and session.player_health == saved_hp - 1 and session.shield == 2,
		"Manual support applies after the triggering counter, ready for later errors")
	_check(session.charges[0] == 1 and session.charges[1] == 0, "Support neither resets nor fills attack")
	_correct(session, 4)
	_check(not session.is_skill_ready(2) and session.charges[2] == 4, "Four consecutive answers cannot ready the ultimate")
	_correct(session)
	_check(session.combo == 5 and session.charges[2] == 5, "Ult becomes ready after exactly five consecutive correct answers")
	_cast(session, 2)
	var ult_count: int = session.skills_triggered
	_correct(session, 5)
	_check(session.combo == 10 and session.is_skill_ready(2) and session.skills_triggered == ult_count,
		"Ult recharges on a continuing streak but waits for another explicit use")
	_cast(session, 2)
	_check(session.skills_triggered == ult_count + 1, "Recharged ultimate can be manually applied again")
	var lethal: BattleSession = _large_session(DR.skills["shield"])
	_wrong(lethal)
	_wrong(lethal)
	lethal.player_health = 1
	var saved: BattleTurn = _wrong(lethal)
	_check(lethal.player_health == 0 and saved.player_damage == 1 and lethal.is_finished(), "Charging support cannot automatically save a lethal third error")
	var healing: BattleSession = _large_session()
	_wrong(healing)
	_wrong(healing)
	_wrong(healing)
	var heal: BattleTurn = _cast(healing, 1)
	_check(heal.skills[0].healing == 2 and healing.player_health == 4, "Starter support heals even without a single correct answer")
	healing.shield = healing.config.max_shield
	_check(healing.player_health <= healing.config.player.max_health, "Healing never exceeds max HP")
	var both: BattleSession = _large_session()
	_correct(both, 11)
	var twelfth: BattleTurn = _correct(both)
	_check(twelfth.skills.is_empty() and both.charges == [4, 0, 5], "Several cards can remain ready without automatic use")
	var turns_before: int = both.turns
	_cast(both, 2)
	_cast(both, 0)
	_check(both.turns == turns_before and both.skills_triggered == 2, "Player chooses the order of ready cards without generating answers")


func _test_special_effects() -> void:
	var frozen: BattleSession = _large_session(DR.skills["ice"])
	_correct(frozen, 6)
	_cast(frozen, 2)
	var shield_before: int = frozen.shield
	var miss: BattleTurn = _wrong(frozen)
	_check(miss.counter_frozen and miss.player_damage == 0 and frozen.freeze_charges == 3, "Freeze cancels a counter and consumes one charge")
	_check(frozen.shield == shield_before and frozen.combo == 0 and frozen.charges[1] == 1, "Frozen mistake still counts, without spending shield")
	var guardian: BattleSession = _large_session(DR.skills["thorns"])
	_correct(guardian, 6)
	_cast(guardian, 2)
	guardian.shield = 1
	var reflected: BattleTurn = _wrong(guardian)
	_check(reflected.reflected_damage == 2 and reflected.player_damage == 0 and guardian.reflect_charges == 3, "Guardian retaliates through shield, consumes a charge")
	var advice: BattleSession = _large_session(DR.skills["renewal"])
	_wrong(advice)
	_wrong(advice)
	_wrong(advice)
	_cast(advice, 1)
	_check(advice.hint_visible and advice.hint_charges == 1, "Advice exposes two next answers")
	_correct(advice)
	_check(advice.hint_visible and advice.hint_charges == 0, "Second hint is available for the next question")
	_correct(advice)
	_check(not advice.hint_visible, "Hints expire after exactly two questions")
	var chain: BattleSession = _large_session(DR.skills["chain"])
	_correct(chain, 3)
	chain.enemy_health.assign([1, 1, 100])
	_correct(chain)
	var strike: BattleTurn = _cast(chain, 0)
	var effect: SkillActivation = strike.skills[0]
	_check(effect.enemy_damage.has(1) and chain.alive_count() == 1, "Ricochet executes weak targets and carries remaining damage")
	var single: BattleSession = _large_session(DR.skills["lightning"])
	_correct(single, 3)
	single.enemy_health.assign([0, 0, 100])
	single.options = [null, null, single.entry]
	_correct(single)
	var bolt: BattleTurn = _cast(single, 0)
	_check(bolt.skills[0].enemy_damage == [0, 0, 4], "Lightning concentrates its whole budget on a lone survivor")


func _test_ailments() -> void:
	for id: String in ["fireball", "poison"]:
		var skill: SkillData = DR.skills[id]
		var session: BattleSession = _large_session(skill)
		session.skills[2] = DR.skills["ice"] # Keep later ticks free of meteor applications.
		_correct(session, 4)
		var application: BattleTurn = _cast(session, 0)
		var effect: SkillActivation = application.skills[0]
		var affected: int = effect.applied_burn.find(true) if id == "fireball" else effect.applied_poison.find(true)
		_check(affected >= 0 and not application.burn_damage.has(1) and not application.poison_damage.has(1), "New ailment waits for the next answer: " + id)
		var duration: int = skill.effect_duration(SkillEffectData.Kind.BURN if id == "fireball" else SkillEffectData.Kind.POISON)
		for index: int in duration:
			var tick: BattleTurn = _correct(session)
			_check((tick.burn_damage[affected] if id == "fireball" else tick.poison_damage[affected]) == 1, "Ailment ticks once per answer: " + id)
		_check((session.enemy_burn_turns[affected] if id == "fireball" else session.enemy_poison_turns[affected]) == 0, "Ailment expires on schedule: " + id)
	var refreshed: BattleSession = _large_session()
	_correct(refreshed, 4)
	_cast(refreshed, 0)
	refreshed.charges[0] = 3
	var burning_slot: int = refreshed.enemy_burn_turns.find(2)
	var correct_slot: int = refreshed.options.find(refreshed.entry)
	var swap: LearningEntry = refreshed.options[burning_slot]
	refreshed.options[burning_slot] = refreshed.entry
	refreshed.options[correct_slot] = swap
	_correct(refreshed)
	_cast(refreshed, 0)
	var burns: Array[BattleStatusEffect] = refreshed.timed_statuses(burning_slot)
	_check(refreshed.enemy_burn_turns[burning_slot] == 2 and burns.size() == 2
		and burns[0].remaining == 1 and burns[1].remaining == 2,
		"Reapplication adds an independent burn, without extending the first instance")
	var combined: SkillData = DR.skills["fireball"].duplicate()
	var burn: SkillEffectData = DR.skill_effects["burn"].duplicate()
	burn.duration = 1
	burn.requires_wound = false
	var poison: SkillEffectData = DR.skill_effects["lasting_poison"].duplicate()
	poison.requires_wound = false
	combined.effects = [burn, poison]
	_check(combined.validate().is_empty(), "Combined ailments obey the same four-point budget")
	var replacement: BattleSession = _large_session()
	replacement.skills[0] = combined
	replacement.config.replenish_enemies = true
	replacement.config.defeat_target = 6
	var applied: SkillActivation = replacement._activate_skill(combined, 0, 1)
	var victim: int = applied.applied_burn.find(true)
	replacement.enemy_health[victim] = 1
	correct_slot = replacement.options.find(replacement.entry)
	if correct_slot == victim:
		var other: int = (victim + 1) % replacement.options.size()
		swap = replacement.options[other]
		replacement.options[other] = replacement.entry
		replacement.options[victim] = swap
	var death: BattleTurn = _correct(replacement)
	_check(death.burn_damage[victim] == 1 and death.poison_damage[victim] == 0 and death.defeated_slots.count(victim) == 1, "Burning kill cannot also be claimed as a poison kill")
	_check(replacement.kill_coins_earned == replacement.config.coins_per_enemy and replacement.enemy_generations[victim] == 1, "Periodic kill pays once and replaces the enemy")
	_check(replacement.enemy_burn_turns[victim] == 0 and replacement.enemy_poison_turns[victim] == 0, "Replacement never inherits the previous enemy's ailments")
	replacement.start(replacement.config, 2, 42)
	_check(not replacement.enemy_burn_turns.has(1) and not replacement.enemy_poison_turns.has(1), "Restart clears all ailments")


func _test_balance_simulation() -> void:
	# No support may sustain deliberate mistakes indefinitely; every starter helps a struggling player.
	for id: String in ["heal", "shield", "renewal"]:
		var session: BattleSession = _large_session(DR.skills[id])
		while not session.is_finished() and session.turns < 30:
			_wrong(session)
			_use_ready_cards(session)
		_check(session.state == Constants.BattleState.DEFEAT and session.turns > 5 and session.turns < 20,
			"Support extends survival but cannot farm infinite mistakes: " + id)
	var combinations: int = 0
	for attack: SkillData in DR.loadout_skills():
		if attack.slot.kind != Constants.SkillKind.ATTACK:
			continue
		for support: SkillData in DR.loadout_skills():
			if support.slot.kind != Constants.SkillKind.SUPPORT:
				continue
			for ultimate: SkillData in DR.loadout_skills():
				if ultimate.slot.kind != Constants.SkillKind.ULTIMATE:
					continue
				var battle: BattleSession = BattleSession.new()
				battle.start(DR.campaign.zones[0].levels[0].create_encounter(), 1, 42, [attack, support, ultimate], DR.player.skill_slots)
				# Even the defensive loadout must win within the basic-hit-only budget.
				var turn_budget: int = battle.config.victory_target() * 10
				while not battle.is_finished() and battle.turns < turn_budget:
					_correct(battle)
					_use_ready_cards(battle)
				_check(battle.state == Constants.BattleState.VICTORY and battle.turns >= 10 and battle.turns <= turn_budget,
					"Perfect-play pacing within bounds: %s/%s/%s" % [attack.id, support.id, ultimate.id])
				combinations += 1
	_check(combinations == 26 * 4 * 24, "All 2496 legal charged-card combinations simulated")


func _test_rewards() -> void:
	var zone: ZoneData = DR.campaign.zones[0]
	var perfect: BattleSession = _won_session(zone)
	_check(perfect.reward.stars == 3 and perfect.skills_triggered > 0, "Perfect battle yields three stars and combo bonuses")
	_check(perfect.reward.coins > zone.levels[0].encounter.base_coins, "Combo increases coin reward")
	var imperfect: BattleSession = _won_session(zone, 1)
	_check(imperfect.reward.stars == 3, "One mistake retains the third star when total accuracy is at least ninety percent")
	imperfect.turns = 10
	imperfect.correct_answers = 7
	_check(BattleBalance.reward(imperfect).stars == 2, "Exactly seventy percent earns two stars without any time requirement")
	imperfect.correct_answers = 9
	_check(BattleBalance.reward(imperfect).stars == 3, "Exactly ninety percent earns three stars even with a mistake")
	_check(imperfect.reward.coins > 0 and imperfect.reward.coins < perfect.reward.coins, "Mistakes lower but do not remove victory reward")
	var weak: BattleSession = _large_session(DR.skills["heal"])
	weak.state = Constants.BattleState.VICTORY
	weak.turns = 10
	weak.correct_answers = 5
	_check(BattleBalance.reward(weak).stars == 1, "Low-accuracy victory yields one star")
	var lost: BattleSession = _large_session(DR.skills["heal"])
	lost.start(lost.config, 1, 42)
	for index: int in 5:
		_wrong(lost)
	_check(lost.reward.stars == 0 and lost.reward.coins == 0, "Losing without damage earns nothing")
	var supported: BattleSession = _large_session()
	_wrong(supported)
	_wrong(supported)
	_wrong(supported)
	supported.state = Constants.BattleState.VICTORY
	_check(BattleBalance.reward(supported).combo_multiplier == 1.0, "Support activation does not increase coin multiplier")


func _test_profile_codec() -> void:
	var profile: CampaignProfile = CampaignProfile.new()
	profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	_check(profile.coins == 0 and profile.skill_slots == ["fireball", "heal", "meteor"], "Defaults come from campaign resource")
	_check(profile.owned_skills.size() == 3, "Only three starter skills owned")
	_check(profile.is_zone_unlocked(0, DR.campaign) and not profile.is_zone_unlocked(1, DR.campaign), "Only first zone starts unlocked")
	profile.coins = 123
	profile.stars["meadow"] = 3
	profile.owned_cosmetics.append("sword")
	profile.equipped_cosmetics[Constants.CosmeticSlot.HAND] = "sword"
	profile.owned_skills.append("ice")
	profile.skill_slots[2] = "ice"
	var saved: Dictionary = JSON.parse_string(JSON.stringify(profile.serialize()))
	var restored: CampaignProfile = CampaignProfile.new()
	restored.restore(saved, DR.campaign, DR.skills, DR.cosmetics)
	_check(restored.coins == 123 and restored.stars["meadow"] == 3, "Coins and stars survive JSON roundtrip")
	_check(restored.equipped_cosmetics[Constants.CosmeticSlot.HAND] == "sword" and restored.skill_slots[2] == "ice" and restored.owned_skills.has("ice"), "Clothes, skill ownership and slots survive roundtrip")
	restored.restore({"coins": -100, "stars": [], "owned_cosmetics": ["unknown"],
		"equipped_cosmetics": {"0": "sword"}, "skill_slots": ["unknown", null], "last_zone": 42},
		DR.campaign, DR.skills, DR.cosmetics)
	_check(restored.coins == 0 and restored.owned_cosmetics.is_empty() and restored.equipped_cosmetics.is_empty(), "Malformed or unknown save values are sanitized")
	_check(restored.skill_slots == ["fireball", "heal", "meteor"], "Invalid skill slots fall back independently")
	_check(not restored.is_zone_unlocked(-1, DR.campaign) and not restored.is_zone_unlocked(5, DR.campaign), "Invalid zone index rejected")
	restored.restore({"version": 1, "coins": 200, "stars": {"meadow": 3},
		"skill_slots": ["lightning", "heal", "shield"]}, DR.campaign, DR.skills, DR.cosmetics)
	_check(restored.coins == 200 and restored.stars["meadow"] == 3, "V1 migration preserves money and progress")
	_check(restored.skill_slots == ["lightning", "shield", "meteor"] and restored.owned_skills.has("lightning"), "V1 choices are rehomed and grandfathered, not all skills unlocked")
	restored.restore({"version": 2, "owned_skills": ["unknown"], "skill_slots": ["lightning", "meteor", "heal"]}, DR.campaign, DR.skills, DR.cosmetics)
	_check(restored.skill_slots == ["fireball", "heal", "meteor"], "Unowned or wrong-type saved skills rejected")
	restored.restore({"version": 2, "coins": 72, "stars": {"meadow": 3, "pastures": 2},
		"owned_skills": ["ice"], "skill_slots": ["fireball", "heal", "ice"], "last_zone": "pastures"},
		DR.campaign, DR.skills, DR.cosmetics)
	_check(restored.last_zone == "robots" and restored.last_level == "pastures", "V2 last zone migrates to first lesson")
	_check(restored.stars.get("pastures", 0) == 2 and restored.stars.get("forest_boss", 0) == 0 and restored.owned_skills.has("ice"), "V3 retains old progress and purchases without granting new lessons")


func _test_shop_and_loadout() -> void:
	_fresh_profile()
	SB.cosmetic_purchase_requested.emit("farmer_hat")
	_check(PD.profile.coins == 0 and PD.profile.owned_cosmetics.is_empty(), "Cannot buy with insufficient coins")
	PD.profile.coins = 100
	SB.cosmetic_purchase_requested.emit("farmer_hat")
	_check(PD.profile.coins == 60 and PD.profile.owned_cosmetics == ["farmer_hat"], "Purchase debits exact price once")
	SB.cosmetic_purchase_requested.emit("farmer_hat")
	_check(PD.profile.coins == 60, "Duplicate purchase does not charge twice")
	_check(PD.profile.equipped_cosmetics[Constants.CosmeticSlot.HEAD] == "farmer_hat", "Purchase auto-equips cosmetic")
	SB.cosmetic_unequip_requested.emit(Constants.CosmeticSlot.HEAD)
	_check(PD.profile.equipped_cosmetics.is_empty(), "Can remove equipped cosmetic")
	SB.cosmetic_equip_requested.emit("sword")
	_check(PD.profile.equipped_cosmetics.is_empty(), "Unowned cosmetic cannot be equipped")
	SB.cosmetic_equip_requested.emit("farmer_hat")
	_check(PD.profile.equipped_cosmetics[Constants.CosmeticSlot.HEAD] == "farmer_hat", "Owned cosmetic can be re-equipped for free")
	SB.skill_equip_requested.emit(0, "lightning")
	_check(PD.profile.skill_slots[0] == "fireball", "Cannot equip an unowned skill")
	SB.skill_purchase_requested.emit("lightning")
	_check(PD.profile.coins == 15 and PD.profile.skill_slots[0] == "lightning", "Skill purchase pays exact price and auto-equips matching slot")
	SB.skill_purchase_requested.emit("lightning")
	_check(PD.profile.coins == 15, "Skill purchase cannot charge twice")
	SB.skill_purchase_requested.emit("shield")
	_check(not PD.profile.owned_skills.has("shield"), "Skill purchase checks wallet")
	PD.profile.coins = 1000
	SB.skill_purchase_requested.emit("ice")
	_check(PD.profile.owned_skills.has("ice") and PD.profile.coins == 910, "Legacy common skills retain their coin purchase without cumulative-star gates")
	PD.profile.stars["meadow"] = 3
	for lesson: CampaignLevelData in DR.campaign.all_levels():
		PD.profile.stars[lesson.id] = 3
	PD.profile.coins = 100000
	for skill: SkillData in DR.loadout_skills():
		SB.skill_purchase_requested.emit(skill.id)
		SB.skill_equip_requested.emit(skill.slot.kind, skill.id)
		_check(PD.loadout()[skill.slot.kind] == skill, "Can buy and equip eligible skill: " + skill.id)
	var before: Array[String] = PD.profile.skill_slots.duplicate()
	var wallet_before: int = PD.profile.coins
	SB.skill_purchase_requested.emit("forest_spores")
	SB.skill_equip_requested.emit(0, "forest_spores")
	_check(PD.profile.coins == wallet_before and not PD.profile.owned_skills.has("forest_spores")
		and PD.profile.skill_slots == before, "A combat-only skill cannot be purchased or equipped as a loadout item")
	SB.skill_equip_requested.emit(-1, "fireball")
	SB.skill_equip_requested.emit(3, "fireball")
	SB.skill_equip_requested.emit(0, "missing")
	SB.skill_equip_requested.emit(0, "heal")
	SB.skill_equip_requested.emit(1, "meteor")
	_check(PD.profile.skill_slots == before, "Invalid skill selection is ignored")
	var rig: PandaRig = load("res://components/rigs/panda_rig.tscn").instantiate()
	add_child(rig)
	_check(rig.head_item.texture == DR.cosmetics["farmer_hat"].texture and not rig.left_ear.visible, "Rig renders hat and hides ears")
	_check(DR.player.attack == 5 and DR.player.max_health == 5, "Equipment never mutates shared base damage or health")
	rig.queue_free()


func _test_campaign_progress() -> void:
	_fresh_profile()
	_check(not PD.select_level("pastures"), "Cannot enter locked location")
	var imperfect: BattleSession = _won_session(DR.campaign.zones[0], 1)
	_check(PD.complete_battle(imperfect, "meadow"), "Completed battle grants rewards")
	_check(not PD.profile.is_zone_unlocked(1, DR.campaign), "Two stars do not unlock next zone")
	_check(PD.profile.is_level_unlocked("forest_adjectives", DR.campaign), "Imperfect victory opens next lesson")
	var coins: int = PD.profile.coins
	_check(not PD.complete_battle(imperfect, "meadow") and PD.profile.coins == coins, "Same result cannot be claimed twice")
	for lesson: CampaignLevelData in DR.campaign.all_levels():
		_check(PD.select_level(lesson.id), "Unlocked lesson is selectable: " + lesson.id)
		var session: BattleSession = _won_level(lesson)
		_check(PD.complete_battle(session, lesson.id), "Lesson completion recorded: " + lesson.id)
		_check(PD.profile.stars[lesson.id] == 3, "Best star rating recorded")
	var replay: BattleSession = _won_session(DR.campaign.zones[0], 1)
	coins = PD.profile.coins
	PD.complete_battle(replay, "meadow")
	_check(PD.profile.stars["meadow"] == 3 and PD.profile.coins > coins, "Replay earns coins without lowering best stars")
	_check(DR.cosmetics["farmer_hat"].price == 40
		and DR.skills["lightning"].effect_power(SkillEffectData.Kind.DAMAGE) == 4, "Shared content resources remain unchanged")


func _test_star_gates() -> void:
	var profile: CampaignProfile = CampaignProfile.new()
	profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	var forest: ZoneData = DR.campaign.zones[0]
	profile.stars[forest.levels[0].id] = 0
	_check(not profile.is_level_unlocked(forest.levels[1].id, DR.campaign), "A loss does not open next lesson")
	for lesson: CampaignLevelData in forest.levels:
		_check(profile.is_level_unlocked(lesson.id, DR.campaign), "One-star wins advance throughout a zone: " + lesson.id)
		profile.stars[lesson.id] = 1
	_check(profile.completed_levels(forest) == 7 and profile.is_zone_unlocked(1, DR.campaign), "Seven one-star wins, including the boss, open the next zone")
	for index: int in 2:
		profile.stars[forest.levels[index].id] = 2
	_check(profile.stars[forest.levels[0].id] == 2 and profile.stars[forest.levels[1].id] == 2
		and profile.is_zone_unlocked(1, DR.campaign), "Two-star replays are optional, not a zone gate")
	profile.stars[forest.levels[4].id] = 2
	_check(profile.stars[forest.levels[4].id] == 2 and profile.is_zone_unlocked(1, DR.campaign), "Replays preserve access without spending ratings")
	_check(profile.is_level_unlocked("pastures", DR.campaign) and not profile.is_level_unlocked("robots_adjectives", DR.campaign),
		"New zone starts its own one-star lesson progression")
	var restored: CampaignProfile = CampaignProfile.new()
	restored.restore(profile.serialize(), DR.campaign, DR.skills, DR.cosmetics)
	_check(restored.is_zone_unlocked(1, DR.campaign), "Zone gate survives save restore")
	profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	for lesson: CampaignLevelData in forest.levels.slice(0, 5):
		profile.stars[lesson.id] = 2
	_check(profile.completed_levels(forest) == 5 and not profile.is_zone_unlocked(1, DR.campaign),
		"High ratings cannot skip an unfinished lesson or boss")
	_check(not profile.is_level_unlocked("pastures", DR.campaign), "First lesson in a new zone stays locked until all earlier lessons are complete")
	for zone_index: int in range(1, DR.campaign.zones.size()):
		profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
		for previous: int in zone_index:
			for lesson: CampaignLevelData in DR.campaign.zones[previous].levels:
				profile.stars[lesson.id] = 3
		_check(profile.is_zone_unlocked(zone_index, DR.campaign), "Completing every earlier level opens zone: %d" % zone_index)
		for previous: int in zone_index:
			for lesson: CampaignLevelData in DR.campaign.zones[previous].levels:
				profile.stars[lesson.id] = 0
				_check(not profile.is_zone_unlocked(zone_index, DR.campaign), "Every earlier lesson is mandatory, including bosses: " + lesson.id)
				_check(not profile.is_level_unlocked(DR.campaign.zones[zone_index].levels[0].id, DR.campaign),
					"No new lesson can bypass an earlier gap: " + lesson.id)
				profile.stars[lesson.id] = 1
				_check(profile.is_zone_unlocked(zone_index, DR.campaign), "One star is enough to fill an earlier gap: " + lesson.id)
				profile.stars[lesson.id] = 3
	profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	for zone_index: int in DR.campaign.zones.size():
		_check(profile.is_zone_unlocked(zone_index, DR.campaign), "Entire campaign is reachable with one-star results")
		for lesson: CampaignLevelData in DR.campaign.zones[zone_index].levels:
			_check(profile.is_level_unlocked(lesson.id, DR.campaign), "No perfect results required: " + lesson.id)
			profile.stars[lesson.id] = 1
	profile.restore({"stars": {"pastures": 2}}, DR.campaign, DR.skills, DR.cosmetics)
	_check(not profile.is_level_unlocked("pastures", DR.campaign) and profile.stars["pastures"] == 2,
		"Legacy results are preserved but cannot bypass a locked zone")
	_check(not profile.is_level_unlocked("robots_adjectives", DR.campaign) and not profile.is_level_unlocked("unknown", DR.campaign),
		"Legacy access does not bypass gate for unplayed lessons or unknown ids")


func _test_progress_display() -> void:
	var progress: BattleProgress = BattleProgress.new()
	add_child(progress)
	progress.configure(8, false)
	_check(progress.total == 8 and progress.completed == 0 and progress.get_child_count() == 0,
		"Progress draws points without a text caption")
	progress.set_progress(3)
	_check(progress.completed == 3, "Three defeats complete three points")
	progress.configure(9, false, true, PackedInt32Array([3, 6]))
	progress.set_progress(3, 0, true)
	_check(progress.choices_after == PackedInt32Array([3, 6]) and progress.choosing_challenge,
		"Choice stages appear after the third and sixth pack and show the current choice")
	progress.set_progress(3, 1)
	_check(progress.choices_made == 1 and not progress.choosing_challenge, "Either decision completes the choice stage")
	progress.set_progress(10)
	_check(progress.completed == 9, "Multi-kill cannot overflow progress bar")
	progress.configure(8, true)
	_check(progress.completed == 0 and progress.choices_made == 0 and progress.choices_after.is_empty(), "Restart clears pack and choice progress")
	progress.queue_free()


func _test_panda_status() -> void:
	var data: PandaStatusData = PandaStatusData.new()
	data.health = 7
	data.max_health = 12
	data.attack = 9
	data.defense = 3
	data.coins = 123
	var view: PandaStatus = load("res://components/ui/panda_status/panda_status.tscn").instantiate()
	view.data = data
	add_child(view)
	_check(view.get_node("%HealthValue").text == "7/12"
		and view.get_node("%AttackValue").text == "9"
		and view.get_node("%DefenseValue").text == "3"
		and view.get_node("%CoinsValue").text == "123"
		and not view.has_node("WalletPanel/Wallet/Stars"),
		"The reusable panda block renders only the values supplied by its resource")
	_check(view.get_child_count() == 2 and view.get_node("StatsPanel") is Backplate
		and view.get_node("WalletPanel") is Backplate
		and view.get_node("StatsPanel/Stats") is HBoxContainer
		and view.get_node("WalletPanel/Wallet") is HBoxContainer,
		"Stats and resources have separate sibling backplates in one horizontal row")
	data.health = 0
	_check(view.get_node("%HealthValue").text == "0/12",
		"The numeric HP fraction reacts to resource changes, including defeat")
	view.show_current_health = false
	_check(view.health_value.text == "12" and view.health_row.tooltip_text == "Максимальное здоровье",
		"Map-style health shows only the maximum, even when the supplied current HP is zero")
	data.max_health = 14
	_check(view.health_value.text == "14", "Maximum-only health reacts to changes in the supplied HP capacity")
	data.max_health = 12
	view.show_current_health = true
	_check(view.health_value.text == "0/12", "The current/max display remains available without changing battle data")
	var replacement: PandaStatusData = data.duplicate()
	replacement.health = 5
	view.data = replacement
	data.health = 2
	_check(view.get_node("%HealthValue").text == "5/12"
		and not data.changed.is_connected(view._render),
		"Replacing the resource disconnects the old snapshot and renders the new one")
	view.data = null
	_check(view.get_node("%HealthValue").text == "—",
		"An unbound panda view never invents gameplay stats")
	view.queue_free()


func _test_reward_messages() -> void:
	_fresh_profile()
	var forest: ZoneData = DR.campaign.zones[0]
	for index: int in 3:
		PD.profile.stars[forest.levels[index].id] = 2
	PD.profile.stars[forest.levels[3].id] = 1
	var session: BattleSession = _won_level(forest.levels[4])
	var access: Array[bool] = _zone_access()
	var data: Dictionary = BattleText.result(session, DR.campaign, PD.profile, access)
	_check(not data.detail.contains("Фабрика роботов") and data.detail == "Следующая локация открыта!",
		"Reaching star threshold without completing every lesson does not announce a new zone")
	_fresh_profile()
	for index: int in 6:
		PD.profile.stars[forest.levels[index].id] = 2 if index < 3 else 1
	session = _won_level(forest.levels.back())
	session.reward.stars = 1
	access = _zone_access()
	data = BattleText.result(session, DR.campaign, PD.profile, access)
	_check(data.detail.contains("Фабрика роботов"), "The last mandatory level opens and announces the zone at exact star threshold")
	_check(PD.profile.stars.get("forest_boss", 0) == 0, "Projected unlock never mutates saved progress")
	PD.complete_battle(session, session.config.id)
	data = BattleText.result(session, DR.campaign, PD.profile, access)
	_check(data.detail.contains("Фабрика роботов") and PD.profile.stars["forest_boss"] == 1
		and PD.profile.completed_levels(forest) == forest.levels.size(),
		"Unlock announcement does not depend on reward listener order")
	_fresh_profile()
	session = _won_level(forest.levels[0])
	session.reward.stars = 1
	access = _zone_access()
	data = BattleText.result(session, DR.campaign, PD.profile, access)
	_check(data.detail == "Следующая локация открыта!", "One-star result promises ordinary advancement")
	for lesson: CampaignLevelData in forest.levels.slice(0, 6):
		PD.profile.stars[lesson.id] = 1
	session = _won_level(forest.levels.back())
	session.reward.stars = 1
	access = _zone_access()
	data = BattleText.result(session, DR.campaign, PD.profile, access)
	_check(data.detail.contains("Фабрика роботов"), "Boss victory after six one-star lessons opens the next zone without extra stars")
	# Once every level has a star, an ordinary replay does not announce a second opening.
	PD.complete_battle(session, session.config.id)
	PD.profile.stars[forest.levels[0].id] = 2
	PD.profile.stars[forest.levels[1].id] = 2
	session = _won_level(forest.levels[2])
	session.reward.stars = 2
	access = _zone_access()
	data = BattleText.result(session, DR.campaign, PD.profile, access)
	_check(not data.detail.contains("Открыта зона"), "A replay cannot announce the same zone opening again")
	PD.profile.restore({"stars": {"pastures": 1}}, DR.campaign, DR.skills, DR.cosmetics)
	session = _won_level(DR.campaign.zones[1].levels[0])
	access = _zone_access()
	data = BattleText.result(session, DR.campaign, PD.profile, access)
	_check(not data.detail.contains("Следующая локация открыта"), "Legacy replay below zone gate does not promise a locked lesson")
	PD.profile.stars["forest_boss"] = 1
	session = _won_level(forest.levels.back())
	access = _zone_access()
	data = BattleText.result(session, DR.campaign, PD.profile, access)
	_check(not data.detail.contains("Зона пройдена") and data.detail.contains("все предыдущие уровни"),
		"Legacy boss replay cannot claim the whole zone is completed while earlier lessons are missing")


func _zone_access() -> Array[bool]:
	var access: Array[bool] = []
	for index: int in DR.campaign.zones.size():
		access.append(PD.profile.is_zone_unlocked(index, DR.campaign))
	return access


func _test_save_roundtrip() -> void:
	var original_path: String = SD.save_path
	var path: String = "user://campaign_test_%d.json" % OS.get_process_id()
	SD.save_path = path
	SD.enabled = true
	_check(SD.save_data(PD.profile.serialize()) == OK, "Save writes atomically")
	var data: Dictionary = SD.load_data()
	_check(data.get("coins") == PD.profile.coins, "Save reloads coin balance")
	_check(data.get("version") == ProfileUtils.SAVE_VERSION and not data.is_empty(), "Current save version is accepted by the file loader")
	_check(data.get("last_level") == PD.profile.last_level, "Last location survives saving and loading from disk")
	var restored: CampaignProfile = CampaignProfile.new()
	restored.restore(data, DR.campaign, DR.skills, DR.cosmetics)
	_check(restored.stars == PD.profile.stars and restored.owned_skills == PD.profile.owned_skills,
		"Current save reloads progress and purchased skills, not a fresh profile")
	SD.save_data(PD.profile.serialize())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("corrupt")
	file.close()
	_check(not SD.load_data().is_empty(), "Corrupt primary recovers backup")
	SD.enabled = false
	SD.save_path = original_path
	for suffix: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _test_navigation() -> void:
	_fresh_profile()
	var map: Node = load(Constants.MAP_SCENE).instantiate()
	var island_count: int = 0
	var marker_count: int = 0
	for child: Node in map.get_node("MapWorld").get_children():
		if child is MapIsland:
			island_count += 1
			marker_count += child.points.size()
			_check(child.points.size() == 7 and child.validate_points().is_empty(), "Each authored island contains seven typed level points")
	_check(marker_count == 35 and island_count == 5,
		"All thirty-five positions and level references are authored in five island arrays before ready")
	_check(map.get_node("UI").scene_file_path == "res://components/ui/map_ui.tscn"
		and not map.has_node("CanvasLayer") and not map.has_node("MenuLayer") and not map.has_node("DialogManager"),
		"The map contains one UI scene instance instead of an inline interface")
	var panda: MapPanda = map.get_node("MapWorld/PandaAnchor")
	_check(is_equal_approx(panda.travel_duration, 0.5) and is_equal_approx(panda.max_travel_duration, 1.0),
		"Map trips scale with distance between a 0.5-second minimum and 1-second maximum")
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await get_tree().process_frame
	var view: Control = map.get_node("UI/MapCanvas")
	var markers: Array[LevelMarker] = []
	for island: MapIsland in map.map_canvas._islands:
		markers.append_array(island._markers)
	var map_dialogs: DialogManager = map.dialog_manager
	_check(map.ui.panda_status.scene_file_path == "res://components/ui/panda_status/panda_status.tscn"
		and map.ui.panda_status.data == map.ui.panda_data and not view.has_node("WalletPanel"),
		"The map uses the common resource-driven panda block, not a second wallet")
	_check(not map.ui.panda_status.show_current_health
		and map.ui.panda_status.health_value.text == str(map.ui.panda_data.max_health),
		"The actual map header displays maximum panda HP as one number, not a current/max fraction")
	_check(markers.size() == 35 and not map.map_ui.is_level_preview_visible() and not map_dialogs.is_open,
		"One map renders thirty-five anonymous points, with no card initially")
	_check(map.menu_button.visible and not map.ui.has_node("MenuLayer")
		and map.menu_button.get_parent() == map.ui.actions,
		"Menu stays in the minimal base action row beside map-owned shop and codex buttons")
	for button: Button in map.ui.actions.get_children():
		_check(button.visible and button.text.is_empty() and button.icon != null
			and button.custom_minimum_size == Vector2(96, 96) and not button.tooltip_text.is_empty(),
			"Map actions are compact icon-only buttons with tooltips: " + button.name)
	map.menu_button.pressed.emit()
	var pause: BaseDialog = map_dialogs.current_dialog
	_check(pause != null and get_tree().paused
		and not pause.get_node("Panel/Content/RestartButton").visible
		and not pause.get_node("Panel/Content/MapButton").visible,
		"The map menu opens shared pause settings without battle-only actions")
	pause.get_node("Panel/Content/ResumeButton").pressed.emit()
	_check(not map_dialogs.is_open and not get_tree().paused, "Map menu resumes without leaving a modal")
	_check(not markers[1].disabled and not PD.profile.is_level_unlocked(markers[1].level.id, DR.campaign),
		"Locked points can be previewed without launching a battle")
	for child: Node in map.get_node("MapWorld").get_children():
		if child is MapIsland:
			var unlocked: bool = PD.profile.is_zone_unlocked(DR.campaign.zones.find(child.zone), DR.campaign)
			_check(child.get_node("ZoneName/Name").text == (child.zone.display_name if unlocked else Constants.HIDDEN_MAP_TITLE),
				"Map labels reveal island names only after unlocking: " + child.zone.id)
	map._on_level_selected(markers[1].level.id)
	var preview: MapLevelCard = map.map_ui.level_card
	var card: Control = preview.get_node("LevelCard")
	_check(preview.scene_file_path == "res://components/ui/level_card/level_card.tscn"
		and map.map_ui.is_level_preview_visible() and map_dialogs.dialog_root.get_child_count() == 0
		and not map_dialogs.is_open and not get_tree().paused,
		"A composed level card belongs to MapUI and never opens a modal or pauses the map")
	_check(card.get_node("Content/Heading/LevelTitle").text == Constants.HIDDEN_MAP_TITLE
		and card.get_node("Content/LevelDescription").text.is_empty()
		and not card.get_node("Content/TopicTags").visible
		and not card.get_node("Content/BestStars").visible
		and card.get_node("Content/PlayButton").disabled,
		"Locked lesson cards show question marks and a gate, not future learning content")
	card.get_node("Content/PlayButton").pressed.emit()
	_check(map.map_ui.is_level_preview_visible() and not map_dialogs.is_open and get_tree().current_scene == map,
		"Even a direct Play signal cannot start a locked lesson")
	SB.shop_requested.emit()
	map.open_pause()
	_check(not map.map_ui.is_level_preview_visible() and map_dialogs.current_dialog.name == "ShopDialog"
		and map_dialogs.dialog_root.get_child_count() == 1 and get_tree().paused,
		"The shop can replace an inline preview, while pause cannot stack a second real modal")
	map_dialogs.current_dialog.close_dialog({})
	_check(not map_dialogs.is_open and not get_tree().paused and map_dialogs.dialog_root.get_child_count() == 0,
		"Closing the shop removes its modal and restores the map pause state")
	map._on_level_selected(markers[3].level.id)
	_check(not card.get_node("Content/UnlockLabel").text.contains(markers[2].level.display_name),
		"Prerequisite hints do not leak the names of other locked lessons")
	preview.close_button.pressed.emit()
	_check(not map_dialogs.is_open and map_dialogs.dialog_root.get_child_count() == 0,
		"Map starts without instantiated shop or loadout dialogs")
	SB.shop_requested.emit()
	var shop: BaseDialog = map_dialogs.current_dialog
	_check(shop != null and shop.name == "ShopDialog" and get_tree().paused,
		"Shop is created as a modal and pauses the map")
	_check(shop.get_node("%ItemGroups").get_child_count() == 6 and shop._buttons.size() == DR.cosmetics.size(),
		"Shop registers all equipment in explicit common and location groups")
	SB.loadout_requested.emit()
	map.open_pause()
	_check(map_dialogs.current_dialog == shop and map_dialogs.dialog_root.get_child_count() == 1,
		"Shop cannot be stacked with skills or pause")
	shop.get_node("Panel/Content/Header/CloseButton").pressed.emit()
	_check(not map_dialogs.is_open and not get_tree().paused and map_dialogs.dialog_root.get_child_count() == 0,
		"Closing shop removes its modal and resumes the map")
	SB.loadout_requested.emit()
	var loadout: BaseDialog = map_dialogs.current_dialog
	_check(loadout != null and loadout.name == "LoadoutDialog" and get_tree().paused,
		"Loadout is created through the same modal manager")
	_check(loadout.get_node("%LoadoutPanel").visible and not loadout.get_node("%Equipment").visible
		and loadout.get_node("%LoadoutPanel")._buttons.size() == 4
		and loadout.get_node("%LoadoutPanel")._selected_slot == -1
		and loadout.get_node("%LoadoutPanel").get_node("%SkillGroups").get_child_count() == 6,
		"The skills shortcut starts at the first ordinary-attack row in the shared shop")
	loadout.get_node("%LoadoutPanel").slots[0].pressed.emit()
	_check(loadout.get_node("%LoadoutPanel")._buttons.size() == 26
		and loadout.get_node("%LoadoutPanel").slots[0].slot_name.text == "Навык",
		"The next row is Skill and still exposes all charged attack options")
	loadout.get_node("Panel/Content/Header/CloseButton").pressed.emit()
	_check(not map_dialogs.is_open and not get_tree().paused,
		"Closing loadout restores the previous pause state")
	for lesson: CampaignLevelData in DR.campaign.zones[0].levels.slice(0, 5):
		PD.profile.stars[lesson.id] = 2
	SB.profile_changed.emit()
	_check(markers[0].rating.value == 2 and markers[0].star_panel.visible,
		"Each available point shows its saved star rating directly on the map")
	var panda_before: Vector2 = map.get_node("MapWorld/PandaAnchor").position
	map._on_level_selected(DR.campaign.zones[1].levels[0].id)
	_check(not card.get_node("Content/PlayButton").visible
		and card.get_node("Content/UnlockLabel").text.contains("5/7")
		and card.get_node("Content/UnlockLabel").text.contains("Живой лес"),
		"Card explains missing levels regardless of high ratings on completed levels")
	_check(map.get_node("MapWorld/PandaAnchor").position == panda_before and not map._travelling,
		"A locked zone never starts panda travel")
	_check(not markers[7].visible and map.get_node("MapWorld/Robots").self_modulate == Color.BLACK,
		"Locked island art is an opaque silhouette with no marker spoilers")
	_check(card.get_node("Content/Heading/LevelTitle").text == Constants.HIDDEN_MAP_TITLE,
		"Tapping a locked island does not reveal its name in the gate card")
	_check(not PD.select_level("pastures"), "Direct level requests cannot bypass incomplete earlier zones")
	card.get_node("Content/PlayButton").pressed.emit()
	_check(get_tree().current_scene == map, "Play guard rejects a zone with enough stars but unfinished levels")
	preview.close_button.pressed.emit()
	for lesson: CampaignLevelData in DR.campaign.zones[0].levels:
		PD.profile.stars[lesson.id] = 1
	SB.profile_changed.emit()
	map._on_level_selected(DR.campaign.zones[2].levels[0].id)
	_check(card.get_node("Content/UnlockLabel").text.contains(DR.campaign.zones[1].display_name)
		and card.get_node("Content/UnlockLabel").text.contains("0/7"),
		"A later island gate names the already opened but unfinished prerequisite zone")
	PD.profile.stars[DR.campaign.zones[0].levels[0].id] = 3
	PD.profile.stars[DR.campaign.zones[0].levels[1].id] = 2
	SB.profile_changed.emit()
	_check(map.get_node("MapWorld/Robots/ZoneName/Name").text == DR.campaign.zones[1].display_name,
		"Unlocking an island immediately reveals its real map label")
	preview.close_button.pressed.emit()
	map._selected = markers[7].level
	map._show_card()
	_check(card.get_node("Content/Heading/LevelTitle").text == markers[7].level.display_name
		and card.get_node("Content/LevelDescription").text == markers[7].level.description
		and card.get_node("Content/TopicTags").visible,
		"Unlocked lessons reveal their authored name, description and topic tags")
	PD.profile.stars[markers[7].level.id] = 2
	SB.profile_changed.emit()
	_check(card.get_node("Content/BestStars").value == 2,
		"The inline level card refreshes saved results while open")
	preview.close_button.pressed.emit()
	_fresh_profile()
	SB.profile_changed.emit()
	markers[0].pressed.emit()
	var arrived: bool = await _wait_for(func() -> bool: return map.map_ui.is_level_preview_visible() and not map._travelling)
	_check(arrived and get_tree().current_scene == map, "Arrival opens a card instead of starting combat")
	if not arrived:
		return
	_check(card.get_node("Content/LevelDescription").text == markers[0].level.description
		and card.get_node("Content/BestStars").value == 0
		and card.get_node("Content/TopicTags").get_child_count() == 2,
		"Level card contains authored description, separate tags and the saved star rating without stat advice")
	card.get_node("Content/PlayButton").pressed.emit()
	_check(not map.map_ui.is_level_preview_visible() and not map_dialogs.is_open and not get_tree().paused,
		"Play hides the inline card before requesting battle, without changing modal or pause state")
	var map_id: int = map.get_instance_id()
	await _wait_for(func() -> bool:
		return get_tree().current_scene != null and get_tree().current_scene.get_instance_id() != map_id)
	var level: Node = get_tree().current_scene
	_check(level != null and level.name == "BattleLevel", "Map choice loads battle scene")
	if level == null or level.name != "BattleLevel":
		return
	_check(level.ui.panda_status.scene_file_path == "res://components/ui/panda_status/panda_status.tscn"
		and level.ui.panda_status.data == level.ui.panda_data
		and not level.ui.has_node("PlayerPanel")
		and not level.ui.has_node("StatsPanel")
		and not level.ui.has_node("Resources"),
		"Battle reuses the same panda block without a portrait or duplicate stats and wallet")
	SB.player_health_presented.emit(level.battle.player.max_health - 1)
	SB.profile_changed.emit()
	_check(level.ui.panda_data.health == level.battle.player.max_health - 1,
		"Profile wallet updates never reset combat HP to full")
	_check(level.menu_button.visible and not level.ui.has_node("MenuLayer")
		and not level.ui.has_node("BattleHud")
		and level.ui.actions.get_parent() == level.ui
		and level.ui.question_panel.get_parent().get_parent() == level.ui.get_node("%Header")
		and level.ui.panda_status.get_parent() == level.ui,
		"Battle owns its centered question grid and independent wallet separately from the base menu controls")
	_check(level.ui.actions.get_child_count() == 1 and level.menu_button.visible
		and not level.ui.has_node("Actions/ShopButton") and not level.ui.has_node("Actions/CodexButton"),
		"Battle contains only its menu, not hidden map buttons or a map/battle display mode")
	var quick: BattleData = level.battle.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	quick.approach_duration = 0.01
	quick.impact_duration = 0.01
	quick.return_duration = 0.01
	quick.feedback_duration = 0.01
	quick.skill_duration = 0.01
	quick.ultimate_duration = 0.01
	quick.status_tick_duration = 0.01
	var controller: BattleLevel = level
	controller.start(quick, PD.loadout(), DR.player.skill_slots)
	var safety: int = 0
	var basic_budget: int = 0
	for pack_size: int in quick.waves.sizes:
		basic_budget += pack_size * 5
	while not controller.session.is_finished() and safety < basic_budget:
		SB.answer_selected.emit(controller.session.options.find(controller.session.entry))
		await _wait_for(func() -> bool: return controller.session.state != Constants.BattleState.RESOLVING)
		for slot: int in controller.session.skills.size():
			if controller.session.can_use_skill(slot):
				SB.skill_use_requested.emit(slot)
			await _wait_for(func() -> bool: return controller.session.state != Constants.BattleState.RESOLVING)
		safety += 1
	_check(controller.session.state == Constants.BattleState.VICTORY, "Campaign battle completes through real animations and skills")
	_check(PD.profile.coins > 0 and PD.profile.stars.get("meadow", 0) == 3, "Animated result is credited to persistent profile")
	level.dialog_manager.current_dialog.get_node("%PauseButton").pressed.emit()
	_check(get_tree().paused, "On-screen menu can pause even over the result screen")
	var manager: DialogManager = level.dialog_manager
	manager.dialog_root.get_child(0).get_node("Panel/Content/MapButton").pressed.emit()
	_check(not get_tree().paused, "Mobile map exit closes the pause")
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	map = get_tree().current_scene
	_check(map != null and map.name == "WorldMap", "Result returns to map")
	if map != null and map.name == "WorldMap":
		view = map.get_node("UI/MapCanvas")
		_check(PD.profile.is_level_unlocked(DR.campaign.zones[0].levels[1].id, DR.campaign), "Next lesson unlocked on returned map")
		_check(map.ui.panda_data.coins == PD.profile.coins
			and not map.ui.panda_status.has_node("WalletPanel/Wallet/Stars"), "Returned map shows updated coins without a cumulative-star counter")
		_check(map.menu_button.visible, "Returned map keeps the shared menu visible beside map actions")
		map.queue_free()
		await get_tree().process_frame
