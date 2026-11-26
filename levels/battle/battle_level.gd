class_name BattleLevel extends BaseLevel

# --- Constants ---

const RESULT_DIALOG: PackedScene = preload("res://components/ui/dialog_battle_result/ui_dialog_battle_result.tscn")
const FEEDBACK: BattleFeedback = preload("res://game_data/battle/default_feedback.tres")
const SHIELD_ICON: Texture2D = preload("res://assets/battle/icons/skills/shield.png")
const HEAL_ICON: Texture2D = preload("res://assets/battle/icons/skills/heal.png")
const ICE_ICON: Texture2D = preload("res://assets/battle/icons/skills/ice.png")
const IMPACT_PARTICLE: Texture2D = preload("res://assets/battle/effects/particles/impact.png")
const THORN_PARTICLE: Texture2D = preload("res://assets/battle/effects/particles/thorn.png")
const FORM_FORMATION: Array[Vector2] = [Vector2(830, 630), Vector2(830, 1000),
	Vector2(1070, 630), Vector2(1070, 1000), Vector2(1540, 950), Vector2(1540, 950)]

# --- Exports ---

@export var level_data: CampaignLevelData
@export var use_campaign_selection: bool = true
@export var record_rewards: bool = true
@export var record_learning: bool = true
@export_group("Shared particle motions")
@export var radial_particles: PackedScene
@export var rising_particles: PackedScene
@export var projectile_particles: PackedScene

# --- @onready ---

@onready var background: Sprite2D = %Background
@onready var arena: Node2D = %Arena
@onready var player: BattleFighter = %Player
@onready var enemies: Array[BattleFighter] = [%Enemy1, %Enemy2, %Enemy3, %Enemy4, %Enemy5, %Enemy6]
@onready var hit_stop: HitStop = %HitStop
@onready var pet_visual: BattleFighter = %Pet
@onready var effect_pool: EffectPool = %EffectPool

# --- State ---

var simulation: BattleSimulation
var level_id: String = ""
var player_stats: CharacterData
var skill_slots: Array[SkillSlotData] = []
var waves: Array[BattleWaveData] = []
var question_pool: Dictionary[LearningQuestion, LearningTopic] = {}
var reward_money: int = 0
var battle_id: int = 0
var state: Constants.BattleState = Constants.BattleState.RESOLVING
var turns: int = 0
var action_id: int = 0
var correct_answers: int = 0
var offensive_skills_triggered: int = 0
var enemy_money_earned: int = 0
var enemy_money_claimed: int = 0
var total_damage_dealt: int = 0
var hint_visible: bool = false
var reward: BattleReward
var _combat: BattleSimulationState
var _question_picker: QuestionPicker
var _current_question: QuestionPicker.Result
var _action_type: Constants.BattleTurnType = Constants.BattleTurnType.PLAYER_ATTACK
var _skill_slot: int = -1
var _opening: bool = false
var _zone_access: Array[bool] = []
var _dialog_battle_id: int = -1
var _leaving: bool = false
var _sequence: Tween
var _shake: Tween
var _home_positions: Array[Vector2] = []
var _view: BattleSimulationState
var _active_action: BattleSimulationResult.SkillUsed
var _active_tick_effect: SkillEffectData
var _phased: bool = false

var question: LearningQuestion:
	get:
		return _current_question.question
var options: Array[String]:
	get:
		return _current_question.options
var correct_slot: int:
	get:
		return _current_question.correct_slot
var answer_revealed: bool:
	get:
		return hint_visible
var player_health: int:
	get:
		return _combat.player.health
var enemy_health: Array[int]:
	get:
		var health: Array[int] = []
		for enemy: BattleCombatantState in _combat.enemies:
			health.append(enemy.health)
		return health
var charges: Array[int]:
	get:
		return _combat.charges.duplicate()
var wave_index: int:
	get:
		return _combat.wave_index
var waves_completed: int:
	get:
		return waves.size() if _combat.outcome == Constants.BattleOutcome.VICTORY else wave_index
var pet: BattleCombatantState:
	get:
		return _combat.player.pet
var shield: int:
	get:
		return _combat.player.shield_amount()
var defense: float:
	get:
		return _combat.player.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE)
var magic_defense: float:
	get:
		return _combat.player.stat_value(Constants.CombatStat.MAGIC_DEFENSE)
var freeze_charges: int:
	get:
		return _combat.player.status_turns(SkillEffectData.Kind.FREEZE)
var player_poison_turns: int:
	get:
		return _combat.player.status_turns(SkillEffectData.Kind.POISON, false)
var player_burn_turns: int:
	get:
		return _combat.player.status_turns(SkillEffectData.Kind.BURN, false)
var player_weakness_turns: int:
	get:
		return maxi(_combat.player.modifier_turns(Constants.CombatStat.STRENGTH, -1, false),
			_combat.player.modifier_turns(Constants.CombatStat.MAGIC, -1, false))
var enemy_burn_turns: Array[int]:
	get:
		return _status_durations(SkillEffectData.Kind.BURN)

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	for enemy: BattleFighter in enemies:
		_home_positions.append(enemy.home_position)
	SB.answer_selected.connect(_on_answer_selected)
	SB.skill_use_requested.connect(_on_skill_use_requested)
	SB.restart_requested.connect(_on_restart_requested)
	SB.map_requested.connect(_on_map_requested)
	SB.skill_preview_requested.connect(_on_skill_preview_requested)
	var selected: CampaignLevelData = PD.selected_level() if use_campaign_selection else null
	if selected != null and not PD.campaign.is_level_unlocked(selected.id):
		_on_map_requested()
		return
	if selected != null:
		level_data = selected
	if use_campaign_selection and level_data != null:
		PD.visit_level(level_data.id)
	if level_data != null and level_data.background_texture != null:
		# Keep the scene's authored coverage, regardless of the source image size.
		var authored_size: Vector2 = background.texture.get_size() * background.scale
		background.texture = level_data.background_texture
		background.scale = authored_size / background.texture.get_size()
	start(level_data, PD.effective_stats, PD.player.skill_slots)


# --- Handlers ---

func _on_map_requested() -> void:
	_leaving = true
	dialog_manager.close_dialog()
	AM.stop_battle_sfx()
	get_tree().change_scene_to_file.call_deferred(Constants.MAP_SCENE)


func _on_answer_selected(slot: int) -> void:
	if simulation == null or get_tree().paused or _leaving:
		return
	if state != Constants.BattleState.AWAITING_ANSWER or slot < 0 or slot >= options.size():
		return
	var correct: bool = slot == correct_slot
	_action_type = Constants.BattleTurnType.PLAYER_ATTACK if correct else Constants.BattleTurnType.ENEMY_ATTACK
	_opening = false
	_skill_slot = -1
	var result: BattleSimulationResult = simulation.execute_turn(_action_type)
	_begin_result(result)
	_question_picker.record_answer(correct, answer_revealed)
	Log.log_info(name, "Answer %d: %s → %s (%s)" % [turns, question.text,
		options[slot], "hit" if correct else "blocked"])
	SB.answer_submitted.emit(slot, correct)
	SB.combat_started.emit(result)
	_present_result(result)


func _on_skill_use_requested(slot: int) -> void:
	if simulation == null or get_tree().paused or _leaving:
		return
	if not can_use_skill(slot):
		return
	_action_type = Constants.BattleTurnType.PLAYER_SKILL
	_opening = false
	_skill_slot = slot
	var result: BattleSimulationResult = simulation.execute_turn(_action_type, slot)
	_begin_result(result)
	Log.log_info(name, "Applying skill: %s" % skill_slots[slot].skill.id)
	SB.combat_started.emit(result)
	_present_result(result)


func _on_restart_requested() -> void:
	if level_data != null and not _leaving:
		start(level_data, player_stats, skill_slots)


func _on_turn_presented(run_id: int, token: int) -> void:
	if battle_id != run_id or action_id != token or _leaving:
		return
	if state != Constants.BattleState.RESOLVING:
		return
	_finish_playback()
	if is_finished() and record_learning:
		SB.learning_progress_completed.emit(get_learning_progress())
	_publish_state()
	if is_finished():
		Log.log_info(name, "Battle finished: %s" % Constants.BattleState.find_key(state))
		AM.play_battle_sfx(Constants.Sfx.WIN if state == Constants.BattleState.VICTORY else Constants.Sfx.LOSE)
		if record_rewards:
			PD.complete_battle(self, level_id)
		SB.battle_finished.emit(self)
		_show_battle_dialog()
	else:
		SB.question_changed.emit(self)


func _on_skill_preview_requested(slot: int) -> void:
	var targets: Array[int] = []
	if simulation != null and state == Constants.BattleState.AWAITING_ANSWER:
		targets = simulation.skill_targets(slot)
	for index: int in enemies.size():
		enemies[index].highlight_target(targets.has(index))


# --- Public ---

func start(data: CampaignLevelData, stats: CharacterData, slots: Array[SkillSlotData]) -> void:
	assert(data != null, "BattleLevel: assign campaign level data before starting a battle.")
	var combat: BattleSimulation = BattleSimulation.create(stats, slots, data.waves)
	var slot_ids: Dictionary[String, bool] = {}
	for slot: SkillSlotData in slots:
		assert(not slot_ids.has(slot.id), "BattleLevel %s: duplicate skill slot id: %s" % [data.id, slot.id])
		slot_ids[slot.id] = true
		assert(slot.accepts(slot.skill), "BattleLevel %s: assigned skill does not fit slot %s." % [data.id, slot.id])
	var pool: Dictionary[LearningQuestion, LearningTopic] = PD.campaign.learning_questions(data)
	assert(not pool.is_empty(), "BattleLevel %s: learning question pool is empty." % data.id)
	var picker: QuestionPicker = QuestionPicker.new(pool, PD.player.learning_snapshot(), data.is_boss)
	level_data = data
	level_id = data.id
	player_stats = stats
	skill_slots = slots
	waves = data.waves
	reward_money = data.reward_money
	battle_id += 1
	# Invalidate awaiting modal results before closing the old dialog.
	simulation = combat
	dialog_manager.close_dialog()
	_dialog_battle_id = -1
	_zone_access.clear()
	for index: int in PD.campaign.zones.size():
		_zone_access.append(PD.campaign.is_zone_unlocked(index))
	_reset_attempt()
	_combat = simulation.snapshot()
	_question_picker = picker
	question_pool = pool
	_current_question = _question_picker.get_next_question()
	_opening = true
	var opening: BattleSimulationResult = simulation.opening_result()
	_begin_result(opening)
	for enemy: BattleCombatantState in _view.enemies:
		enemy.configure(null, [0], 0)
	Log.log_info(name, "Starting battle: %s" % level_id)
	SB.battle_started.emit()
	SB.battle_changed.emit(self)
	SB.question_changed.emit(self)
	SB.combat_started.emit(opening)
	_present_result(opening)


func can_use_skill(slot: int) -> bool:
	return state == Constants.BattleState.AWAITING_ANSWER and simulation.can_use_skill(slot)


func hit_damage() -> int:
	return _combat.player.attack_power()


func player_stat_value(stat: Constants.CombatStat) -> float:
	return _combat.player.stat_value(stat)


func enemy_data(slot: int) -> EnemyData:
	return _combat.enemies[slot].data as EnemyData


func total_enemy_health() -> int:
	var total: int = 0
	for wave: BattleWaveData in waves:
		for enemy: EnemyData in wave.enemies:
			total += BattleBalance.enemy_total_health(enemy)
	return total


func alive_count() -> int:
	var count: int = 0
	for enemy: BattleCombatantState in _combat.enemies:
		count += int(enemy.health > 0)
	return count


func is_finished() -> bool:
	return state in [Constants.BattleState.VICTORY, Constants.BattleState.DEFEAT]


func question_topic() -> LearningTopic:
	return _current_question.topic


func get_learning_progress() -> Dictionary:
	return _question_picker.get_progress()


# --- Private ---

func _show_battle_dialog() -> void:
	var current: int = battle_id
	if _dialog_battle_id == current:
		return
	_dialog_battle_id = current
	while is_inside_tree() and not _leaving and not _quitting and current == battle_id:
		if not is_finished():
			break
		# An already-open pause/console keeps ownership until it closes.
		if dialog_manager.is_open:
			await dialog_manager.current_dialog.finished
			continue
		var data: Dictionary = BattleText.result(self, PD.campaign, _zone_access, level_id)
		var result: Dictionary = await open_modal(RESULT_DIALOG, data)
		if current != battle_id or _leaving or _quitting:
			return
		if result.get("pause", false):
			await open_pause()
		elif result.get("retry", false):
			_on_restart_requested()
			return
		elif result.get("map", false):
			SB.map_requested.emit()
			return
	if _dialog_battle_id == current:
		_dialog_battle_id = -1


func _reset_attempt() -> void:
	turns = 0
	action_id = 0
	correct_answers = 0
	offensive_skills_triggered = 0
	enemy_money_earned = 0
	enemy_money_claimed = 0
	total_damage_dealt = 0
	hint_visible = false
	reward = null
	_skill_slot = -1
	_action_type = Constants.BattleTurnType.PLAYER_ATTACK
	_active_action = null
	_active_tick_effect = null
	_phased = false
	hit_stop.cancel()
	if _sequence != null:
		_sequence.kill()
	if _shake != null:
		_shake.kill()
	effect_pool.clear_all()
	arena.position = Vector2.ZERO
	pet_visual.reset_effects()
	pet_visual.hide()
	player.configure_player(player_stats)
	for slot: int in enemies.size():
		enemies[slot].reset_effects()
		enemies[slot].set_formation(_home_positions[slot])
		enemies[slot].hide()
		enemies[slot].set_selectable(false)


func _begin_result(result: BattleSimulationResult) -> void:
	state = Constants.BattleState.RESOLVING
	action_id += 1
	if not _opening:
		if _action_type == Constants.BattleTurnType.PLAYER_SKILL:
			if skill_slots[_skill_slot].kind in [Constants.SkillKind.ATTACK, Constants.SkillKind.ULTIMATE]:
				offensive_skills_triggered += 1
		else:
			turns += 1
			correct_answers += int(_action_type == Constants.BattleTurnType.PLAYER_ATTACK)
	_view = _combat.snapshot()
	_combat = result.state.snapshot()
	for event: BattleSimulationResult.Event in result.events:
		if event is BattleSimulationResult.HealthChanged:
			var change: BattleSimulationResult.HealthChanged = event as BattleSimulationResult.HealthChanged
			if change.slot >= 0:
				total_damage_dealt += maxi(0, change.previous_health - change.health)
		elif event is BattleSimulationResult.ActorDefeated:
			var defeated: BattleSimulationResult.ActorDefeated = event as BattleSimulationResult.ActorDefeated
			if defeated.enemy_source != null:
				enemy_money_earned += defeated.enemy_source.money_reward


func _finish_playback() -> void:
	match _combat.outcome:
		Constants.BattleOutcome.VICTORY:
			state = Constants.BattleState.VICTORY
		Constants.BattleOutcome.DEFEAT:
			state = Constants.BattleState.DEFEAT
		_:
			state = Constants.BattleState.AWAITING_ANSWER
	if is_finished():
		reward = BattleBalance.reward(_combat.outcome, turns, correct_answers, reward_money,
			enemy_money_earned, offensive_skills_triggered, total_damage_dealt, total_enemy_health())
	else:
		if not _opening and _action_type != Constants.BattleTurnType.PLAYER_SKILL:
			if _action_type == Constants.BattleTurnType.PLAYER_ATTACK:
				_current_question = _question_picker.get_next_question()
			hint_visible = simulation.consume_hint()
		elif not hint_visible:
			hint_visible = simulation.consume_hint()
		_combat = simulation.snapshot()
	_view = _combat.snapshot()
	player.show_health(_view.player.health)
	if _view.player.pet != null:
		pet_visual.show_health(_view.player.pet.health)
	else:
		pet_visual.hide()
	_show_statuses()


func _publish_state() -> void:
	if record_rewards:
		PD.record_encounters(self, level_id)
		PD.claim_enemy_money(self, level_id)
	SB.battle_changed.emit(self)


func _status_durations(kind: SkillEffectData.Kind) -> Array[int]:
	var durations: Array[int] = []
	for enemy: BattleCombatantState in _combat.enemies:
		durations.append(enemy.status_turns(kind))
	return durations


func _present_result(result: BattleSimulationResult) -> void:
	_on_skill_preview_requested(-1)
	_phased = false
	for actor: BattleCombatantState in _view.enemies:
		if actor.data is EnemyData and (actor.data as EnemyData).role == Constants.EnemyRole.BOSS:
			_phased = true
	_sequence = create_tween()
	_sequence.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if not _opening and _action_type != Constants.BattleTurnType.PLAYER_SKILL:
		AM.play_battle_sfx(Constants.Sfx.CORRECT if _action_type == Constants.BattleTurnType.PLAYER_ATTACK else Constants.Sfx.BLOCK)
	var index: int = 0
	while index < result.events.size():
		var event: BattleSimulationResult.Event = result.events[index]
		if event is BattleSimulationResult.SkillUsed:
			var used: BattleSimulationResult.SkillUsed = event as BattleSimulationResult.SkillUsed
			var target: int = used.target_slots[0] if not used.target_slots.is_empty() else used.source_slot
			var melee: bool = (used.source_slot == Constants.BATTLE_PLAYER_SLOT and _action_type != Constants.BattleTurnType.PLAYER_SKILL \
				or used.source_slot >= 0 and target < 0) and not used.skill.ranged
			_sequence.tween_callback(_start_skill.bind(used))
			var duration: float = _skill_duration(used)
			if melee:
				_sequence.tween_method(_move_attack.bind(used.source_slot, target, false), 0.0, 1.0, Constants.APPROACH_DURATION)
			else:
				_sequence.tween_interval(duration * 0.45)
			_sequence.tween_callback(_present_skill_particles.bind(used, true))
			index += 1
			while index < result.events.size() and _is_consequence(result.events[index]):
				_sequence.tween_callback(_present_event.bind(result.events[index]))
				index += 1
			_sequence.tween_interval(Constants.IMPACT_DURATION if melee else duration * 0.55)
			if melee:
				_sequence.tween_method(_move_attack.bind(used.source_slot, target, true), 0.0, 1.0, Constants.RETURN_DURATION)
			continue
		if event is BattleSimulationResult.ActorChanged:
			_queue_actor_change(event as BattleSimulationResult.ActorChanged)
		else:
			if event is BattleSimulationResult.WaveStarted and not _opening:
				_sequence.tween_interval(Constants.WAVE_TRANSITION_DURATION)
			_sequence.tween_callback(_present_event.bind(event))
			if event is BattleSimulationResult.EffectTicked:
				index += 1
				while index < result.events.size() and _is_consequence(result.events[index]):
					_sequence.tween_callback(_present_event.bind(result.events[index]))
					index += 1
				_sequence.tween_interval(Constants.STATUS_TICK_DURATION)
				continue
			if event is BattleSimulationResult.ActionBlocked:
				_sequence.tween_interval(Constants.IMPACT_DURATION)
		index += 1
	_sequence.tween_interval(Constants.FEEDBACK_DURATION)
	_sequence.tween_callback(_on_turn_presented.bind(battle_id, action_id))


func _is_consequence(event: BattleSimulationResult.Event) -> bool:
	return event is BattleSimulationResult.HealthChanged or event is BattleSimulationResult.DamageAbsorbed \
		or event is BattleSimulationResult.StatusChanged


func _skill_duration(used: BattleSimulationResult.SkillUsed) -> float:
	if used.source_slot == Constants.BATTLE_PLAYER_SLOT and _action_type == Constants.BattleTurnType.PLAYER_SKILL:
		return Constants.ULTIMATE_DURATION if used.skill.slot.kind == Constants.SkillKind.ULTIMATE else Constants.SKILL_DURATION
	return Constants.APPROACH_DURATION + Constants.IMPACT_DURATION


func _start_skill(used: BattleSimulationResult.SkillUsed) -> void:
	_active_action = used
	_active_tick_effect = null
	_present_skill_particles(used, false)
	if used.source_slot == Constants.BATTLE_PLAYER_SLOT and _action_type == Constants.BattleTurnType.PLAYER_SKILL:
		var sound: Constants.Sfx = [Constants.Sfx.SKILL_ATTACK, Constants.Sfx.SKILL_SUPPORT,
			Constants.Sfx.ULTIMATE, Constants.Sfx.SKILL_SUPPORT][used.skill.slot.kind]
		if used.skill.effect_type == Constants.SkillEffectType.POISON:
			sound = Constants.Sfx.POISON
		elif used.skill.effect_type == Constants.SkillEffectType.ICE:
			sound = Constants.Sfx.FREEZE
		AM.play_battle_sfx(sound)
		SB.skill_presented.emit(_skill_slot)
	else:
		var fighter: BattleFighter = _fighter(used.source_slot)
		fighter.punch(_skill_duration(used) if used.source_slot == Constants.BATTLE_PET_SLOT else Constants.IMPACT_DURATION)
		if not used.skill.ranged:
			AM.play_battle_sfx(Constants.Sfx.DASH)


func _present_skill_particles(used: BattleSimulationResult.SkillUsed, impact: bool) -> void:
	var skill: SkillData = used.skill
	var source: Vector2 = _fighter(used.source_slot).effect_position()
	for slot: int in _skill_particle_targets(used):
		var target: Vector2 = _fighter(slot).effect_position()
		if not impact:
			_show_particles(skill.cast_scene, skill.cast_texture, source, target)
		else:
			var outward: Vector2 = target + (target - source)
			_show_particles(skill.hit_scene, skill.hit_texture, target, outward)
			_show_particles(skill.after_hit_scene, skill.after_hit_texture, target, outward)


func _skill_particle_targets(used: BattleSimulationResult.SkillUsed) -> Array[int]:
	for effect: SkillEffectData in used.skill.effects:
		if effect.particles_on_opponents:
			var opponents: Array[int] = []
			if used.source_slot < 0:
				for slot: int in _view.enemies.size():
					if _view.enemies[slot].health > 0:
						opponents.append(slot)
			else:
				opponents.append(Constants.BATTLE_PLAYER_SLOT)
				if _view.player.pet != null:
					opponents.append(Constants.BATTLE_PET_SLOT)
			return opponents
	if used.skill.has_effect(SkillEffectData.Kind.DAMAGE):
		var opponents: Array[int] = []
		for slot: int in used.target_slots:
			if (slot < 0) != (used.source_slot < 0):
				opponents.append(slot)
		return opponents
	return used.target_slots


func _show_particles(scene: PackedScene, texture: Texture2D, origin: Vector2,
		target: Vector2 = Vector2.ZERO) -> void:
	if scene == null:
		return
	var data: ParticleEffectData = ParticleEffectData.new()
	data.texture = texture
	data.target = arena.to_global(target)
	data.emission_space = arena.global_transform
	effect_pool.show(arena.to_global(origin), scene, data)


func _move_attack(progress: float, source: int, target: int, returning: bool) -> void:
	var fighter: BattleFighter = _fighter(source)
	var destination: Vector2 = _fighter(target).home_position
	destination += Vector2(-230, 0) if source == Constants.BATTLE_PLAYER_SLOT else Vector2(220, 0)
	fighter.position = destination.lerp(fighter.home_position, progress) if returning \
		else fighter.home_position.lerp(destination, progress)


func _present_event(event: BattleSimulationResult.Event) -> void:
	if event is BattleSimulationResult.HealthChanged:
		_present_health(event as BattleSimulationResult.HealthChanged)
	elif event is BattleSimulationResult.StatusChanged:
		var changed: BattleSimulationResult.StatusChanged = event as BattleSimulationResult.StatusChanged
		var actor: BattleCombatantState = _view.actor(changed.slot)
		if actor != null:
			var previous: BattleStatusEffect = actor.statuses.get(changed.status.instance_id)
			var applied: bool = changed.type == Constants.BattleEventType.STATUS_APPLIED \
				or previous != null and previous.application_revision != changed.status.application_revision
			if changed.type == Constants.BattleEventType.STATUS_REMOVED:
				actor.remove_status(changed.status.instance_id)
			else:
				actor.apply_status_snapshot(changed.status)
			if applied:
				_present_effect_particles(changed.status.data, changed.slot)
			if changed.type == Constants.BattleEventType.STATUS_APPLIED and changed.slot == Constants.BATTLE_PLAYER_SLOT \
					and not changed.status.data.hidden:
				var amount: int = roundi(changed.status.power) if changed.status.data.kind == SkillEffectData.Kind.SHIELD else changed.status.remaining
				var text: String = "∞" if changed.status.remaining == -1 else "+%d" % amount
				player.impact(text, _active_action.skill.color if _active_action != null else Color.GREEN,
					Constants.IMPACT_DURATION, false, _active_action.skill.icon_texture if _active_action != null else null)
			_show_statuses()
	elif event is BattleSimulationResult.DamageAbsorbed:
		var absorbed: BattleSimulationResult.DamageAbsorbed = event as BattleSimulationResult.DamageAbsorbed
		_fighter(absorbed.slot).impact(str(absorbed.amount), FEEDBACK.block_color,
			Constants.IMPACT_DURATION, true, SHIELD_ICON)
		AM.play_battle_sfx(Constants.Sfx.BLOCK)
	elif event is BattleSimulationResult.EffectTicked:
		_active_action = null
		var tick: BattleSimulationResult.EffectTicked = event as BattleSimulationResult.EffectTicked
		_active_tick_effect = tick.effect
		if tick.effect_kind in [SkillEffectData.Kind.BURN, SkillEffectData.Kind.POISON]:
			assert(tick.effect != null, "Periodic playback requires its concrete SkillEffectData.")
			if not tick.effect.hidden:
				AM.play_battle_sfx(tick.effect.tick_sfx)
	elif event is BattleSimulationResult.ActionBlocked:
		var blocked: BattleSimulationResult.ActionBlocked = event as BattleSimulationResult.ActionBlocked
		_fighter(blocked.source_slot).impact("0", Color.SKY_BLUE, Constants.IMPACT_EFFECT_DURATION, true, ICE_ICON)
		AM.play_battle_sfx(Constants.Sfx.FREEZE)
	elif event is BattleSimulationResult.ActorDefeated:
		_present_defeat(event as BattleSimulationResult.ActorDefeated)
	elif event is BattleSimulationResult.WaveStarted:
		var wave: BattleSimulationResult.WaveStarted = event as BattleSimulationResult.WaveStarted
		_view.wave_index = wave.wave_index
		_phased = waves[wave.wave_index].boss() != null
		for slot: int in enemies.size():
			if not _phased or slot != Constants.FORM_ACTOR_SLOT:
				enemies[slot].hide()
			_view.enemies[slot].configure(null, [0], 0)


func _present_health(change: BattleSimulationResult.HealthChanged) -> void:
	var actor: BattleCombatantState = _view.actor(change.slot)
	if actor == null:
		return
	actor.health = change.health
	var delta: int = change.health - change.previous_health
	var fighter: BattleFighter = _fighter(change.slot)
	fighter.show_health(change.health)
	if delta < 0:
		var data: DamageTextData = DamageTextData.new()
		data.number = -delta
		data.damage_type = _damage_symbol(change)
		fighter.impact_damage(data, Constants.IMPACT_DURATION)
	else:
		var color: Color = _active_action.skill.color if _active_action != null and change.slot >= 0 else Color.GREEN
		fighter.impact("+%d" % delta, color, Constants.IMPACT_DURATION, false, HEAL_ICON)
		if _active_action != null:
			for effect: SkillEffectData in _active_action.skill.effects:
				if effect.kind == SkillEffectData.Kind.HEAL:
					_present_effect_particles(effect, change.slot)
					break
	if change.slot == Constants.BATTLE_PLAYER_SLOT:
		SB.player_health_presented.emit(change.health)
	if delta < 0:
		if change.cause in [SkillEffectData.Kind.BURN, SkillEffectData.Kind.POISON]:
			if not _active_tick_effect.hidden:
				_show_particles(_active_tick_effect.tick_scene, _active_tick_effect.tick_texture, _effect_position(change.slot))
		elif _active_action == null or change.cause != SkillEffectData.Kind.DAMAGE:
			var texture: Texture2D = THORN_PARTICLE if change.cause == SkillEffectData.Kind.REFLECT else IMPACT_PARTICLE
			_show_particles(radial_particles, texture, _effect_position(change.slot))
		if change.cause not in [SkillEffectData.Kind.BURN, SkillEffectData.Kind.POISON]:
			AM.play_battle_sfx(Constants.Sfx.HIT if change.slot >= 0 else Constants.Sfx.COUNTER)
			hit_stop.play()
			_shake_arena(Constants.SHAKE_STRENGTH)


func _damage_symbol(change: BattleSimulationResult.HealthChanged) -> Constants.DamageSymbol:
	if change.cause in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN]:
		return _active_tick_effect.resolved_damage_symbol()
	if change.cause == SkillEffectData.Kind.REFLECT:
		for slot: int in _active_action.target_slots:
			for status: BattleStatusEffect in _view.actor(slot).statuses.values():
				if status.data.kind == SkillEffectData.Kind.REFLECT:
					return status.data.resolved_damage_symbol()
	elif _active_action != null:
		for effect: SkillEffectData in _active_action.skill.effects:
			if effect.kind == change.cause and effect.deals_damage():
				return effect.resolved_damage_symbol()
	return Constants.DamageSymbol.PHYSICAL


func _present_effect_particles(effect: SkillEffectData, recipient: int) -> void:
	if effect.hidden or effect.particle_scene == null:
		return
	var slots: Array[int] = []
	if not effect.particles_on_opponents:
		slots.append(recipient)
	elif recipient < 0:
		for slot: int in _view.enemies.size():
			if _view.enemies[slot].health > 0:
				slots.append(slot)
	else:
		slots.append(Constants.BATTLE_PLAYER_SLOT)
		if _view.player.pet != null:
			slots.append(Constants.BATTLE_PET_SLOT)
	for slot: int in slots:
		var actor: BattleCombatantState = _view.actor(slot)
		if actor == null or actor.health <= 0:
			continue
		_show_particles(effect.particle_scene, effect.particle_texture, _effect_position(slot))


func _queue_actor_change(change: BattleSimulationResult.ActorChanged) -> void:
	if change.slot == Constants.BATTLE_PET_SLOT:
		_sequence.tween_callback(_show_actor.bind(change))
		return
	var incoming: EnemyData = change.actor.data as EnemyData
	if incoming.role == Constants.EnemyRole.BOSS:
		var duration: float = incoming.arrival_duration
		_sequence.tween_callback(_start_form_change.bind(change))
		_sequence.tween_interval(duration * 0.65)
		_sequence.tween_callback(_show_actor.bind(change))
		_sequence.tween_interval(duration * 0.35)
	else:
		_sequence.tween_callback(_show_actor.bind(change))
		_sequence.tween_interval(Constants.APPROACH_DURATION)


func _start_form_change(change: BattleSimulationResult.ActorChanged) -> void:
	var incoming: EnemyData = change.actor.data as EnemyData
	if incoming.arrival_particle != null:
		_show_particles(rising_particles, incoming.arrival_particle,
			BattleFighter.boss_arrival_position(FORM_FORMATION[change.slot]))
	AM.play_battle_sfx(Constants.Sfx.ULTIMATE)


func _show_actor(change: BattleSimulationResult.ActorChanged) -> void:
	if change.slot == Constants.BATTLE_PET_SLOT:
		_view.player.pet = change.actor.snapshot()
	else:
		_view.enemies[change.slot] = change.actor.snapshot()
	var data: EnemyData = change.actor.data as EnemyData
	var fighter: BattleFighter = _fighter(change.slot)
	if change.slot >= 0:
		if data.role == Constants.EnemyRole.BOSS:
			_phased = true
		fighter.set_formation(FORM_FORMATION[change.slot] if _phased else _home_positions[change.slot])
	fighter.configure(data, change.slot)
	fighter.show_health(change.actor.health)
	fighter.show()
	if change.type == Constants.BattleEventType.ACTOR_SPAWNED:
		if change.slot >= 0:
			fighter.arrive(Constants.APPROACH_DURATION)
		AM.play_battle_sfx(Constants.Sfx.SPAWN)
	if change.slot == Constants.BATTLE_PET_SLOT and data.arrival_particle != null:
		_show_particles(rising_particles, data.arrival_particle, fighter.effect_position())
	_show_statuses()


func _present_defeat(defeated: BattleSimulationResult.ActorDefeated) -> void:
	if defeated.slot == Constants.BATTLE_PET_SLOT:
		_view.player.pet = null
		pet_visual.reset_effects()
		pet_visual.hide()
		return
	if defeated.slot == Constants.BATTLE_PLAYER_SLOT:
		return
	var fighter: BattleFighter = _fighter(defeated.slot)
	if defeated.enemy_source != null:
		_show_particles(radial_particles, IMPACT_PARTICLE, fighter.effect_position())
		if defeated.enemy_source.money_reward > 0:
			SB.coin_pickup_presented.emit(arena.to_global(fighter.effect_position()), defeated.enemy_source.money_reward)
			AM.play_battle_sfx(Constants.Sfx.COIN)
	fighter.show_defeated()


func _show_statuses() -> void:
	var actor: BattleCombatantState = _view.player
	player.show_statuses(actor.shield_amount(false), 0, actor.status_turns(SkillEffectData.Kind.REFLECT, false),
		actor.status_turns(SkillEffectData.Kind.HINT, false) + int(hint_visible),
		actor.status_turns(SkillEffectData.Kind.BURN, false), actor.status_turns(SkillEffectData.Kind.POISON, false))
	player.show_timed_statuses(actor.timed_statuses())
	if actor.pet != null:
		pet_visual.show_statuses(actor.pet.shield_amount(false), actor.pet.status_turns(SkillEffectData.Kind.FREEZE, false),
			actor.pet.status_turns(SkillEffectData.Kind.REFLECT, false), actor.pet.status_turns(SkillEffectData.Kind.HINT, false),
			actor.pet.status_turns(SkillEffectData.Kind.BURN, false), actor.pet.status_turns(SkillEffectData.Kind.POISON, false))
		pet_visual.show_timed_statuses(actor.pet.timed_statuses())
	for slot: int in enemies.size():
		var enemy: BattleCombatantState = _view.enemies[slot]
		if enemy.data == null:
			continue
		enemies[slot].show_statuses(0, actor.status_turns(SkillEffectData.Kind.FREEZE, false), 0, 0,
			enemy.status_turns(SkillEffectData.Kind.BURN, false), enemy.status_turns(SkillEffectData.Kind.POISON, false))
		enemies[slot].show_timed_statuses(enemy.timed_statuses())


func _fighter(slot: int) -> BattleFighter:
	if slot == Constants.BATTLE_PET_SLOT:
		return pet_visual
	return player if slot == Constants.BATTLE_PLAYER_SLOT else enemies[slot]


func _effect_position(slot: int) -> Vector2:
	return _fighter(slot).home_effect_position()


func _shake_arena(strength: float) -> void:
	if _shake != null:
		_shake.kill()
	_shake = create_tween()
	_shake.tween_property(arena, "position", Vector2(strength, -strength * 0.5), 0.025)
	_shake.tween_property(arena, "position", Vector2(-strength * 0.6, strength * 0.3), 0.035)
	_shake.tween_property(arena, "position", Vector2.ZERO, 0.06)
