class_name BattleSession extends RefCounted

# --- State ---

var player_stats: CharacterData
var skill_slots: Array[SkillSlotData] = []
var waves: Array[BattleWaveData] = []
var reward_money: int = 0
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
		return _player.shield_amount()
var skills_triggered: int = 0
var offensive_skills_triggered: int = 0
var skills: Array[SkillData]:
	get:
		var result: Array[SkillData] = []
		for slot: SkillSlotData in skill_slots:
			result.append(slot.skill if slot != null else null)
		return result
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
var enemy_money_earned: int = 0
var enemy_money_claimed: int = 0
var total_damage_dealt: int = 0
var reward: BattleReward
var _sampler: QuestionSampler
var _last_correct: bool = false
var waves_completed: int = 0
var wave_index: int = 0
var transition_id: int = 0
var transition_slot: int = -1
var summoned_slots: Array[int] = []
var _sources: Array[EnemyData] = []
var _phase_indices: Array[int] = []
var _pending_forms: Array[int] = []
var _pending_summons: Array[int] = []
var _rng: RandomNumberGenerator
var question_deck: LearningDeck
var defense: int:
	get:
		return _player.stat_value(Constants.CombatStat.DEFENSE)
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

func start(stats: CharacterData, slots: Array[SkillSlotData], battle_waves: Array[BattleWaveData],
		deck: LearningDeck, base_reward_money: int, run_id: int, random_seed: int = -1) -> void:
	player_stats = stats
	skill_slots = slots
	waves = battle_waves
	reward_money = base_reward_money
	battle_id = run_id
	state = Constants.BattleState.AWAITING_ANSWER
	var player_pool: Array[int] = [stats.max_health]
	_player.configure(stats, player_pool, 0)
	_advance_question_after_phase = false
	enemy_health.clear()
	enemy_generations.clear()
	_enemies.clear()
	_sources.clear()
	_phase_indices.clear()
	_pending_forms.clear()
	_pending_summons.clear()
	summoned_slots.clear()
	transition_id = 0
	transition_slot = -1
	waves_completed = 0
	wave_index = 0
	var enemy_count: int = Constants.MAX_ENEMIES
	enemy_health.resize(enemy_count)
	enemy_health.fill(0)
	enemy_generations.resize(enemy_count)
	enemy_generations.fill(0)
	_sources.resize(enemy_count)
	_phase_indices.resize(enemy_count)
	_phase_indices.fill(-1)
	for slot: int in enemy_count:
		var actor: BattleCombatantState = BattleCombatantState.new()
		actor.configure(null, enemy_health, slot)
		_enemies.append(actor)
	turns = 0
	action_id = 0
	_resolving_skill = false
	correct_answers = 0
	combo = 0
	best_combo = 0
	skills_triggered = 0
	offensive_skills_triggered = 0
	charges.resize(skill_slots.size())
	charges.fill(0)
	hint_visible = false
	defeated_count = 0
	enemy_money_earned = 0
	enemy_money_claimed = 0
	total_damage_dealt = 0
	reward = null
	_rng = RandomNumberGenerator.new()
	if random_seed < 0:
		_rng.randomize()
	else:
		_rng.seed = random_seed
	question_deck = deck
	_sampler = QuestionSampler.new(question_deck, _rng)
	entry = _sampler.next_entry()
	options = _sampler.answer_options(entry)
	_spawn_wave()
	_next_presentation()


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
	result.counter_slot = counter_slot()
	for skill: SkillData in enemy_data(result.counter_slot).skills:
		if result.counter_skill == null or skill.particle_texture != null:
			result.counter_skill = skill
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
		for rule: SkillSlotData in skill_slots:
			if rule != null and rule.trigger == Constants.SkillTrigger.CORRECT_ANSWER and rule.skill != null:
				result.hit_skill = rule.skill
				var hit: SkillEffectResult = BattleBalance.action([rule.skill], _player, _enemies, target, turns)
				_apply_action(hit, _player, _enemies)
				result.hit_damage += hit.damage[target]
	else:
		combo = 0
	result.base_enemy_health = enemy_health.duplicate()
	result.base_player_health = player_health
	result.base_statuses = _capture_statuses()
	if _last_correct and pet != null and pet.actor.health > 0 and player_health > 0:
		var pet_target: int = target_slot()
		if pet_target >= 0:
			pet.refresh(_player.stat_value(Constants.CombatStat.SUMMONING))
			var pet_hit: SkillEffectResult = BattleBalance.action(pet.data.forms[pet.form].skills, pet.actor, _enemies, pet_target, turns)
			_apply_action(pet_hit, pet.actor, _enemies)
			result.pet_target_slot = pet_target
			result.pet_damage = pet_hit.damage[pet_target]
	result.pet_enemy_health = enemy_health.duplicate()
	for index: int in skill_slots.size():
		var rule: SkillSlotData = skill_slots[index]
		if rule == null:
			continue
		if _last_correct and rule.trigger in [Constants.SkillTrigger.CORRECT_CHARGE, Constants.SkillTrigger.COMBO_CHARGE]:
			_charge_slot(index)
		elif not _last_correct:
			if rule.trigger == Constants.SkillTrigger.COMBO_CHARGE and not is_skill_ready(index):
				charges[index] = 0
			elif rule.trigger == Constants.SkillTrigger.MISTAKE_CHARGE:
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
			counter = BattleBalance.action(enemy_data(result.counter_slot).skills,
				_enemies[result.counter_slot], opponents, 0, turns)
			_apply_action(counter, _enemies[result.counter_slot], opponents)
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
	result.player_burn_damage = _tick_actor(_player, SkillEffectData.Kind.BURN, previous_player_statuses)
	result.after_player_burn_health = player_health
	result.after_player_burn_statuses = _capture_statuses()
	result.player_poison_damage = _tick_actor(_player, SkillEffectData.Kind.POISON, previous_player_statuses)
	_tick_actor(_player, SkillEffectData.Kind.WEAKEN, previous_player_statuses)
	_player.apply_snapshot(BattleBalance.tick_modifiers(_player, previous_player_statuses, turns))
	if pet != null:
		result.pet_burn_damage = _tick_actor(pet.actor, SkillEffectData.Kind.BURN, previous_pet_statuses)
		result.after_pet_burn_health = pet.actor.health
		result.after_pet_burn_statuses = _capture_statuses()
		result.pet_poison_damage = _tick_actor(pet.actor, SkillEffectData.Kind.POISON, previous_pet_statuses)
		pet.finish_answer(turns, previous_pet_statuses)
	_snapshot_action(result, previous_health)
	return result


func is_skill_ready(slot: int) -> bool:
	return slot >= 0 and slot < skill_slots.size() and slot < charges.size() \
		and skill_slots[slot] != null and skill_slots[slot].skill != null \
		and skill_slots[slot].trigger != Constants.SkillTrigger.CORRECT_ANSWER \
		and charges[slot] >= skill_slots[slot].threshold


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
		and player_health >= player_stats.max_health)


func use_skill(slot: int) -> BattleTurn:
	if not can_use_skill(slot) or target_slot() < 0:
		return null
	var result: BattleTurn = BattleTurn.new()
	result.is_skill_action = true
	result.target_slot = BattleBalance.select_target(skills[slot], _enemies, target_slot())
	var previous_health: Array[int] = enemy_health.duplicate()
	state = Constants.BattleState.RESOLVING
	_resolving_skill = true
	action_id += 1
	charges[slot] = 0
	result.skills.append(_activate_skill(skills[slot], slot, result.target_slot))
	skills_triggered += 1
	if skill_slots[slot].kind != Constants.SkillKind.SUPPORT:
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
	elif not _pending_forms.is_empty() and alive_count() == 0:
		_advance_question_after_phase = advance_question
		_next_presentation()
	elif alive_count() == 0:
		waves_completed += 1
		if waves_completed == waves.size():
			state = Constants.BattleState.VICTORY
		else:
			wave_index = waves_completed
			_spawn_wave()
			_advance_question_after_phase = advance_question
			_next_presentation()
	else:
		state = Constants.BattleState.AWAITING_ANSWER
	if state == Constants.BattleState.AWAITING_ANSWER and advance_question:
		_next_question()
		_advance_question_after_phase = false
	if is_finished():
		reward = BattleBalance.reward(self)


func finish_presentation() -> bool:
	if state not in [Constants.BattleState.FORM_TRANSITION, Constants.BattleState.SUMMONING]:
		return false
	if state == Constants.BattleState.FORM_TRANSITION:
		_phase_indices[transition_slot] += 1
		_set_form(transition_slot)
		_queue_summons(transition_slot)
	_next_presentation()
	if state == Constants.BattleState.AWAITING_ANSWER and _advance_question_after_phase:
		_next_question()
		_advance_question_after_phase = false
	return true


func hit_damage() -> int:
	return _player.attack_power()


func counter_slot() -> int:
	for slot: int in _sources.size():
		if _sources[slot] != null and not _sources[slot].phases.is_empty() and enemy_health[slot] > 0:
			return slot
	return target_slot()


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
	var target: int = BattleBalance.select_target(skill, _enemies, target_slot())
	for effect: SkillEffectData in skill.effects:
		if effect.target in [SkillEffectData.Target.SELF, SkillEffectData.Target.PET]:
			continue
		for index: int in _enemies.size():
			if _enemies[index].health <= 0 or result.has(index):
				continue
			if effect.target != SkillEffectData.Target.OPPONENT or index == target:
				result.append(index)
	return result


func enemy_data(slot: int) -> EnemyData:
	return _enemies[slot].data as EnemyData


func has_next_form(slot: int) -> bool:
	return _sources[slot] != null and _phase_indices[slot] + 1 < _sources[slot].phases.size()


func is_form_actor(slot: int) -> bool:
	return _sources[slot] != null and not _sources[slot].phases.is_empty()


func enemy_money(slot: int) -> int:
	return _sources[slot].money_reward if _sources[slot] != null and not has_next_form(slot) else 0


func total_enemy_health() -> int:
	var total: int = 0
	for wave: BattleWaveData in waves:
		for enemy: EnemyData in wave.enemies:
			total += BattleBalance.enemy_total_health(enemy)
	return total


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
	for slot: int in result.defeated_slots:
		if has_next_form(slot):
			_pending_forms.append(slot)
		else:
			defeated_count += 1
			enemy_money_earned += enemy_money(slot)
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
	result.defense = defense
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


func _spawn_wave() -> void:
	for slot: int in _sources.size():
		_sources[slot] = null
		_phase_indices[slot] = -1
		_enemies[slot].configure(null, enemy_health, slot)
		enemy_health[slot] = 0
		enemy_generations[slot] += 1
	for enemy: EnemyData in waves[wave_index].enemies:
		var slot: int = _free_slot()
		# A transforming actor uses the authored large-actor position when available.
		if not enemy.phases.is_empty() and _sources[Constants.FORM_ACTOR_SLOT] == null:
			slot = Constants.FORM_ACTOR_SLOT
		_spawn_enemy(enemy, slot)


func _spawn_enemy(enemy: EnemyData, slot: int) -> void:
	_sources[slot] = enemy
	_phase_indices[slot] = -1
	_set_form(slot)
	_queue_summons(slot)


func _set_form(slot: int) -> void:
	var source: EnemyData = _sources[slot]
	var form: EnemyData = source if _phase_indices[slot] < 0 else source.phases[_phase_indices[slot]]
	_enemies[slot].configure(form, enemy_health, slot)
	enemy_health[slot] = form.max_health
	enemy_generations[slot] += 1


func _queue_summons(slot: int) -> void:
	if not enemy_data(slot).summons.is_empty():
		_pending_summons.append(slot)


func _free_slot() -> int:
	for slot: int in _sources.size():
		if _sources[slot] == null or (enemy_health[slot] == 0 and not _pending_forms.has(slot) and slot != transition_slot):
			return slot
	return -1


func _next_presentation() -> void:
	summoned_slots.clear()
	transition_id += 1
	if not _pending_summons.is_empty():
		transition_slot = _pending_summons.pop_front()
		state = Constants.BattleState.SUMMONING
		for helper: EnemyData in enemy_data(transition_slot).summons:
			var slot: int = _free_slot()
			_spawn_enemy(helper, slot)
			summoned_slots.append(slot)
	elif not _pending_forms.is_empty():
		transition_slot = _pending_forms.pop_front()
		state = Constants.BattleState.FORM_TRANSITION
	else:
		transition_slot = -1
		state = Constants.BattleState.AWAITING_ANSWER


func _next_question() -> void:
	if _last_correct:
		entry = _sampler.next_entry()
	options = _sampler.answer_options(entry)
	hint_visible = hint_charges > 0
	if hint_visible:
		_player.consume_status(SkillEffectData.Kind.HINT)



func _charge_slot(index: int) -> void:
	if index >= skill_slots.size():
		return
	var skill: SkillData = skills[index]
	var rule: SkillSlotData = skill_slots[index]
	if skill == null or not rule.accepts(skill) or rule.threshold <= 0:
		return
	charges[index] = mini(charges[index] + 1, rule.threshold)

func _activate_skill(skill: SkillData, skill_index: int, target: int) -> SkillActivation:
	var effect: SkillActivation = SkillActivation.new()
	effect.skill = skill
	effect.slot = skill_index
	effect.combo = combo
	var previous_pet_health: int = pet.actor.health if pet != null else 0
	var resolved: SkillEffectResult = BattleBalance.apply(skill, _player, _enemies, target, turns)
	_apply_action(resolved, _player, _enemies)
	effect.pet_state = pet.snapshot() if pet != null else null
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
		turn.burn_damage.append(_tick_actor(_enemies[slot], SkillEffectData.Kind.BURN, previous[slot]))
	turn.after_burn_health = enemy_health.duplicate()
	turn.after_burn_turns = enemy_burn_turns.duplicate()
	turn.after_burn_statuses = _capture_statuses()
	for slot: int in _enemies.size():
		turn.poison_damage.append(_tick_actor(_enemies[slot], SkillEffectData.Kind.POISON, previous[slot]))
		_tick_actor(_enemies[slot], SkillEffectData.Kind.WEAKEN, previous[slot])
		_enemies[slot].apply_snapshot(BattleBalance.tick_modifiers(_enemies[slot], previous[slot], turns))
		if _enemies[slot].health <= 0:
			_enemies[slot].statuses.clear()
	turn.after_enemy_statuses = _capture_statuses()


func _capture_statuses() -> BattleStatusSnapshot:
	var snapshot: BattleStatusSnapshot = BattleStatusSnapshot.new()
	snapshot.capture(_player, _enemies)
	snapshot.hint_visible = hint_visible
	return snapshot


func _apply_action(result: SkillEffectResult, caster: BattleCombatantState, opponents: Array[BattleCombatantState]) -> void:
	caster.apply_snapshot(result.caster)
	for index: int in opponents.size():
		opponents[index].apply_snapshot(result.opponents[index])


func _tick_actor(actor: BattleCombatantState, kind: SkillEffectData.Kind, previous: Dictionary[int, BattleStatusEffect]) -> int:
	var result: SkillEffectResult = BattleBalance.tick(actor, kind, previous, turns)
	actor.apply_snapshot(result.caster)
	return result.damage[0]


func _status_durations(kind: SkillEffectData.Kind) -> Array[int]:
	var result: Array[int] = []
	for actor: BattleCombatantState in _enemies:
		result.append(actor.status_turns(kind))
	return result
