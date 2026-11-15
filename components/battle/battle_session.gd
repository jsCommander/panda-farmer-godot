class_name BattleSession extends RefCounted

# --- State ---

var config: BattleData
var battle_id: int
var state: Constants.BattleState = Constants.BattleState.AWAITING_ANSWER
var player_health: int
var enemy_health: Array[int] = []
var enemy_burn_turns: Array[int] = []
var enemy_poison_turns: Array[int] = []
var _enemy_burn_damage: Array[int] = []
var _enemy_poison_damage: Array[int] = []
var entry: LearningEntry
var options: Array[LearningEntry] = []
var turns: int = 0
var correct_answers: int = 0
var combo: int = 0
var best_combo: int = 0
var shield: int = 0
var skills_triggered: int = 0
var offensive_skills_triggered: int = 0
var skills: Array[SkillData] = []
var slot_rules: Array[SkillSlotData] = []
var charges: Array[int] = []
var freeze_charges: int = 0
var reflect_charges: int = 0
var reflect_damage: int = 0
var hint_charges: int = 0
var hint_visible: bool = false
var defeated_count: int = 0
var enemy_generations: Array[int] = []
var kill_coins_earned: int = 0
var kill_coins_claimed: int = 0
var total_damage_dealt: int = 0
var reward: BattleReward
var _sampler: QuestionSampler
var _last_correct: bool = false
var packs_completed: int = 0
var pack_index: int = 0
var challenges_taken: int = 0
var choices_made: int = 0
var _rng: RandomNumberGenerator
var question_deck: LearningDeck
var armor: int = 0
var pack_healing_received: int = 0

# --- Public ---

func start(data: BattleData, run_id: int, random_seed: int = -1,
		loadout: Array[SkillData] = [], slots: Array[SkillSlotData] = []) -> void:
	config = data
	battle_id = run_id
	state = Constants.BattleState.AWAITING_ANSWER
	player_health = config.player.max_health
	armor = config.equipment_armor
	pack_healing_received = 0
	enemy_health.clear()
	enemy_generations.clear()
	enemy_burn_turns.clear()
	enemy_poison_turns.clear()
	_enemy_burn_damage.clear()
	_enemy_poison_damage.clear()
	for enemy: CombatantData in config.enemies:
		enemy_health.append(enemy.max_health)
		enemy_generations.append(0)
		enemy_burn_turns.append(0)
		enemy_poison_turns.append(0)
		_enemy_burn_damage.append(0)
		_enemy_poison_damage.append(0)
	packs_completed = 0
	pack_index = 0
	challenges_taken = 0
	choices_made = 0
	if config.waves != null:
		enemy_health.resize(6)
		enemy_generations.resize(6)
		enemy_burn_turns.resize(6)
		enemy_poison_turns.resize(6)
		_enemy_burn_damage.resize(6)
		_enemy_poison_damage.resize(6)
		enemy_generations.fill(0)
		_spawn_pack()
	turns = 0
	correct_answers = 0
	combo = 0
	best_combo = 0
	shield = 0
	skills_triggered = 0
	offensive_skills_triggered = 0
	skills = loadout.duplicate()
	slot_rules = slots.duplicate()
	charges.assign([0, 0, 0])
	freeze_charges = 0
	reflect_charges = 0
	reflect_damage = 0
	hint_charges = 0
	hint_visible = false
	defeated_count = 0
	kill_coins_earned = 0
	kill_coins_claimed = 0
	total_damage_dealt = 0
	reward = null
	_rng = RandomNumberGenerator.new()
	if random_seed < 0:
		_rng.randomize()
	else:
		_rng.seed = random_seed
	question_deck = config.deck
	_sampler = QuestionSampler.new(question_deck, _rng)
	entry = _sampler.next_entry()
	options = _sampler.answer_options(entry)


func answer(slot: int) -> BattleTurn:
	if state != Constants.BattleState.AWAITING_ANSWER:
		return null
	if slot < 0 or slot >= options.size():
		return null
	var target: int = target_slot()
	if target < 0:
		return null
	state = Constants.BattleState.RESOLVING
	turns += 1
	_last_correct = options[slot] == entry
	var result: BattleTurn = BattleTurn.new()
	var previous_health: Array[int] = enemy_health.duplicate()
	var previous_burn: Array[int] = enemy_burn_turns.duplicate()
	var previous_poison: Array[int] = enemy_poison_turns.duplicate()
	var previous_burn_damage: Array[int] = _enemy_burn_damage.duplicate()
	var previous_poison_damage: Array[int] = _enemy_poison_damage.duplicate()
	if _last_correct:
		correct_answers += 1
		combo += 1
		best_combo = maxi(best_combo, combo)
		enemy_health[target] = maxi(0, enemy_health[target] - hit_damage())
	else:
		combo = 0
	result.base_enemy_health = enemy_health.duplicate()
	result.base_player_health = player_health
	if _last_correct:
		_charge_slot(Constants.SkillKind.ATTACK, target, result)
		_charge_slot(Constants.SkillKind.ULTIMATE, target, result)
	else:
		charges[Constants.SkillKind.ULTIMATE] = 0
		_charge_slot(Constants.SkillKind.SUPPORT, target, result)
		result.counter_frozen = freeze_charges > 0
		if result.counter_frozen:
			freeze_charges -= 1
		else:
			var armored: int = mini(armor, config.mistake_damage)
			armor -= armored
			var shielded: int = mini(shield, config.mistake_damage - armored)
			shield -= shielded
			result.absorbed_damage = armored + shielded
			result.player_damage = config.mistake_damage - result.absorbed_damage
			player_health = maxi(0, player_health - result.player_damage)
			if reflect_charges > 0:
				reflect_charges -= 1
				result.reflected_damage = mini(enemy_health[target], reflect_damage)
				enemy_health[target] -= result.reflected_damage
	result.action_enemy_health = enemy_health.duplicate()
	result.action_burn_turns = enemy_burn_turns.duplicate()
	result.action_poison_turns = enemy_poison_turns.duplicate()
	_tick_ailments(result, previous_burn, previous_poison, previous_burn_damage, previous_poison_damage)
	for index: int in enemy_health.size():
		total_damage_dealt += previous_health[index] - enemy_health[index]
		if previous_health[index] > 0 and enemy_health[index] == 0:
			result.defeated_slots.append(index)
	defeated_count += result.defeated_slots.size()
	kill_coins_earned += result.defeated_slots.size() * config.coins_per_enemy
	result.battle_id = battle_id
	result.turn_id = turns
	result.selected_slot = slot
	result.target_slot = target
	result.hit_damage = hit_damage()
	result.correct_slot = options.find(entry)
	result.is_correct = _last_correct
	result.prompt = entry.prompt
	result.expected_answer = entry.answer
	result.selected_answer = options[slot].answer
	result.player_health = player_health
	result.enemy_health = enemy_health.duplicate()
	result.combo = combo
	result.shield = shield
	result.armor = armor
	result.charges = charges.duplicate()
	result.freeze_charges = freeze_charges
	result.reflect_charges = reflect_charges
	result.hint_charges = hint_charges
	result.enemy_burn_turns = enemy_burn_turns.duplicate()
	result.enemy_poison_turns = enemy_poison_turns.duplicate()
	return result


func finish_turn() -> void:
	if state != Constants.BattleState.RESOLVING:
		return
	if player_health <= 0:
		state = Constants.BattleState.DEFEAT
	elif config.waves != null and alive_count() == 0:
		packs_completed += 1
		if packs_completed == config.waves.sizes.size():
			state = Constants.BattleState.VICTORY
		elif config.waves.choices_after.has(packs_completed):
			state = Constants.BattleState.CHOOSING_CHALLENGE
		else:
			_next_pack()
	elif config.waves == null and defeated_count >= config.victory_target():
		state = Constants.BattleState.VICTORY
	else:
		state = Constants.BattleState.AWAITING_ANSWER
		if config.waves == null and config.replenish_enemies:
			for slot: int in enemy_health.size():
				if enemy_health[slot] == 0:
					enemy_health[slot] = config.enemies[slot].max_health
					enemy_generations[slot] += 1
					_clear_ailments(slot)
	if state == Constants.BattleState.AWAITING_ANSWER:
		_next_question()
	if is_finished():
		reward = BattleBalance.reward(self)


func choose_challenge(accepted: bool) -> bool:
	if state != Constants.BattleState.CHOOSING_CHALLENGE:
		return false
	choices_made += 1
	if accepted:
		challenges_taken += 1
		question_deck = config.deck.difficulty(challenges_taken)
		_sampler = QuestionSampler.new(question_deck, _rng)
		shield = mini(config.max_shield, shield + config.waves.challenge_shield)
	_next_pack()
	_last_correct = true
	_next_question()
	return true


func hit_damage() -> int:
	return config.hit_damage + (config.waves.damage_bonuses[challenges_taken] if config.waves != null else 0)


func target_slot() -> int:
	for slot: int in enemy_health.size():
		if enemy_health[slot] > 0:
			return slot
	return -1


func enemy_data(slot: int) -> CombatantData:
	var templates: Array[CombatantData] = config.enemies
	if is_boss_pack() and not config.boss_enemies.is_empty():
		templates = config.boss_enemies
	return templates[slot % templates.size()]


func is_boss_pack() -> bool:
	return config.boss_texture != null and (config.waves == null or pack_index == config.waves.sizes.size() - 1)


func _spawn_pack() -> void:
	armor = config.equipment_armor
	pack_healing_received = 0
	if pack_index > 0:
		pack_healing_received = mini(config.pack_healing, config.player.max_health - player_health)
		player_health += pack_healing_received
	for slot: int in enemy_health.size():
		enemy_health[slot] = enemy_data(slot).max_health if slot < config.waves.sizes[pack_index] else 0
		enemy_generations[slot] += 1
		_clear_ailments(slot)


func _next_pack() -> void:
	pack_index = packs_completed
	_spawn_pack()
	state = Constants.BattleState.AWAITING_ANSWER


func _next_question() -> void:
	if _last_correct:
		entry = _sampler.next_entry()
	options = _sampler.answer_options(entry)
	hint_visible = hint_charges > 0
	if hint_visible:
		hint_charges -= 1


func alive_count() -> int:
	var count: int = 0
	for health: int in enemy_health:
		if health > 0:
			count += 1
	return count


func is_finished() -> bool:
	return state in [Constants.BattleState.VICTORY, Constants.BattleState.DEFEAT]

# --- Private ---

func _charge_slot(index: int, target: int, turn: BattleTurn) -> void:
	if index >= slot_rules.size() or index >= skills.size():
		return
	var skill: SkillData = skills[index]
	var rule: SkillSlotData = slot_rules[index]
	if skill == null or rule == null or skill.slot == null or skill.slot.kind != rule.kind or rule.kind != index or rule.threshold <= 0:
		return
	charges[index] += 1
	if charges[index] < rule.threshold:
		return
	charges[index] = 0
	turn.skills.append(_activate_skill(skill, index, target))
	skills_triggered += 1
	if rule.kind != Constants.SkillKind.SUPPORT:
		offensive_skills_triggered += 1

func _activate_skill(skill: SkillData, skill_index: int, target: int) -> SkillActivation:
	var effect: SkillActivation = SkillActivation.new()
	effect.skill = skill
	effect.slot = skill_index
	effect.combo = combo
	var before: Array[int] = enemy_health.duplicate()
	if enemy_health[target] <= 0:
		for index: int in enemy_health.size():
			if enemy_health[index] > 0:
				target = index
				break
	for index: int in enemy_health.size():
		if enemy_health[index] > 0:
			var damage: int = skill.area_damage + (skill.target_damage if index == target else 0)
			enemy_health[index] = maxi(0, enemy_health[index] - damage)
	# Fixed total damage is deliberately independent of the number of surviving enemies.
	for point: int in skill.distributed_damage:
		var alive: Array[int] = []
		for index: int in enemy_health.size():
			if enemy_health[index] > 0:
				alive.append(index)
		if alive.is_empty():
			break
		enemy_health[alive[point % alive.size()]] -= 1
	for point: int in skill.ricochet_damage:
		var weakest: int = -1
		for index: int in enemy_health.size():
			if enemy_health[index] > 0 and (weakest < 0 or enemy_health[index] < enemy_health[weakest]):
				weakest = index
		if weakest < 0:
			break
		enemy_health[weakest] -= 1
	for index: int in enemy_health.size():
		effect.enemy_damage.append(before[index] - enemy_health[index])
		var affected: bool = enemy_health[index] > 0 and (index == target or skill.ailments_hit_all)
		effect.applied_burn.append(affected and skill.burn_turns > 0)
		effect.applied_poison.append(affected and skill.poison_turns > 0)
		if effect.applied_burn[index]:
			enemy_burn_turns[index] = maxi(enemy_burn_turns[index], skill.burn_turns)
			_enemy_burn_damage[index] = maxi(_enemy_burn_damage[index], skill.burn_damage)
		if effect.applied_poison[index]:
			enemy_poison_turns[index] = maxi(enemy_poison_turns[index], skill.poison_turns)
			_enemy_poison_damage[index] = maxi(_enemy_poison_damage[index], skill.poison_damage)
	var previous_health: int = player_health
	var previous_shield: int = shield
	player_health = mini(config.player.max_health, player_health + skill.healing)
	shield = mini(config.max_shield, shield + skill.shielding)
	hint_charges += skill.hints
	freeze_charges = maxi(freeze_charges, skill.freeze_charges)
	if skill.reflect_charges > 0:
		reflect_charges = maxi(reflect_charges, skill.reflect_charges)
		reflect_damage = skill.reflect_damage
	effect.healing = player_health - previous_health
	effect.shielding = shield - previous_shield
	effect.player_health = player_health
	effect.shield = shield
	effect.enemy_health = enemy_health.duplicate()
	effect.freeze_charges = freeze_charges
	effect.reflect_charges = reflect_charges
	effect.hint_charges = hint_charges
	effect.enemy_burn_turns = enemy_burn_turns.duplicate()
	effect.enemy_poison_turns = enemy_poison_turns.duplicate()
	return effect


func _tick_ailments(turn: BattleTurn, previous_burn: Array[int], previous_poison: Array[int],
		previous_burn_damage: Array[int], previous_poison_damage: Array[int]) -> void:
	# Only ailments present before this answer tick. New applications start next answer.
	# Refreshing an existing ailment preserves its new duration, without stacking damage.
	for slot: int in enemy_health.size():
		var damage: int = 0
		if enemy_health[slot] > 0 and previous_burn[slot] > 0:
			damage = mini(enemy_health[slot], previous_burn_damage[slot])
			enemy_health[slot] -= damage
			if not _was_refreshed(turn, slot, true):
				enemy_burn_turns[slot] = maxi(0, enemy_burn_turns[slot] - 1)
		turn.burn_damage.append(damage)
	turn.after_burn_health = enemy_health.duplicate()
	turn.after_burn_turns = enemy_burn_turns.duplicate()
	for slot: int in enemy_health.size():
		var damage: int = 0
		if enemy_health[slot] > 0 and previous_poison[slot] > 0:
			damage = mini(enemy_health[slot], previous_poison_damage[slot])
			enemy_health[slot] -= damage
			if not _was_refreshed(turn, slot, false):
				enemy_poison_turns[slot] = maxi(0, enemy_poison_turns[slot] - 1)
		turn.poison_damage.append(damage)
		if enemy_health[slot] == 0:
			_clear_ailments(slot)
		if enemy_burn_turns[slot] == 0:
			_enemy_burn_damage[slot] = 0
		if enemy_poison_turns[slot] == 0:
			_enemy_poison_damage[slot] = 0


func _was_refreshed(turn: BattleTurn, slot: int, burning: bool) -> bool:
	for activation: SkillActivation in turn.skills:
		if (activation.applied_burn[slot] if burning else activation.applied_poison[slot]):
			return true
	return false


func _clear_ailments(slot: int) -> void:
	enemy_burn_turns[slot] = 0
	enemy_poison_turns[slot] = 0
	_enemy_burn_damage[slot] = 0
	_enemy_poison_damage[slot] = 0
