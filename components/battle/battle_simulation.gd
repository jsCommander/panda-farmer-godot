class_name BattleSimulation extends RefCounted

# --- State ---

var _state: BattleSimulationState = BattleSimulationState.new()
var _waves: Array[BattleWaveData] = []
var _defeated: Array[bool] = []
var _opening: BattleSimulationResult

# --- Public ---

static func create(stats: CharacterData, slots: Array[SkillSlotData], waves: Array[BattleWaveData]) -> BattleSimulation:
	if stats == null:
		Log.log_error("BattleSimulation", "Cannot create battle: player stats are missing.")
		return null
	if slots.is_empty() or slots.has(null):
		Log.log_error("BattleSimulation", "Cannot create battle: skill slots are missing.")
		return null
	var basic_attacks: int = 0
	for slot: SkillSlotData in slots:
		if slot.trigger == Constants.SkillTrigger.CORRECT_ANSWER and slot.skill != null:
			basic_attacks += 1
	if basic_attacks != 1:
		Log.log_error("BattleSimulation", "Cannot create battle: assign exactly one basic attack.")
		return null
	if waves.is_empty():
		Log.log_error("BattleSimulation", "Cannot create battle: waves are missing.")
		return null
	for index: int in waves.size():
		var wave: BattleWaveData = waves[index]
		if wave == null or wave.enemies.is_empty() or wave.enemies.has(null):
			Log.log_error("BattleSimulation", "Cannot create battle: wave %d is missing enemies." % index)
			return null
		if wave.capacity() > Constants.MAX_ENEMIES:
			Log.log_error("BattleSimulation", "Cannot create battle: wave %d exceeds %d enemy slots." % [index, Constants.MAX_ENEMIES])
			return null
	var simulation: BattleSimulation = BattleSimulation.new()
	simulation._state.player.configure(stats, [stats.max_health], 0)
	simulation._state.skill_slots = slots.duplicate()
	simulation._state.charges.resize(slots.size())
	simulation._state.charges.fill(0)
	simulation._waves = waves.duplicate()
	for slot: int in Constants.MAX_ENEMIES:
		var enemy: BattleCombatantState = BattleCombatantState.new()
		enemy.configure(null, [0], 0)
		simulation._state.enemies.append(enemy)
		simulation._state.enemy_sources.append(null)
		simulation._state.enemy_forms.append(-1)
		simulation._defeated.append(false)
	var opening: BattleSimulationResult = BattleSimulationResult.new()
	if not simulation._spawn_wave(opening):
		return null
	opening.state = simulation.snapshot()
	simulation._opening = opening
	return simulation


func snapshot() -> BattleSimulationState:
	return _state.snapshot()


func opening_result() -> BattleSimulationResult:
	return _opening


func consume_hint() -> bool:
	if _state.player.status_turns(SkillEffectData.Kind.HINT) <= 0:
		return false
	_state.player.consume_status(SkillEffectData.Kind.HINT)
	return true


func execute_turn(type: Constants.BattleTurnType, skill_slot: int = -1) -> BattleSimulationResult:
	assert(not _waves.is_empty(), "BattleSimulation: use create() before executing a turn.")
	assert(not _state.is_finished(), "BattleSimulation: do not execute turns after the battle has finished.")
	assert(type != Constants.BattleTurnType.PLAYER_SKILL or can_use_skill(skill_slot),
		"BattleSimulation: only execute a skill offered as available by can_use_skill().")
	var result: BattleSimulationResult = BattleSimulationResult.new()
	var previous: Dictionary[int, Dictionary] = _capture_statuses()
	_state.turn_number += 1
	_update_combo_and_charges(type)
	match type:
		Constants.BattleTurnType.PLAYER_ATTACK:
			_execute_player_attack(result)
		Constants.BattleTurnType.ENEMY_ATTACK:
			_execute_enemy_attack(result)
		Constants.BattleTurnType.PLAYER_SKILL:
			_execute_player_skill(skill_slot, result)
	_tick_effects(previous, result)
	_resolve_defeats(result)
	_resolve_transitions(result)
	result.state = snapshot()
	return result


func is_skill_ready(slot: int) -> bool:
	return slot >= 0 and slot < _state.skill_slots.size() \
		and _state.skill_slots[slot].skill != null \
		and _state.skill_slots[slot].trigger != Constants.SkillTrigger.CORRECT_ANSWER \
		and _state.charges[slot] >= _state.skill_slots[slot].threshold


func can_use_skill(slot: int) -> bool:
	if _state.is_finished() or not is_skill_ready(slot):
		return false
	var skill: SkillData = _state.skill_slots[slot].skill
	var pet: BattleCombatantState = _state.player.pet
	for effect: SkillEffectData in skill.effects:
		if effect.target == SkillEffectData.Target.PET and (pet == null or pet.health <= 0):
			return false
		if skill.effects.size() == 1 and effect.kind == SkillEffectData.Kind.SUMMON and pet != null \
				and pet.form == pet.summon_data.forms.size() - 1 and pet.health >= pet.data.max_health:
			return false
	return not (skill.effects.size() == 1 and skill.has_effect(SkillEffectData.Kind.HEAL) \
		and _state.player.health >= _state.player.data.max_health)


func skill_targets(slot: int) -> Array[int]:
	var targets: Array[int] = []
	if slot < 0 or slot >= _state.skill_slots.size() or _state.is_finished():
		return targets
	var skill: SkillData = _state.skill_slots[slot].skill
	if skill == null:
		return targets
	var target: int = BattleBalance.select_target(skill, _state.enemies, _first_alive())
	for effect: SkillEffectData in skill.effects:
		if effect.target in [SkillEffectData.Target.SELF, SkillEffectData.Target.PET]:
			continue
		for index: int in _state.enemies.size():
			if _state.enemies[index].health > 0 and not targets.has(index) \
					and (effect.target != SkillEffectData.Target.OPPONENT or index == target):
				targets.append(index)
	return targets

# --- Private ---

func _update_combo_and_charges(type: Constants.BattleTurnType) -> void:
	if type == Constants.BattleTurnType.PLAYER_SKILL:
		return
	var success: bool = type == Constants.BattleTurnType.PLAYER_ATTACK
	if success:
		_state.successful_turns += 1
		_state.combo += 1
	else:
		_state.combo = 0
	for index: int in _state.skill_slots.size():
		var rule: SkillSlotData = _state.skill_slots[index]
		if rule.skill == null or rule.trigger == Constants.SkillTrigger.CORRECT_ANSWER:
			continue
		if success and rule.trigger in [Constants.SkillTrigger.CORRECT_CHARGE, Constants.SkillTrigger.COMBO_CHARGE] \
				or not success and rule.trigger == Constants.SkillTrigger.MISTAKE_CHARGE:
			_state.charges[index] = mini(_state.charges[index] + 1, rule.threshold)
		elif not success and rule.trigger == Constants.SkillTrigger.COMBO_CHARGE and not is_skill_ready(index):
			_state.charges[index] = 0


func _execute_player_attack(result: BattleSimulationResult) -> void:
	for rule: SkillSlotData in _state.skill_slots:
		if rule.trigger == Constants.SkillTrigger.CORRECT_ANSWER and rule.skill != null:
			_execute_action([rule.skill], Constants.BATTLE_PLAYER_SLOT, _state.enemies, _enemy_slots(), false, result)
	var pet: BattleCombatantState = _state.player.pet
	if pet != null and pet.health > 0 and _state.player.health > 0 and _first_alive() >= 0:
		pet.refresh_summoning(_state.player.stat_value(Constants.CombatStat.SUMMONING))
		_execute_action((pet.data as EnemyData).skills, Constants.BATTLE_PET_SLOT,
			_state.enemies, _enemy_slots(), false, result)


func _execute_enemy_attack(result: BattleSimulationResult) -> void:
	var source: int = _counter_slot()
	var target: int = Constants.BATTLE_PLAYER_SLOT
	if _state.player.pet != null and _state.player.pet.health > 0:
		target = Constants.BATTLE_PET_SLOT
	var opponents: Array[BattleCombatantState] = [_state.actor(target)]
	var slots: Array[int] = [target]
	_execute_action((_state.enemies[source].data as EnemyData).skills, source, opponents, slots, false, result)


func _execute_player_skill(slot: int, result: BattleSimulationResult) -> void:
	_state.charges[slot] = 0
	_execute_action([_state.skill_slots[slot].skill], Constants.BATTLE_PLAYER_SLOT,
		_state.enemies, _enemy_slots(), true, result)


func _execute_action(skills: Array[SkillData], source: int, opponents: Array[BattleCombatantState],
		opponent_slots: Array[int], direct_skill: bool, result: BattleSimulationResult) -> void:
	var caster: BattleCombatantState = _state.actor(source)
	var target: int = _first_alive() if source < 0 else 0
	if not direct_skill and _block_frozen_action(source, opponents, opponent_slots, target, result):
		return
	for skill: SkillData in skills:
		if caster.health <= 0:
			break
		var before: BattleSimulationState = snapshot()
		var selected: int = BattleBalance.select_target(skill, opponents, target)
		var resolved: SkillEffectResult = BattleBalance.apply(skill, caster, opponents, target, _state.turn_number)
		caster.apply_snapshot(resolved.caster)
		for index: int in opponents.size():
			opponents[index].apply_snapshot(resolved.opponents[index])
		result.events.append(BattleSimulationResult.SkillUsed.new(source, skill,
			_action_targets(skill, source, opponent_slots, selected, resolved, before)))
		_record_actor_changes(before, result, SkillEffectData.Kind.DAMAGE,
			source if resolved.reflected > 0 else Constants.BATTLE_NO_SLOT)


func _block_frozen_action(source: int, opponents: Array[BattleCombatantState], opponent_slots: Array[int],
		target: int, result: BattleSimulationResult) -> bool:
	if target < 0:
		return false
	var protector: BattleCombatantState = opponents[target]
	# A player's freeze also protects their pet from an enemy action.
	if source >= 0 and opponent_slots[target] == Constants.BATTLE_PET_SLOT \
			and _state.player.status_turns(SkillEffectData.Kind.FREEZE) > 0:
		protector = _state.player
	if protector.status_turns(SkillEffectData.Kind.FREEZE) <= 0:
		return false
	var before: BattleSimulationState = snapshot()
	protector.consume_status(SkillEffectData.Kind.FREEZE)
	result.events.append(BattleSimulationResult.ActionBlocked.new(source, opponent_slots[target], SkillEffectData.Kind.FREEZE))
	_record_actor_changes(before, result)
	return true


func _action_targets(skill: SkillData, source: int, opponent_slots: Array[int], target: int,
		resolved: SkillEffectResult, before: BattleSimulationState) -> Array[int]:
	var targets: Array[int] = []
	for index: int in opponent_slots.size():
		if resolved.damage[index] > 0 or not resolved.applied[index].is_empty() \
				or before.actor(opponent_slots[index]).shield_amount() > resolved.opponents[index].shield_amount():
			targets.append(opponent_slots[index])
	for effect: SkillEffectData in skill.effects:
		var slot: int = source
		if effect.target == SkillEffectData.Target.PET:
			slot = Constants.BATTLE_PET_SLOT
		elif effect.target != SkillEffectData.Target.SELF:
			continue
		if not targets.has(slot):
			targets.append(slot)
	if targets.is_empty() and target >= 0:
		targets.append(opponent_slots[target])
	return targets


func _record_actor_changes(before: BattleSimulationState, result: BattleSimulationResult,
		cause: SkillEffectData.Kind = SkillEffectData.Kind.DAMAGE, reflected_slot: int = Constants.BATTLE_NO_SLOT) -> void:
	for slot: int in _actor_slots():
		var actor: BattleCombatantState = _state.actor(slot)
		var previous: BattleCombatantState = before.actor(slot)
		if actor == null:
			continue
		if slot == Constants.BATTLE_PET_SLOT and (previous == null or before.player.pet.form != _state.player.pet.form):
			var type: Constants.BattleEventType = Constants.BattleEventType.ACTOR_SPAWNED if previous == null \
				else Constants.BattleEventType.ACTOR_FORM_CHANGED
			result.events.append(BattleSimulationResult.ActorChanged.new(type, slot, actor, _state.player.pet.form,
				Constants.BATTLE_PLAYER_SLOT))
			continue
		if previous != null and actor.shield_amount() < previous.shield_amount():
			result.events.append(BattleSimulationResult.DamageAbsorbed.new(slot,
				previous.shield_amount() - actor.shield_amount()))
		if previous != null and previous.health != actor.health:
			var effect: SkillEffectData.Kind = SkillEffectData.Kind.REFLECT if slot == reflected_slot else cause
			if actor.health > previous.health:
				effect = SkillEffectData.Kind.HEAL
			result.events.append(BattleSimulationResult.HealthChanged.new(slot, previous.health, actor.health, effect))
		if previous != null:
			_record_status_changes(slot, previous, actor, result)


func _record_status_changes(slot: int, before: BattleCombatantState, after: BattleCombatantState,
		result: BattleSimulationResult) -> void:
	for id: int in after.statuses:
		var status: BattleStatusEffect = after.statuses[id]
		if not before.statuses.has(id):
			result.events.append(BattleSimulationResult.StatusChanged.new(Constants.BattleEventType.STATUS_APPLIED, slot, status))
		else:
			var previous: BattleStatusEffect = before.statuses[id]
			if status.remaining != previous.remaining or status.power != previous.power \
					or status.application_revision != previous.application_revision:
				result.events.append(BattleSimulationResult.StatusChanged.new(Constants.BattleEventType.STATUS_CHANGED, slot, status))
	for id: int in before.statuses:
		if not after.statuses.has(id):
			var removed: BattleStatusEffect = before.statuses[id].snapshot()
			removed.remaining = 0
			result.events.append(BattleSimulationResult.StatusChanged.new(Constants.BattleEventType.STATUS_REMOVED, slot, removed))


func _capture_statuses() -> Dictionary[int, Dictionary]:
	var previous: Dictionary[int, Dictionary] = {}
	for slot: int in _actor_slots():
		var actor: BattleCombatantState = _state.actor(slot)
		if actor != null:
			previous[slot] = actor.snapshot_statuses()
	return previous


func _tick_effects(previous: Dictionary[int, Dictionary], result: BattleSimulationResult) -> void:
	for slot: int in _actor_slots():
		var actor: BattleCombatantState = _state.actor(slot)
		if actor == null or actor.health <= 0 or not previous.has(slot):
			continue
		var statuses: Dictionary[int, BattleStatusEffect] = previous[slot]
		for kind: SkillEffectData.Kind in [SkillEffectData.Kind.BURN, SkillEffectData.Kind.POISON,
				SkillEffectData.Kind.WEAKEN, SkillEffectData.Kind.MODIFY_STAT]:
			if actor.health <= 0 or not _has_tick(actor, statuses, kind):
				continue
			var before: BattleSimulationState = snapshot()
			result.events.append(BattleSimulationResult.EffectTicked.new(slot, kind))
			if kind == SkillEffectData.Kind.MODIFY_STAT:
				actor.apply_snapshot(BattleBalance.tick_modifiers(actor, statuses, _state.turn_number))
			else:
				var resolved: SkillEffectResult = BattleBalance.tick(actor, kind, statuses, _state.turn_number)
				actor.apply_snapshot(resolved.caster)
			_record_actor_changes(before, result, kind)


func _has_tick(actor: BattleCombatantState, previous: Dictionary[int, BattleStatusEffect], kind: SkillEffectData.Kind) -> bool:
	for status: BattleStatusEffect in previous.values():
		if status.data.kind == kind and status.remaining > 0 and status.refreshed_turn != _state.turn_number \
				and actor.statuses.has(status.instance_id) \
				and actor.statuses[status.instance_id].refreshed_turn != _state.turn_number:
			return true
	return false


func _resolve_defeats(result: BattleSimulationResult) -> void:
	for slot: int in _state.enemies.size():
		var enemy: BattleCombatantState = _state.enemies[slot]
		if enemy.data == null or enemy.health > 0 or _defeated[slot]:
			continue
		_defeated[slot] = true
		var before: BattleCombatantState = enemy.snapshot()
		enemy.statuses.clear()
		_record_status_changes(slot, before, enemy, result)
		result.events.append(BattleSimulationResult.ActorDefeated.new(slot, _state.enemy_sources[slot], _state.enemy_forms[slot]))
	if _state.player.pet != null and _state.player.pet.health <= 0:
		_state.player.pet = null
		result.events.append(BattleSimulationResult.ActorDefeated.new(Constants.BATTLE_PET_SLOT))
	if _state.player.health <= 0:
		var before: BattleCombatantState = _state.player.snapshot()
		_state.player.statuses.clear()
		_record_status_changes(Constants.BATTLE_PLAYER_SLOT, before, _state.player, result)
		result.events.append(BattleSimulationResult.ActorDefeated.new(Constants.BATTLE_PLAYER_SLOT))


func _resolve_transitions(result: BattleSimulationResult) -> void:
	if _state.player.health <= 0:
		_finish(Constants.BattleOutcome.DEFEAT, result)
		return
	if _first_alive() >= 0:
		return
	var forms: Array[int] = []
	for slot: int in _state.enemies.size():
		if _has_next_form(slot):
			forms.append(slot)
	if not forms.is_empty():
		for slot: int in forms:
			var previous: BattleCombatantState = _state.enemies[slot].snapshot()
			_state.enemy_forms[slot] += 1
			_set_form(slot)
			result.events.append(BattleSimulationResult.ActorChanged.new(Constants.BattleEventType.ACTOR_FORM_CHANGED,
				slot, _state.enemies[slot], _state.enemy_forms[slot], Constants.BATTLE_NO_SLOT, previous))
		for slot: int in forms:
			if not _spawn_summons(slot, result):
				return
		return
	if _state.wave_index + 1 == _waves.size():
		_finish(Constants.BattleOutcome.VICTORY, result)
	else:
		_state.wave_index += 1
		_spawn_wave(result)


func _finish(outcome: Constants.BattleOutcome, result: BattleSimulationResult) -> void:
	_state.outcome = outcome
	result.events.append(BattleSimulationResult.BattleFinished.new(outcome))


func _spawn_wave(result: BattleSimulationResult) -> bool:
	for slot: int in _state.enemies.size():
		_state.enemies[slot].configure(null, [0], 0)
		_state.enemy_sources[slot] = null
		_state.enemy_forms[slot] = -1
		_defeated[slot] = false
	result.events.append(BattleSimulationResult.WaveStarted.new(_state.wave_index))
	var roots: Array[int] = []
	var enemies: Array[EnemyData] = _waves[_state.wave_index].enemies
	var boss_index: int = -1
	for index: int in enemies.size():
		if not enemies[index].phases.is_empty():
			boss_index = index
			_spawn_enemy(enemies[index], Constants.FORM_ACTOR_SLOT, result)
			roots.append(Constants.FORM_ACTOR_SLOT)
			break
	for index: int in enemies.size():
		if index == boss_index:
			continue
		var slot: int = _free_slot()
		_spawn_enemy(enemies[index], slot, result)
		roots.append(slot)
	# Reserve every authored root before filling remaining slots with helpers.
	for slot: int in roots:
		if not _spawn_summons(slot, result):
			return false
	return true


func _spawn_enemy(enemy: EnemyData, slot: int, result: BattleSimulationResult,
		source_slot: int = Constants.BATTLE_NO_SLOT) -> void:
	_state.enemy_sources[slot] = enemy
	_state.enemy_forms[slot] = -1
	_set_form(slot)
	result.events.append(BattleSimulationResult.ActorChanged.new(Constants.BattleEventType.ACTOR_SPAWNED,
		slot, _state.enemies[slot], _state.enemy_forms[slot], source_slot))


func _set_form(slot: int) -> void:
	var source: EnemyData = _state.enemy_sources[slot]
	var form: EnemyData = source if _state.enemy_forms[slot] < 0 else source.phases[_state.enemy_forms[slot]]
	_state.enemies[slot].configure(form, [form.max_health], 0)
	_defeated[slot] = false


func _spawn_summons(source_slot: int, result: BattleSimulationResult) -> bool:
	var source: EnemyData = _state.enemies[source_slot].data as EnemyData
	for helper: EnemyData in source.summons:
		var slot: int = _free_slot()
		if slot < 0:
			Log.log_error("BattleSimulation", "No free enemy slot for a summon from slot %d." % source_slot)
			return false
		_spawn_enemy(helper, slot, result, source_slot)
		if not _spawn_summons(slot, result):
			return false
	return true


func _has_next_form(slot: int) -> bool:
	var source: EnemyData = _state.enemy_sources[slot]
	return source != null and _state.enemy_forms[slot] + 1 < source.phases.size()


func _free_slot() -> int:
	for slot: int in _state.enemies.size():
		if _state.enemy_sources[slot] == null or (_state.enemies[slot].health <= 0 and not _has_next_form(slot)):
			return slot
	return -1


func _first_alive() -> int:
	for slot: int in _state.enemies.size():
		if _state.enemies[slot].health > 0:
			return slot
	return -1


func _counter_slot() -> int:
	for slot: int in _state.enemies.size():
		if _state.enemies[slot].health > 0 and not _state.enemy_sources[slot].phases.is_empty():
			return slot
	return _first_alive()


func _enemy_slots() -> Array[int]:
	var slots: Array[int] = []
	for slot: int in _state.enemies.size():
		slots.append(slot)
	return slots


func _actor_slots() -> Array[int]:
	var slots: Array[int] = _enemy_slots()
	slots.append(Constants.BATTLE_PLAYER_SLOT)
	slots.append(Constants.BATTLE_PET_SLOT)
	return slots
