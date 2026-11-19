extends Node

# --- Constants ---

const ORDINARY: Array[String] = ["basic_attack", "magic_projectile", "poison_needle", "weakening_strike"]

# --- State ---

var _checks: int = 0
var _failures: int = 0

# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile to protect real progress.")
		get_tree().quit(1)
		return
	_run.call_deferred()

# --- Private ---

func _run() -> void:
	for zone: ZoneData in DR.campaign.zones:
		for archetype: int in 4:
			var wins: Array[int] = [0, 0]
			var turns: Array[int] = [0, 0]
			for boss: bool in [false, true]:
				for mistakes: int in 2:
					for seed_value: int in 4:
						var session: BattleSession = _simulate(zone, archetype, boss, mistakes > 0, seed_value)
						wins[mistakes] += int(session.state == Constants.BattleState.VICTORY)
						turns[mistakes] += session.turns
						_check(session.is_finished() and session.choices_made == 0 and session.challenges_taken == 0,
							"A complete encounter terminates without inter-wave choices: " + zone.id)
						if mistakes == 0:
							_check(session.state == Constants.BattleState.VICTORY,
								"Every archetype can clear the full roster and all three boss forms: " + zone.id)
			print("Balance %s archetype=%d: perfect %d/8 wins, %.1f answers; every-fifth-error %d/8 wins, %.1f answers" % [
				zone.id, archetype, wins[0], turns[0] / 8.0, wins[1], turns[1] / 8.0])
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Redesign balance: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _simulate(zone: ZoneData, archetype: int, boss: bool, mistakes: bool, seed_value: int) -> BattleSession:
	var profile: StateFixture = StateFixture.new()
	profile.restore({}, DR.campaign, DR.skills, DR.items)
	for index: int in [archetype, 4 if archetype == 0 else (6 if archetype == 3 else 5)]:
		var item: ItemData = zone.levels[index].two_star_unlocks[0] as ItemData
		profile.campaign.owned_item_ids.append(item.id)
		profile.player.equipment_slot_for_kind(item.slot).item_id = item.id
	var attack: SkillData = zone.levels[archetype].three_star_unlocks[0] as SkillData
	var ultimate: SkillData = zone.levels[4 if archetype == 0 else (6 if archetype == 3 else 5)].three_star_unlocks[0] as SkillData
	if archetype == 2:
		ultimate = zone.levels[5].three_star_unlocks[1] as SkillData
	var loadout: Array[SkillData] = [attack, DR.skills["arcane_shield" if archetype == 1 else "heal"], ultimate]
	profile.player.stats.update(profile.player.base_stats, profile.player.equipment_slots, DR.items)
	var config: BattleData = BattlePlayerAdapter.apply(zone.levels[6 if boss else 0].create_encounter(), profile.player, DR.items)
	config.player.skills = [DR.skills[ORDINARY[archetype]]]
	var session: BattleSession = BattleSession.new()
	session.start(config, 1, seed_value, loadout, DR.player_template.skill_slots)
	var steps: int = 0
	while not session.is_finished() and steps < 600:
		steps += 1
		if session.state == Constants.BattleState.BOSS_SUMMONING:
			session.finish_boss_entry()
			continue
		if session.state == Constants.BattleState.BOSS_TRANSITION:
			session.advance_boss_phase()
			continue
		var correct: int = session.options.find(session.entry)
		session.answer((correct + 1) % session.options.size() if mistakes and (session.turns + 1) % 5 == 0 else correct)
		session.finish_turn()
		for slot: int in session.skills.size():
			if session.can_use_skill(slot):
				session.use_skill(slot)
				session.finish_turn()
	return session


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
