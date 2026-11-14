extends Node

const SAMPLES: int = 64
const ACCURACIES: Array[float] = [0.65, 0.8, 0.95]


func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile for balance simulations.")
		get_tree().quit(1)
		return
	_run.call_deferred()


func _run() -> void:
	var output: Array[Dictionary] = []
	var groups: Array[Array] = [[], [], []]
	for skill: SkillData in DR.skills.values():
		groups[skill.slot.kind].append(skill)
	for attack: SkillData in groups[0]:
		for support: SkillData in groups[1]:
			for ultimate: SkillData in groups[2]:
				for accuracy: float in ACCURACIES:
					output.append(_simulate([attack, support, ultimate], accuracy))
	for skill: SkillData in DR.skills.values():
		var rates: PackedStringArray = []
		for accuracy: float in ACCURACIES:
			var rate: float = 0.0
			var turns: float = 0.0
			var count: int = 0
			for row: Dictionary in output:
				if row.skills.has(skill.id) and row.accuracy == accuracy:
					rate += row.win_rate
					turns += row.average_turns
					count += 1
			rates.append("%d%% accuracy: %.1f%% wins / %.1f turns" % [roundi(accuracy * 100), rate / count * 100, turns / count])
		print("%s [%.0f pts]: %s" % [skill.id, skill.point_cost(), " | ".join(rates)])
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			var file: FileAccess = FileAccess.open(argument.trim_prefix("--output="), FileAccess.WRITE)
			if file == null:
				push_error("Cannot write balance report.")
				get_tree().quit(1)
				return
			file.store_string(JSON.stringify(output, "\t"))
	print("Balance report: %d seeded battles, %d legal loadouts. Hints are followed; defeated enemies are replaced." % [
		output.size() * SAMPLES, groups[0].size() * groups[1].size() * groups[2].size()])
	get_tree().quit()


func _simulate(loadout: Array[SkillData], accuracy: float) -> Dictionary:
	var wins: int = 0
	var turns: int = 0
	for seed_value: int in SAMPLES:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_value + 1000
		var session: BattleSession = BattleSession.new()
		session.start(DR.campaign.zones[0].levels[0].create_encounter(), 1, seed_value, loadout, DR.campaign.skill_slots)
		while not session.is_finished() and session.turns < 100:
			var slot: int = session.options.find(session.entry)
			if rng.randf() > accuracy and not session.hint_visible:
				for candidate: int in session.options.size():
					if session.enemy_health[candidate] > 0 and session.options[candidate] != session.entry:
						slot = candidate
						break
			session.answer(slot)
			session.finish_turn()
		wins += int(session.state == Constants.BattleState.VICTORY)
		turns += session.turns
	var ids: Array[String] = []
	for skill: SkillData in loadout:
		ids.append(skill.id)
	return {"skills": ids, "accuracy": accuracy, "samples": SAMPLES,
		"win_rate": float(wins) / SAMPLES, "average_turns": float(turns) / SAMPLES}
