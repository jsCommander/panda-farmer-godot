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
var action_id: int = 0
var _resolving_skill: bool = false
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
var _advance_question_after_phase: bool = false
var player_poison_turns: int:
	get:
		return _player.status_turns(SkillEffectData.Kind.POISON)
var player_burn_turns: int:
	get:
		return _player.status_turns(SkillEffectData.Kind.BURN)
var player_weakness_turns: int:
	get:
		return _player.status_turns(SkillEffectData.Kind.WEAKEN)
var pet: BattlePetState:
	get:
		return _player.pet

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
	_advance_question_after_phase = false
	enemy_health.clear()
	enemy_generations.clear()
	_enemies.clear()
	packs_completed = 0
	pack_index = 0
	challenges_taken = 0
	choices_made = 0
	var enemy_count: int = 6 if config.waves != null or not config.boss_phases.is_empty() else config.enemies.size()
	enemy_health.resize(enemy_count)
	enemy_generations.resize(enemy_count)
	enemy_generations.fill(0)
	for slot: int in enemy_count:
		var actor: BattleCombatantState = BattleCombatantState.new()
		actor.configure(enemy_data(slot), enemy_health, slot, config.max_shield)
		actor.base_attack += config.mistake_damage - 1
		actor.health = actor.data.max_health
		_enemies.append(actor)
	if config.waves != null or not config.boss_phases.is_empty():
		_spawn_pack()
	turns = 0
	action_id = 0
	_resolving_skill = false
	correct_answers = 0
	combo = 0
	best_combo = 0
	shield = 0
	skills_triggered = 0
	offensive_skills_triggered = 0
	skills = loadout.duplicate()
	slot_rules = slots.duplicate()
	charges.resize(slot_rules.size())
	charges.fill(0)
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
	if not config.boss_phases.is_empty():
		state = Constants.BattleState.BOSS_SUMMONING


func answer(slot: int) -> BattleTurn:
	if state != Constants.BattleState.AWAITING_ANSWER:
		return null
	if slot < 0 or slot >= options.size():
		return null
	var target: int = target_slot()
	if target < 0:
		return null
	state = Constants.BattleState.RESOLVING
	_resolving_skill = false
	action_id += 1
	turns += 1
	_last_correct = options[slot] == entry
	var result: BattleTurn = BattleTurn.new()
	result.selected_slot = slot
	result.target_slot = target
	result.counter_slot = Constants.BOSS_SLOT if not config.boss_phases.is_empty() and enemy_health[Constants.BOSS_SLOT] > 0 else target
	result.is_correct = _last_correct
	result.selected_answer = options[slot].answer
	var previous_health: Array[int] = enemy_health.duplicate()
	var previous_statuses: Array[Dictionary] = []
	for actor: BattleCombatantState in _enemies:
		previous_statuses.append(actor.snapshot_statuses())
	var previous_player_statuses: Dictionary[int, BattleStatusEffect] = _player.snapshot_statuses()
	var previous_pet_statuses: Dictionary[int, BattleStatusEffect] = {}
	if pet != null:
		previous_pet_statuses = pet.actor.snapshot_statuses()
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
	result.base_statuses = _capture_statuses()
	if _last_correct and pet != null and pet.actor.health > 0 and player_health > 0:
		var pet_target: int = target_slot()
		if pet_target >= 0:
			pet.refresh(_player.stat_value(Constants.CombatStat.SUMMONING))
			var pet_hit: SkillEffectResult = SkillEffectResolver.action(pet.actor.data.skills, pet.actor, _enemies, pet_target, turns)
			result.pet_target_slot = pet_target
			result.pet_damage = pet_hit.damage[pet_target]
	result.pet_enemy_health = enemy_health.duplicate()
	for index: int in slot_rules.size():
		var rule: SkillSlotData = slot_rules[index]
		if rule == null:
			continue
		if _last_correct and rule.kind in [Constants.SkillKind.ATTACK, Constants.SkillKind.ULTIMATE]:
			_charge_slot(index)
		elif not _last_correct:
			if rule.kind == Constants.SkillKind.ULTIMATE and not is_skill_ready(index):
				charges[index] = 0
			elif rule.kind == Constants.SkillKind.SUPPORT:
				_charge_slot(index)
	if not _last_correct:
		result.counter_targets_pet = pet != null and pet.actor.health > 0
		var victim: BattleCombatantState = pet.actor if result.counter_targets_pet else _player
		var opponents: Array[BattleCombatantState] = [victim]
		var counter: SkillEffectResult
		# Freeze cancels an enemy action regardless of which ally it would attack.
		if result.counter_targets_pet and freeze_charges > 0:
			_player.consume_status(SkillEffectData.Kind.FREEZE)
			counter = SkillEffectResult.new(1)
			counter.frozen = true
		else:
			counter = SkillEffectResolver.action(enemy_data(result.counter_slot).skills,
				_enemies[result.counter_slot], opponents, 0, turns)
		result.counter_frozen = counter.frozen
		result.absorbed_damage = counter.absorbed
		if result.counter_targets_pet:
			result.pet_damage_taken = counter.damage[0]
		else:
			result.player_damage = counter.damage[0]
			result.applied_player_effects.assign(counter.applied[0].keys())
		result.reflected_damage = counter.reflected
		result.enemy_healing = counter.healing
	result.counter_player_health = player_health
	result.counter_pet_health = pet.actor.health if pet != null else 0
	result.action_enemy_health = enemy_health.duplicate()
	result.action_burn_turns = enemy_burn_turns.duplicate()
	result.action_poison_turns = enemy_poison_turns.duplicate()
	result.action_statuses = _capture_statuses()
	_tick_effects(result, previous_statuses)
	result.player_burn_damage = SkillEffectResolver.tick(_player, SkillEffectData.Kind.BURN, previous_player_statuses, turns)
	result.after_player_burn_health = player_health
	result.after_player_burn_statuses = _capture_statuses()
	result.player_poison_damage = SkillEffectResolver.tick(_player, SkillEffectData.Kind.POISON, previous_player_statuses, turns)
	SkillEffectResolver.tick(_player, SkillEffectData.Kind.WEAKEN, previous_player_statuses, turns)
	SkillEffectResolver.tick_modifiers(_player, previous_player_statuses, turns)
	if pet != null:
		result.pet_burn_damage = SkillEffectResolver.tick(pet.actor, SkillEffectData.Kind.BURN, previous_pet_statuses, turns)
		result.after_pet_burn_health = pet.actor.health
		result.after_pet_burn_statuses = _capture_statuses()
		result.pet_poison_damage = SkillEffectResolver.tick(pet.actor, SkillEffectData.Kind.POISON, previous_pet_statuses, turns)
		pet.finish_answer(turns, previous_pet_statuses)
	_snapshot_action(result, previous_health)
	return result


func is_skill_ready(slot: int) -> bool:
	return slot >= 0 and slot < skills.size() and slot < slot_rules.size() and slot < charges.size() \
		and skills[slot] != null and slot_rules[slot] != null and slot_rules[slot].threshold > 0 \
		and charges[slot] >= slot_rules[slot].threshold


func can_use_skill(slot: int) -> bool:
	if state != Constants.BattleState.AWAITING_ANSWER or player_health <= 0 or not is_skill_ready(slot):
		return false
	# A pure heal cannot accidentally consume a stored card at full health.
	var skill: SkillData = skills[slot]
	for effect: SkillEffectData in skill.effects:
		if effect.target == SkillEffectData.Target.PET and (pet == null or pet.actor.health <= 0):
			return false
		if skill.effects.size() == 1 and effect.kind == SkillEffectData.Kind.SUMMON and pet != null \
				and pet.form == pet.data.forms.size() - 1 and pet.actor.health >= pet.actor.data.max_health:
			return false
	return not (skill.effects.size() == 1 and skill.has_effect(SkillEffectData.Kind.HEAL) \
		and player_health >= config.player.max_health)


func use_skill(slot: int) -> BattleTurn:
	if not can_use_skill(slot) or target_slot() < 0:
		return null
	var result: BattleTurn = BattleTurn.new()
	result.is_skill_action = true
	result.target_slot = SkillEffectResolver.select_target(skills[slot], _enemies, target_slot())
	var previous_health: Array[int] = enemy_health.duplicate()
	state = Constants.BattleState.RESOLVING
	_resolving_skill = true
	action_id += 1
	charges[slot] = 0
	result.skills.append(_activate_skill(skills[slot], slot, result.target_slot))
	skills_triggered += 1
	if slot_rules[slot].kind != Constants.SkillKind.SUPPORT:
		offensive_skills_triggered += 1
	# Good Advice applies to the visible question, without shuffling or answering it.
	if not hint_visible and hint_charges > 0:
		hint_visible = true
		_player.consume_status(SkillEffectData.Kind.HINT)
	_snapshot_action(result, previous_health)
	return result


func finish_turn() -> void:
	if state != Constants.BattleState.RESOLVING:
		return
	var advance_question: bool = not _resolving_skill
	_resolving_skill = false
	if player_health <= 0:
		state = Constants.BattleState.DEFEAT
	elif not config.boss_phases.is_empty() and alive_count() == 0:
		packs_completed += 1
		if packs_completed == config.boss_phases.size():
			state = Constants.BattleState.VICTORY
		else:
			_advance_question_after_phase = advance_question
			state = Constants.BattleState.BOSS_TRANSITION
	elif config.waves != null and alive_count() == 0:
		packs_completed += 1
		if packs_completed == config.waves.sizes.size():
			state = Constants.BattleState.VICTORY
		else:
			_next_pack()
	elif config.boss_phases.is_empty() and config.waves == null and defeated_count >= config.victory_target():
		state = Constants.BattleState.VICTORY
	else:
		state = Constants.BattleState.AWAITING_ANSWER
		if config.boss_phases.is_empty() and config.waves == null and config.replenish_enemies:
			for slot: int in enemy_health.size():
				if enemy_health[slot] == 0:
					enemy_health[slot] = config.enemies[slot].max_health
					enemy_generations[slot] += 1
					_reset_enemy(slot)
	if state == Constants.BattleState.AWAITING_ANSWER and advance_question:
		_next_question()
	if is_finished():
		reward = BattleBalance.reward(self)


func choose_challenge(_accepted: bool) -> bool:
	# Compatibility boundary for old callers; no hidden difficulty/bonus path remains.
	return false


func advance_boss_phase() -> bool:
	if state != Constants.BattleState.BOSS_TRANSITION:
		return false
	_next_pack()
	state = Constants.BattleState.BOSS_SUMMONING
	return true


func finish_boss_entry() -> bool:
	if state != Constants.BattleState.BOSS_SUMMONING:
		return false
	state = Constants.BattleState.AWAITING_ANSWER
	if _advance_question_after_phase:
		_next_question()
	_advance_question_after_phase = false
	return true


func hit_damage() -> int:
	_player.base_attack = config.hit_damage
	return _player.attack_power()


func target_slot() -> int:
	for slot: int in enemy_health.size():
		if enemy_health[slot] > 0:
			return slot
	return -1


func stat_statuses(slot: int = -1) -> Array[BattleStatusEffect]:
	var actor: BattleCombatantState = _player if slot < 0 else _enemies[slot]
	var result: Array[BattleStatusEffect] = []
	for status: BattleStatusEffect in actor.statuses.values():
		if status.data.kind in [SkillEffectData.Kind.MODIFY_STAT, SkillEffectData.Kind.WEAKEN] and status.remaining > 0:
			result.append(status.snapshot())
	return result


func timed_statuses(slot: int = -1) -> Array[BattleStatusEffect]:
	var actor: BattleCombatantState = _player if slot < 0 else _enemies[slot]
	return actor.timed_statuses()


func skill_targets(slot: int) -> Array[int]:
	var result: Array[int] = []
	if slot < 0 or slot >= skills.size() or state != Constants.BattleState.AWAITING_ANSWER:
		return result
	var skill: SkillData = skills[slot]
	if skill == null:
		return result
	var target: int = SkillEffectResolver.select_target(skill, _enemies, target_slot())
	for effect: SkillEffectData in skill.effects:
		if effect.target in [SkillEffectData.Target.SELF, SkillEffectData.Target.PET]:
			continue
		for index: int in _enemies.size():
			if _enemies[index].health <= 0 or result.has(index):
				continue
			if effect.target != SkillEffectData.Target.OPPONENT or index == target:
				result.append(index)
	return result


func enemy_data(slot: int) -> CombatantData:
	if not config.boss_phases.is_empty():
		var phase: BossPhaseData = config.boss_phases[pack_index]
		return phase.helpers[slot] if slot < phase.helpers.size() else phase.boss
	var templates: Array[CombatantData] = config.enemies
	if is_boss_pack() and not config.boss_enemies.is_empty():
		templates = config.boss_enemies
	return templates[slot % templates.size()]


func is_boss_pack() -> bool:
	return config.boss_texture != null and (config.waves == null or pack_index == config.waves.sizes.size() - 1)


func alive_count() -> int:
	var count: int = 0
	for health: int in enemy_health:
		if health > 0:
			count += 1
	return count


func is_finished() -> bool:
	return state in [Constants.BattleState.VICTORY, Constants.BattleState.DEFEAT]

# --- Private ---

func _snapshot_action(result: BattleTurn, previous_health: Array[int]) -> void:
	for index: int in enemy_health.size():
		total_damage_dealt += maxi(0, previous_health[index] - enemy_health[index])
		if previous_health[index] > 0 and enemy_health[index] == 0:
			result.defeated_slots.append(index)
			_enemies[index].statuses.clear()
	defeated_count += result.defeated_slots.size()
	for slot: int in result.defeated_slots:
		if config.boss_phases.is_empty() or slot != Constants.BOSS_SLOT or pack_index == config.boss_phases.size() - 1:
			kill_coins_earned += config.coins_per_enemy
	result.battle_id = battle_id
	result.turn_id = turns
	result.action_id = action_id
	result.correct_slot = options.find(entry)
	result.prompt = entry.prompt
	result.expected_answer = entry.answer
	result.player_health = player_health
	result.pet_health = pet.actor.health if pet != null else 0
	if pet != null and pet.actor.health <= 0:
		_player.pet = null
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
	result.final_statuses = _capture_statuses()


func _spawn_pack() -> void:
	pack_healing_received = 0
	if pack_index > 0:
		pack_healing_received = mini(config.pack_healing, config.player.max_health - player_health)
		player_health += pack_healing_received
	for slot: int in enemy_health.size():
		var active: bool = slot < config.waves.sizes[pack_index] if config.boss_phases.is_empty() else \
			slot < config.boss_phases[pack_index].helpers.size() or slot == Constants.BOSS_SLOT
		enemy_health[slot] = enemy_data(slot).max_health if active else 0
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



func _charge_slot(index: int) -> void:
	if index >= slot_rules.size() or index >= skills.size():
		return
	var skill: SkillData = skills[index]
	var rule: SkillSlotData = slot_rules[index]
	if skill == null or rule == null or skill.slot == null or skill.slot.kind != rule.kind or rule.threshold <= 0:
		return
	charges[index] = mini(charges[index] + 1, rule.threshold)

func _activate_skill(skill: SkillData, skill_index: int, target: int) -> SkillActivation:
	var effect: SkillActivation = SkillActivation.new()
	effect.skill = skill
	effect.slot = skill_index
	effect.combo = combo
	hit_damage()
	var previous_pet_health: int = pet.actor.health if pet != null else 0
	var resolved: SkillEffectResult = SkillEffectResolver.apply(skill, _player, _enemies, target, turns)
	effect.pet_state = pet
	if pet != null:
		effect.pet_healing = maxi(0, pet.actor.health - previous_pet_health)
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
	effect.statuses = _capture_statuses()
	return effect


func _tick_effects(turn: BattleTurn, previous: Array[Dictionary]) -> void:
	for slot: int in _enemies.size():
		turn.burn_damage.append(SkillEffectResolver.tick(_enemies[slot], SkillEffectData.Kind.BURN, previous[slot], turns))
	turn.after_burn_health = enemy_health.duplicate()
	turn.after_burn_turns = enemy_burn_turns.duplicate()
	turn.after_burn_statuses = _capture_statuses()
	for slot: int in _enemies.size():
		turn.poison_damage.append(SkillEffectResolver.tick(_enemies[slot], SkillEffectData.Kind.POISON, previous[slot], turns))
		SkillEffectResolver.tick(_enemies[slot], SkillEffectData.Kind.WEAKEN, previous[slot], turns)
		SkillEffectResolver.tick_modifiers(_enemies[slot], previous[slot], turns)
		if _enemies[slot].health <= 0:
			_enemies[slot].statuses.clear()
	turn.after_enemy_statuses = _capture_statuses()


func _capture_statuses() -> BattleStatusSnapshot:
	var snapshot: BattleStatusSnapshot = BattleStatusSnapshot.new()
	snapshot.capture(_player, _enemies)
	snapshot.hint_visible = hint_visible
	return snapshot


func _reset_enemy(slot: int) -> void:
	_enemies[slot].configure(enemy_data(slot), enemy_health, slot, config.max_shield)
	_enemies[slot].base_attack += config.mistake_damage - 1


func _status_durations(kind: SkillEffectData.Kind) -> Array[int]:
	var result: Array[int] = []
	for actor: BattleCombatantState in _enemies:
		result.append(actor.status_turns(kind))
	return result
