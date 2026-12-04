class_name BattleSimulation extends RefCounted

# --- State ---

var _state: BattleSimulationState = BattleSimulationState.new()
var _waves: Array[BattleWaveData] = []
var _defeated: Array[bool] = []
var _opening: BattleSimulationResult

# --- Public ---

static func create(stats: CharacterData, slots: Array[SkillSlotData], waves: Array[BattleWaveData]) -> BattleSimulation:
	assert(stats != null, "BattleSimulation: player stats are missing.")
	var stat_errors: PackedStringArray = stats.validate()
	assert(stat_errors.is_empty(), "BattleSimulation: invalid prepared player stats: %s" % "; ".join(stat_errors))
	assert(not slots.is_empty() and not slots.has(null), "BattleSimulation: skill slots are missing.")
	var basic_attacks: int = 0
	for slot: SkillSlotData in slots:
		if slot.trigger == Constants.SkillTrigger.CORRECT_ANSWER and slot.skill != null:
			basic_attacks += 1
	assert(basic_attacks == 1, "BattleSimulation: assign exactly one basic attack.")
	assert(not waves.is_empty(), "BattleSimulation: waves are missing.")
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
		simulation._defeated.append(false)
	var opening: BattleSimulationResult = BattleSimulationResult.new()
	simulation._spawn_wave(opening)
	opening.state = simulation.snapshot()
	simulation._opening = opening
	return simulation


func snapshot() -> BattleSimulationState:
	return _state.snapshot()


func opening_result() -> BattleSimulationResult:
	return _opening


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
	_tick_effects(type, previous, result)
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
	var has_recipient: bool = false
	for effect: SkillEffectData in skill.effects:
		if effect.target == SkillEffectData.Target.PET:
			has_recipient = has_recipient or (pet != null and pet.health > 0)
			continue
		if effect.kind == SkillEffectData.Kind.SUMMON and pet != null and pet.health > 0 \
				and pet.summon_data != skill.pet:
			return false
		has_recipient = true
	if not has_recipient:
		return false
	var recovery_only: bool = true
	for effect: SkillEffectData in skill.effects:
		recovery_only = recovery_only and effect.kind in [SkillEffectData.Kind.HEAL, SkillEffectData.Kind.CLEANSE]
	if recovery_only:
		return _recovery_available(skill)
	if skill.effects.size() == 1 and skill.has_effect(SkillEffectData.Kind.SHIELD):
		return _shield_available(skill.effects[0])
	return true


func skill_targets(slot: int) -> Array[int]:
	var targets: Array[int] = []
	if slot < 0 or slot >= _state.skill_slots.size() or _state.is_finished():
		return targets
	var skill: SkillData = _state.skill_slots[slot].skill
	if skill == null:
		return targets
	var target: int = BattleBalance.select_target(skill, _state.enemies, _first_alive())
	for effect: SkillEffectData in skill.effects:
		if effect.target in [SkillEffectData.Target.SELF, SkillEffectData.Target.PET, SkillEffectData.Target.ALL_ALLIES, SkillEffectData.Target.ALLY]:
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
		var before: BattleSimulationState = snapshot()
		pet.refresh_magic_scaling(_state.player.stat_value(Constants.CombatStat.MAGIC))
		_record_actor_changes(before, result)
		_execute_action((pet.data as EnemyData).skills, Constants.BATTLE_PET_SLOT,
			_state.enemies, _enemy_slots(), false, result)


func _execute_enemy_attack(result: BattleSimulationResult) -> void:
	var source: int = _counter_slot()
	_state.next_enemy_slot = (source + 1) % _state.enemies.size()
	var target: int = Constants.BATTLE_PLAYER_SLOT
	if _state.player.pet != null and _state.player.pet.health > 0:
		target = Constants.BATTLE_PET_SLOT
	var opponents: Array[BattleCombatantState] = [_state.actor(target)]
	var slots: Array[int] = [target]
	if target == Constants.BATTLE_PET_SLOT:
		opponents.append(_state.player)
		slots.append(Constants.BATTLE_PLAYER_SLOT)
	var enemy: EnemyData = _state.enemies[source].data as EnemyData
	_execute_action(enemy.skills, source, opponents, slots, false, result)


func _summon_enemies(summon: EnemySummonData, source: int, result: BattleSimulationResult) -> void:
	assert(source >= 0, "Enemy summon skills require an enemy caster, slot: %d." % source)
	for spawned: int in summon.count:
		var slot: int = _free_slot()
		if slot < 0:
			break
		_spawn_enemy(summon.variants[spawned % summon.variants.size()], slot, result, source)


func _recovery_available(skill: SkillData) -> bool:
	var allies: Array[BattleCombatantState] = [_state.player]
	if _state.player.pet != null and _state.player.pet.health > 0:
		allies.append(_state.player.pet)
	var chosen: BattleCombatantState = BattleBalance.select_ally(_state.player, allies)
	for effect: SkillEffectData in skill.effects:
		var recipients: Array[BattleCombatantState] = []
		if effect.target == SkillEffectData.Target.ALLY:
			recipients.append(chosen)
		elif effect.target == SkillEffectData.Target.ALL_ALLIES:
			recipients.assign(allies)
		elif effect.target == SkillEffectData.Target.SELF:
			recipients.append(_state.player)
		elif effect.target == SkillEffectData.Target.PET and _state.player.pet != null:
			recipients.append(_state.player.pet)
		for recipient: BattleCombatantState in recipients:
			if recipient.health <= 0:
				continue
			if effect.kind == SkillEffectData.Kind.HEAL and recipient.health < recipient.data.max_health:
				return true
			if effect.kind == SkillEffectData.Kind.CLEANSE and recipient.has_debuff():
				return true
	return false


func _shield_available(effect: SkillEffectData) -> bool:
	var allies: Array[BattleCombatantState] = [_state.player]
	if _state.player.pet != null and _state.player.pet.health > 0:
		allies.append(_state.player.pet)
	var recipients: Array[BattleCombatantState] = [_state.player]
	match effect.target:
		SkillEffectData.Target.ALLY:
			recipients = [BattleBalance.select_ally(_state.player, allies)]
		SkillEffectData.Target.PET:
			recipients = [_state.player.pet]
		SkillEffectData.Target.ALL_ALLIES:
			recipients = allies
	for recipient: BattleCombatantState in recipients:
		if recipient != null and recipient.health > 0 \
				and recipient.shield_amount() < mini(roundi(effect.magnitude), Constants.MAX_SHIELD):
			return true
	return false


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
		var allies: Array[BattleCombatantState] = []
		var ally_slots: Array[int] = [Constants.BATTLE_PLAYER_SLOT]
		if source >= 0:
			ally_slots = _enemy_slots()
		if source < 0 and _state.player.pet != null:
			ally_slots.append(Constants.BATTLE_PET_SLOT)
		for ally_slot: int in ally_slots:
			allies.append(_state.actor(ally_slot))
		var resolved: SkillEffectResult = BattleBalance.apply(skill, caster, opponents, target, _state.turn_number, allies)
		caster.apply_snapshot(resolved.caster)
		for index: int in allies.size():
			if allies[index] != caster:
				allies[index].apply_snapshot(resolved.allies[index])
		# The player snapshot owns a pet snapshot too. Apply its state first, then
		# the separately resolved pet recipient, so a protected player's unchanged
		# snapshot cannot restore the pet's pre-hit HP or erase its new statuses.
		for index: int in range(opponents.size() - 1, -1, -1):
			opponents[index].apply_snapshot(resolved.opponents[index])
		result.events.append(BattleSimulationResult.SkillUsed.new(source, skill,
			_action_targets(skill, source, opponent_slots, selected, resolved, before, ally_slots)))
		_record_actor_changes(before, result, SkillEffectData.Kind.DAMAGE,
			source if resolved.reflected > 0 else Constants.BATTLE_NO_SLOT)
		if caster.health > 0 and _state.player.health > 0:
			for summon: EnemySummonData in resolved.enemy_summons:
				_summon_enemies(summon, source, result)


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
		resolved: SkillEffectResult, before: BattleSimulationState, ally_slots: Array[int]) -> Array[int]:
	var targets: Array[int] = []
	for index: int in opponent_slots.size():
		if resolved.damage[index] > 0 or not resolved.applied[index].is_empty() \
				or before.actor(opponent_slots[index]).shield_amount() > resolved.opponents[index].shield_amount():
			targets.append(opponent_slots[index])
	for index: int in resolved.ally_targets:
		if not targets.has(ally_slots[index]):
			targets.append(ally_slots[index])
	for effect: SkillEffectData in skill.effects:
		if effect.target in [SkillEffectData.Target.ALL_ALLIES, SkillEffectData.Target.ALLY]:
			continue
		var slot: int = source
		if effect.target == SkillEffectData.Target.PET:
			if _state.player.pet == null or _state.player.pet.health <= 0:
				continue
			slot = Constants.BATTLE_PET_SLOT
		elif effect.target != SkillEffectData.Target.SELF:
			continue
		elif effect.kind == SkillEffectData.Kind.SUMMON and before.actor(source).pet != null \
				and not before.actor(source).pet.can_upgrade():
			slot = Constants.BATTLE_PET_SLOT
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
		if slot == Constants.BATTLE_PET_SLOT and previous == null:
			result.events.append(BattleSimulationResult.ActorChanged.new(slot, actor,
				Constants.BATTLE_PLAYER_SLOT))
			continue
		if slot == Constants.BATTLE_PET_SLOT and previous.form != actor.form:
			result.events.append(BattleSimulationResult.ActorChanged.new(slot, actor,
				Constants.BATTLE_PLAYER_SLOT, Constants.BattleEventType.ACTOR_FORM_CHANGED))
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


func _tick_effects(type: Constants.BattleTurnType, previous: Dictionary[int, Dictionary],
		result: BattleSimulationResult) -> void:
	if type == Constants.BattleTurnType.PLAYER_SKILL:
		return
	for slot: int in _actor_slots():
		var actor: BattleCombatantState = _state.actor(slot)
		if actor == null or actor.health <= 0 or not previous.has(slot):
			continue
		var statuses: Dictionary[int, BattleStatusEffect] = previous[slot]
		for kind: SkillEffectData.Kind in [SkillEffectData.Kind.BURN, SkillEffectData.Kind.POISON]:
			if type != Constants.BattleTurnType.PLAYER_ATTACK:
				continue
			if actor.health <= 0 or not _has_tick(actor, statuses, kind):
				continue
			# Periodic instances keep their own damage symbol, particles and sound.
			for status: BattleStatusEffect in statuses.values():
				if status.data.kind != kind or not _can_tick(actor, status):
					continue
				var before_tick: BattleSimulationState = snapshot()
				var instance: Dictionary[int, BattleStatusEffect] = {status.instance_id: status}
				result.events.append(BattleSimulationResult.EffectTicked.new(slot, kind, status.data))
				var tick: SkillEffectResult = BattleBalance.tick(actor, kind, instance, _state.turn_number)
				actor.apply_snapshot(tick.caster)
				_record_actor_changes(before_tick, result, kind)


func _has_tick(actor: BattleCombatantState, previous: Dictionary[int, BattleStatusEffect], kind: SkillEffectData.Kind) -> bool:
	for status: BattleStatusEffect in previous.values():
		if status.data.kind == kind and _can_tick(actor, status):
			return true
	return false


func _can_tick(actor: BattleCombatantState, status: BattleStatusEffect) -> bool:
	return status.remaining > 0 and status.refreshed_turn != _state.turn_number \
		and actor.statuses.has(status.instance_id) \
		and actor.statuses[status.instance_id].refreshed_turn != _state.turn_number


func _resolve_defeats(result: BattleSimulationResult) -> void:
	for slot: int in _state.enemies.size():
		var enemy: BattleCombatantState = _state.enemies[slot]
		if enemy.data == null or enemy.health > 0 or _defeated[slot]:
			continue
		_defeated[slot] = true
		var before: BattleCombatantState = enemy.snapshot()
		enemy.clear_statuses()
		_record_status_changes(slot, before, enemy, result)
		result.events.append(BattleSimulationResult.ActorDefeated.new(slot, enemy.data as EnemyData))
	if _state.player.pet != null and _state.player.pet.health <= 0:
		_state.player.pet = null
		result.events.append(BattleSimulationResult.ActorDefeated.new(Constants.BATTLE_PET_SLOT))
	if _state.player.health <= 0:
		var before: BattleCombatantState = _state.player.snapshot()
		_state.player.clear_statuses()
		_record_status_changes(Constants.BATTLE_PLAYER_SLOT, before, _state.player, result)
		result.events.append(BattleSimulationResult.ActorDefeated.new(Constants.BATTLE_PLAYER_SLOT))


func _resolve_transitions(result: BattleSimulationResult) -> void:
	if _state.player.health <= 0:
		_finish(Constants.BattleOutcome.DEFEAT, result)
		return
	if _first_alive() >= 0:
		return
	if _state.wave_index + 1 == _waves.size():
		_finish(Constants.BattleOutcome.VICTORY, result)
	else:
		_state.wave_index += 1
		_spawn_wave(result)


func _finish(outcome: Constants.BattleOutcome, result: BattleSimulationResult) -> void:
	_state.outcome = outcome
	result.events.append(BattleSimulationResult.BattleFinished.new(outcome))


func _spawn_wave(result: BattleSimulationResult) -> void:
	for slot: int in _state.enemies.size():
		_state.enemies[slot].configure(null, [0], 0)
		_defeated[slot] = false
	_state.next_enemy_slot = 0
	result.events.append(BattleSimulationResult.WaveStarted.new(_state.wave_index))
	var enemies: Array[EnemyData] = _waves[_state.wave_index].enemies
	var boss_index: int = -1
	for index: int in enemies.size():
		if enemies[index].role == Constants.EnemyRole.BOSS:
			boss_index = index
			_spawn_enemy(enemies[index], Constants.FORM_ACTOR_SLOT, result)
			break
	for index: int in enemies.size():
		if index == boss_index:
			continue
		var slot: int = _free_slot()
		_spawn_enemy(enemies[index], slot, result)


func _spawn_enemy(enemy: EnemyData, slot: int, result: BattleSimulationResult,
		source_slot: int = Constants.BATTLE_NO_SLOT) -> void:
	assert(slot >= 0, "BattleSimulation: no free enemy slot for %s in wave %d (source slot %d)." % [enemy.id, _state.wave_index, source_slot])
	_state.enemies[slot].configure(enemy, [enemy.max_health], 0)
	_defeated[slot] = false
	result.events.append(BattleSimulationResult.ActorChanged.new(slot, _state.enemies[slot], source_slot))


func _free_slot() -> int:
	var capacity: int = Constants.MAX_BOSS_ENEMIES if _waves[_state.wave_index].boss() != null else Constants.MAX_ENEMIES
	for slot: int in capacity:
		if _state.enemies[slot].health <= 0:
			return slot
	return -1


func _first_alive() -> int:
	for slot: int in _state.enemies.size():
		if _state.enemies[slot].health > 0:
			return slot
	return -1


func _counter_slot() -> int:
	for offset: int in _state.enemies.size():
		var slot: int = (_state.next_enemy_slot + offset) % _state.enemies.size()
		if _state.enemies[slot].health > 0:
			return slot
	return -1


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
