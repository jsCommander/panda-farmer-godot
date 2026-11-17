class_name BattleSession extends RefCounted

# --- State ---

var config: BattleData
var battle_id: int
var state: Constants.BattleState = Constants.BattleState.AWAITING_ANSWER
var _player: BattleCombatantState = BattleCombatantState.new()
var _enemies: Array[BattleCombatantState] = []
var player_health: int:
	get:
		return _player.health
	set(value):
		_player.health = value
var enemy_health: Array[int] = []
var enemy_burn_turns: Array[int]:
	get:
		return _status_durations(SkillEffectData.Kind.BURN)
var enemy_poison_turns: Array[int]:
	get:
		return _status_durations(SkillEffectData.Kind.POISON)
var entry: LearningEntry
var options: Array[LearningEntry] = []
var turns: int = 0
var correct_answers: int = 0
var combo: int = 0
var best_combo: int = 0
var shield: int:
	get:
		return _player.shield
	set(value):
		_player.shield = value
var skills_triggered: int = 0
var offensive_skills_triggered: int = 0
var skills: Array[SkillData] = []
var slot_rules: Array[SkillSlotData] = []
var charges: Array[int] = []
var freeze_charges: int:
	get:
		return _player.status_turns(SkillEffectData.Kind.FREEZE)
var reflect_charges: int:
	get:
		return _player.status_turns(SkillEffectData.Kind.REFLECT)
var hint_charges: int:
	get:
		return _player.status_turns(SkillEffectData.Kind.HINT)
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
var armor: int:
	get:
		return _player.armor
	set(value):
		_player.armor = value
var pack_healing_received: int = 0
var player_poison_turns: int:
	get:
		return _player.status_turns(SkillEffectData.Kind.POISON)
var player_burn_turns: int:
	get:
		return _player.status_turns(SkillEffectData.Kind.BURN)
var player_weakness_turns: int:
	get:
		return _player.status_turns(SkillEffectData.Kind.WEAKEN)

# --- Public ---

func start(data: BattleData, run_id: int, random_seed: int = -1,
		loadout: Array[SkillData] = [], slots: Array[SkillSlotData] = []) -> void:
	config = data
	battle_id = run_id
	state = Constants.BattleState.AWAITING_ANSWER
	var player_pool: Array[int] = [config.player.max_health]
	_player.configure(config.player, player_pool, 0, config.max_shield)
	player_health = config.player.max_health
	armor = config.equipment_armor
	pack_healing_received = 0
	enemy_health.clear()
	enemy_generations.clear()
	_enemies.clear()
	packs_completed = 0
	pack_index = 0
	challenges_taken = 0
	choices_made = 0
	var enemy_count: int = 6 if config.waves != null else config.enemies.size()
	enemy_health.resize(enemy_count)
	enemy_generations.resize(enemy_count)
	enemy_generations.fill(0)
	for slot: int in enemy_count:
		var actor: BattleCombatantState = BattleCombatantState.new()
		actor.configure(enemy_data(slot), enemy_health, slot, config.max_shield)
		actor.base_attack += config.mistake_damage - 1
		actor.health = actor.data.max_health
		_enemies.append(actor)
	if config.waves != null:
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
	var previous_statuses: Array[Dictionary] = []
	for actor: BattleCombatantState in _enemies:
		previous_statuses.append(actor.snapshot_statuses())
	var previous_player_statuses: Dictionary[int, BattleStatusEffect] = _player.snapshot_statuses()
	if _last_correct:
		correct_answers += 1
		combo += 1
		best_combo = maxi(best_combo, combo)
		hit_damage() # Refresh attack from equipment/challenge context, not skill data.
		var hit: SkillEffectResult = SkillEffectResolver.action(config.player.skills, _player, _enemies, target, turns)
		result.hit_damage = hit.damage[target]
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
		var opponents: Array[BattleCombatantState] = [_player]
		var counter: SkillEffectResult = SkillEffectResolver.action(enemy_data(target).skills,
			_enemies[target], opponents, 0, turns)
		result.counter_frozen = counter.frozen
		result.absorbed_damage = counter.absorbed
		result.player_damage = counter.damage[0]
		result.reflected_damage = counter.reflected
		result.enemy_healing = counter.healing
		result.applied_player_effects.assign(counter.applied[0].keys())
	result.counter_player_health = player_health
	result.action_enemy_health = enemy_health.duplicate()
	result.action_burn_turns = enemy_burn_turns.duplicate()
	result.action_poison_turns = enemy_poison_turns.duplicate()
	_tick_effects(result, previous_statuses)
	result.player_burn_damage = SkillEffectResolver.tick(_player, SkillEffectData.Kind.BURN, previous_player_statuses, turns)
	result.after_player_burn_health = player_health
	result.player_poison_damage = SkillEffectResolver.tick(_player, SkillEffectData.Kind.POISON, previous_player_statuses, turns)
	SkillEffectResolver.tick(_player, SkillEffectData.Kind.WEAKEN, previous_player_statuses, turns)
	for index: int in enemy_health.size():
		total_damage_dealt += maxi(0, previous_health[index] - enemy_health[index])
		if previous_health[index] > 0 and enemy_health[index] == 0:
			result.defeated_slots.append(index)
	defeated_count += result.defeated_slots.size()
	kill_coins_earned += result.defeated_slots.size() * config.coins_per_enemy
	result.battle_id = battle_id
	result.turn_id = turns
	result.selected_slot = slot
	result.target_slot = target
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
	result.player_burn_turns = player_burn_turns
	result.player_poison_turns = player_poison_turns
	result.player_weakness_turns = player_weakness_turns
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
					_reset_enemy(slot)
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
	_player.base_attack = config.hit_damage + (config.waves.damage_bonuses[challenges_taken] if config.waves != null else 0)
	return _player.attack_power()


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
		_reset_enemy(slot)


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
		_player.consume_status(SkillEffectData.Kind.HINT)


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
	hit_damage()
	var resolved: SkillEffectResult = SkillEffectResolver.apply(skill, _player, _enemies, target, turns)
	effect.enemy_damage = resolved.damage
	for index: int in enemy_health.size():
		effect.applied_burn.append(resolved.applied[index].has(SkillEffectData.Kind.BURN))
		effect.applied_poison.append(resolved.applied[index].has(SkillEffectData.Kind.POISON))
	effect.healing = resolved.healing
	effect.shielding = resolved.shielding
	effect.player_health = player_health
	effect.shield = shield
	effect.enemy_health = enemy_health.duplicate()
	effect.freeze_charges = freeze_charges
	effect.reflect_charges = reflect_charges
	effect.hint_charges = hint_charges
	effect.enemy_burn_turns = enemy_burn_turns.duplicate()
	effect.enemy_poison_turns = enemy_poison_turns.duplicate()
	return effect


func _tick_effects(turn: BattleTurn, previous: Array[Dictionary]) -> void:
	for slot: int in _enemies.size():
		turn.burn_damage.append(SkillEffectResolver.tick(_enemies[slot], SkillEffectData.Kind.BURN, previous[slot], turns))
	turn.after_burn_health = enemy_health.duplicate()
	turn.after_burn_turns = enemy_burn_turns.duplicate()
	for slot: int in _enemies.size():
		turn.poison_damage.append(SkillEffectResolver.tick(_enemies[slot], SkillEffectData.Kind.POISON, previous[slot], turns))
		SkillEffectResolver.tick(_enemies[slot], SkillEffectData.Kind.WEAKEN, previous[slot], turns)
		if _enemies[slot].health <= 0:
			_enemies[slot].statuses.clear()


func _reset_enemy(slot: int) -> void:
	_enemies[slot].configure(enemy_data(slot), enemy_health, slot, config.max_shield)
	_enemies[slot].base_attack += config.mistake_damage - 1


func _status_durations(kind: SkillEffectData.Kind) -> Array[int]:
	var result: Array[int] = []
	for actor: BattleCombatantState in _enemies:
		result.append(actor.status_turns(kind))
	return result
