extends Node2D

# --- Constants ---

const SHIELD_ICON: Texture2D = preload("res://assets/battle/icons/skills/shield.png")
const HEAL_ICON: Texture2D = preload("res://assets/battle/icons/skills/heal.png")
const ICE_ICON: Texture2D = preload("res://assets/battle/icons/skills/ice.png")
const BOSS_FORMATION: Array[Vector2] = [Vector2(950, 642), Vector2(950, 932),
	Vector2(1200, 642), Vector2(1200, 932), Vector2(1600, 890), Vector2(1600, 890)]

# --- @onready ---

@onready var player: BattleFighter = %Player
@onready var enemies: Array[BattleFighter] = [%Enemy1, %Enemy2, %Enemy3, %Enemy4, %Enemy5, %Enemy6]
@onready var skill_effect: SkillEffect = %SkillEffect
@onready var combat_effect: CombatEffect = %CombatEffect
@onready var boss_body: Sprite2D = %BossBody
@onready var hit_stop: HitStop = %HitStop
@onready var boss_phase_effect: BossPhaseEffect = %BossPhaseEffect
@onready var pet: BattlePet = %Pet

# --- State ---

var _config: BattleData
var _sequence: Tween
var _shake: Tween
var _generations: Array[int] = []
var _dropped: Array[bool] = []
var _home_positions: Array[Vector2] = []
var _home_scales: Array[Vector2] = []
var _phase_animation_key: Vector2i = Vector2i(-1, -1)
var _session: BattleSession

# --- Lifecycle ---

func _ready() -> void:
	for enemy: BattleFighter in enemies:
		_home_positions.append(enemy.home_position)
		_home_scales.append(enemy.scale)
	SB.battle_started.connect(_on_battle_started)
	SB.turn_started.connect(_on_turn_started)
	SB.battle_changed.connect(_on_battle_changed)
	SB.battle_finished.connect(_on_battle_finished)
	SB.skill_preview_requested.connect(_on_skill_preview_requested)

# --- Handlers ---

func _on_battle_started(config: BattleData) -> void:
	hit_stop.cancel()
	if _sequence != null:
		_sequence.kill()
	if _shake != null:
		_shake.kill()
	position = Vector2.ZERO
	_config = config
	_phase_animation_key = Vector2i(-1, -1)
	boss_body.texture = config.boss_texture
	boss_body.hide()
	skill_effect.cancel()
	combat_effect.cancel()
	boss_phase_effect.cancel()
	player.configure(config.player, -1)
	pet.reset()
	_generations.clear()
	_dropped.clear()
	for slot: int in enemies.size():
		_generations.append(-1)
		_dropped.append(false)
		enemies[slot].reset_effects()
		enemies[slot].set_formation(_home_positions[slot], _home_scales[slot])
		enemies[slot].hide()
		enemies[slot].set_selectable(false)


func _on_battle_changed(session: BattleSession) -> void:
	_session = session
	var phased: bool = not _config.boss_phases.is_empty()
	boss_body.visible = not phased and session.is_boss_pack()
	if _generations[0] != session.enemy_generations[0] and session.pack_healing_received > 0:
		player.impact("+%d" % session.pack_healing_received, _config.feedback.hit_color,
			_config.impact_effect_duration, false, HEAL_ICON)
	player.show_health(session.player_health)
	pet.display(session.pet)
	player.show_statuses(session.shield, 0, session.reflect_charges,
		session.hint_charges + int(session.hint_visible), session.player_burn_turns, session.player_poison_turns,
		_player_poison_particle())
	player.show_timed_statuses(session.timed_statuses())
	for slot: int in session.enemy_health.size():
		if _generations[slot] != session.enemy_generations[slot]:
			_generations[slot] = session.enemy_generations[slot]
			if phased:
				enemies[slot].set_formation(BOSS_FORMATION[slot], Vector2.ONE if slot == Constants.BOSS_SLOT else Vector2.ONE * 0.68)
			enemies[slot].configure(session.enemy_data(slot), slot)
			enemies[slot].answer_button.hide()
			enemies[slot].set_selectable(false)
			if not phased or slot != Constants.BOSS_SLOT:
				enemies[slot].overhead.position = Vector2(0, -280)
			enemies[slot].set_boss_target(boss_body.visible)
			if not phased and session.enemy_health[slot] > 0:
				enemies[slot].arrive(_config.approach_duration)
				AM.play_battle_sfx(Constants.Sfx.SPAWN)
		enemies[slot].visible = session.enemy_health[slot] > 0 or (phased and slot == Constants.BOSS_SLOT)
		if phased and session.state == Constants.BattleState.BOSS_SUMMONING and slot != Constants.BOSS_SLOT:
			enemies[slot].hide()
		enemies[slot].show_health(session.enemy_health[slot])
		enemies[slot].show_statuses(0, session.freeze_charges, 0, 0,
			session.enemy_burn_turns[slot], session.enemy_poison_turns[slot])
		enemies[slot].show_timed_statuses(session.timed_statuses(slot))
	if phased and session.state in [Constants.BattleState.BOSS_TRANSITION, Constants.BattleState.BOSS_SUMMONING]:
		var key: Vector2i = Vector2i(session.pack_index, session.state)
		if key != _phase_animation_key:
			_phase_animation_key = key
			_present_boss_phase(session)


func _on_turn_started(turn: BattleTurn) -> void:
	_on_skill_preview_requested(-1)
	_dropped.fill(false)
	var target: BattleFighter = enemies[turn.target_slot]
	var counter: BattleFighter = enemies[turn.counter_slot] if turn.counter_slot >= 0 else target
	var boss_counter: bool = not _config.boss_phases.is_empty() and turn.counter_slot == Constants.BOSS_SLOT
	var contact: Vector2 = target.home_position + Vector2(-230, 0)
	var counter_contact: Vector2 = pet.position if turn.counter_targets_pet else player.home_position
	var counter_impact: Vector2 = pet.effect_position() if turn.counter_targets_pet else player.home_effect_position()
	_sequence = create_tween()
	_sequence.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if turn.is_correct and not turn.is_skill_action:
		AM.play_battle_sfx(Constants.Sfx.CORRECT)
		AM.play_battle_sfx(Constants.Sfx.DASH)
		combat_effect.dash(player.home_effect_position(), contact + _config.player.impact_offset,
			_config.approach_duration + _config.impact_duration, _config.feedback.hit_color)
		_sequence.tween_property(player, "position", contact, _config.approach_duration)
		_sequence.tween_callback(_player_impact.bind(turn))
		_sequence.tween_interval(_config.impact_duration)
		_sequence.tween_property(player, "position", player.home_position, _config.return_duration)
	elif not turn.is_skill_action:
		# Dedicated wrong-answer feedback, even when a shield/freeze blocks damage.
		AM.play_battle_sfx(Constants.Sfx.BLOCK)
	if turn.pet_target_slot >= 0:
		_sequence.tween_callback(func() -> void: pet.strike(_config.approach_duration + _config.impact_duration))
		_sequence.tween_interval(_config.approach_duration)
		_sequence.tween_callback(_pet_impact.bind(turn))
		_sequence.tween_interval(_config.impact_duration)
	for activation: SkillActivation in turn.skills:
		_sequence.tween_callback(_present_skill.bind(activation))
		var duration: float = _config.ultimate_duration if activation.skill.slot.kind == Constants.SkillKind.ULTIMATE else _config.skill_duration
		_sequence.tween_interval(duration * 0.45)
		_sequence.tween_callback(_skill_impact.bind(activation))
		_sequence.tween_interval(duration * 0.55)
	if not turn.is_correct and not turn.is_skill_action:
		if not turn.counter_frozen:
			if boss_counter:
				_sequence.tween_callback(_present_boss_attack.bind(turn))
			else:
				_sequence.tween_callback(func() -> void: combat_effect.dash(counter.home_effect_position(),
					counter_impact + Vector2(140, 0), _config.approach_duration, _config.feedback.hurt_color))
			if not boss_body.visible and not boss_counter:
				_sequence.tween_property(counter, "position", counter_contact + Vector2(220, 0), _config.approach_duration)
			else:
				_sequence.tween_interval(_config.approach_duration)
		_sequence.tween_callback(_counter_impact.bind(turn))
		_sequence.tween_interval(_config.impact_duration)
		if not boss_body.visible and not boss_counter:
			_sequence.tween_property(counter, "position", counter.home_position, _config.return_duration)
		else:
			_sequence.tween_interval(_config.return_duration)
	if turn.burn_damage.any(func(amount: int) -> bool: return amount > 0):
		_sequence.tween_callback(_present_ailment_tick.bind(turn, true))
		_sequence.tween_interval(_config.status_tick_duration)
	if turn.poison_damage.any(func(amount: int) -> bool: return amount > 0):
		_sequence.tween_callback(_present_ailment_tick.bind(turn, false))
		_sequence.tween_interval(_config.status_tick_duration)
	if turn.player_burn_damage > 0:
		_sequence.tween_callback(_present_player_ailment.bind(turn, true))
		_sequence.tween_interval(_config.status_tick_duration)
	if turn.player_poison_damage > 0:
		_sequence.tween_callback(_present_player_ailment.bind(turn, false))
		_sequence.tween_interval(_config.status_tick_duration)
	if turn.pet_burn_damage > 0:
		_sequence.tween_callback(_present_pet_ailment.bind(turn, true))
		_sequence.tween_interval(_config.status_tick_duration)
	if turn.pet_poison_damage > 0:
		_sequence.tween_callback(_present_pet_ailment.bind(turn, false))
		_sequence.tween_interval(_config.status_tick_duration)
	_sequence.tween_callback(_show_status_snapshot.bind(turn.final_statuses))
	_sequence.tween_interval(_config.feedback_duration)
	_sequence.tween_callback(func() -> void: SB.turn_presented.emit(turn.battle_id, turn.action_id))


func _on_battle_finished(session: BattleSession) -> void:
	AM.play_battle_sfx(Constants.Sfx.WIN if session.state == Constants.BattleState.VICTORY else Constants.Sfx.LOSE)


func _on_skill_preview_requested(slot: int) -> void:
	var targets: Array[int] = []
	if _session != null:
		targets = _session.skill_targets(slot)
	for index: int in enemies.size():
		enemies[index].highlight_target(targets.has(index))

# --- Public ---

func shake(strength: float) -> void:
	if _shake != null:
		_shake.kill()
	_shake = create_tween()
	_shake.tween_property(self, "position", Vector2(strength, -strength * 0.5), 0.025)
	_shake.tween_property(self, "position", Vector2(-strength * 0.6, strength * 0.3), 0.035)
	_shake.tween_property(self, "position", Vector2.ZERO, 0.06)

# --- Private ---

func _pet_impact(turn: BattleTurn) -> void:
	var target: BattleFighter = enemies[turn.pet_target_slot]
	target.show_health(turn.pet_enemy_health[turn.pet_target_slot])
	target.impact("−%d" % turn.pet_damage, _config.feedback.hit_color, _config.impact_duration, false, null, true)
	combat_effect.burst(target.effect_position(), _config.feedback.hit_color, _config.impact_effect_duration, 0.7)
	AM.play_battle_sfx(Constants.Sfx.HIT)
	_drop_bounty(turn.pet_target_slot, turn.pet_enemy_health[turn.pet_target_slot])


func _present_boss_phase(session: BattleSession) -> void:
	var boss: BattleFighter = enemies[Constants.BOSS_SLOT]
	var presentation_state: Constants.BattleState = session.state
	_sequence = create_tween()
	if session.state == Constants.BattleState.BOSS_TRANSITION:
		var duration: float = _config.boss_phases[session.pack_index].transformation_duration
		_sequence.tween_interval(0.18)
		_sequence.tween_callback(func() -> void:
			boss_phase_effect.transform_form(boss.home_effect_position(), duration,
				_config.boss_phases[session.pack_index].transition_particle)
			AM.play_battle_sfx(Constants.Sfx.ULTIMATE))
		_sequence.tween_interval(duration * 0.65)
		_sequence.tween_callback(boss.flash_visual)
		_sequence.tween_interval(duration * 0.35)
	else:
		var targets: Array[Vector2] = []
		for slot: int in _config.boss_phases[session.pack_index].helpers.size():
			targets.append(enemies[slot].home_effect_position())
		boss.punch(0.35)
		boss_phase_effect.summon(boss.home_effect_position(), targets, 0.7,
			_config.boss_phases[session.pack_index].transition_particle)
		_sequence.tween_interval(0.25)
		for slot: int in targets.size():
			_sequence.tween_callback(_summon_helper.bind(slot))
			_sequence.tween_interval(0.07)
		_sequence.tween_interval(0.25)
	_sequence.tween_callback(boss_phase_effect.cancel)
	_sequence.tween_callback(func() -> void: SB.boss_phase_presented.emit(session.battle_id, session.pack_index, presentation_state))


func _summon_helper(slot: int) -> void:
	var particle: Texture2D = _config.boss_phases[_phase_animation_key.x].transition_particle
	combat_effect.burst(enemies[slot].home_effect_position(), Color.WHITE, 0.35, 1.0,
		particle if particle != null else BattleParticleArt.HEAL_LEAF)
	AM.play_battle_sfx(Constants.Sfx.SPAWN)
	enemies[slot].show()
	enemies[slot].arrive(0.22)


func _present_boss_attack(turn: BattleTurn) -> void:
	var phase: BossPhaseData = _config.boss_phases[_phase_animation_key.x]
	enemies[turn.counter_slot].punch(_config.approach_duration)
	var destination: Vector2 = pet.effect_position() if turn.counter_targets_pet else player.home_effect_position()
	boss_phase_effect.attack(enemies[turn.counter_slot].home_effect_position(), destination,
		phase.attack_particle, _config.approach_duration + _config.impact_duration, _phase_animation_key.x + 1)


func _player_impact(turn: BattleTurn) -> void:
	var target: BattleFighter = enemies[turn.target_slot]
	player.punch(_config.impact_duration)
	if turn.is_correct:
		target.show_health(turn.base_enemy_health[turn.target_slot])
		target.impact("−%d" % turn.hit_damage, _config.feedback.hit_color, _config.impact_duration, false, null, true)
		hit_stop.play()
		AM.play_battle_sfx(Constants.Sfx.HIT)
		combat_effect.burst(target.effect_position(), _config.feedback.hit_color, _config.impact_effect_duration)
		shake(_config.shake_strength)
		_drop_bounty(turn.target_slot, turn.base_enemy_health[turn.target_slot])
		_show_status_snapshot(turn.base_statuses)
	else:
		target.impact("0", _config.feedback.block_color, _config.impact_duration, true, SHIELD_ICON)
		AM.play_battle_sfx(Constants.Sfx.BLOCK)
		combat_effect.burst(target.effect_position(), _config.feedback.block_color, _config.impact_effect_duration, 0.7)


func _counter_impact(turn: BattleTurn) -> void:
	SB.player_stats_presented.emit(turn.armor)
	_show_status_snapshot(turn.action_statuses)
	if turn.counter_frozen:
		enemies[turn.counter_slot].impact("0", Color.SKY_BLUE, _config.impact_effect_duration, true, ICE_ICON)
		AM.play_battle_sfx(Constants.Sfx.FREEZE)
		return
	enemies[turn.counter_slot].punch(_config.impact_duration)
	var damage: int = turn.pet_damage_taken if turn.counter_targets_pet else turn.player_damage
	var protected: bool = damage == 0
	player.show_health(turn.counter_player_health)
	SB.player_health_presented.emit(turn.counter_player_health)
	if turn.counter_targets_pet:
		pet.show_health(turn.counter_pet_health)
		pet.impact(_config.feedback.hurt_color, _config.impact_duration)
	else:
		player.impact(str(turn.absorbed_damage) if protected else "−%d" % damage,
			_config.feedback.block_color if protected else _config.feedback.hurt_color,
			_config.impact_duration, protected, SHIELD_ICON if protected else null, not protected)
	AM.play_battle_sfx(Constants.Sfx.COUNTER)
	var particle: Texture2D = _config.boss_phases[_phase_animation_key.x].attack_particle \
		if not _config.boss_phases.is_empty() and turn.counter_slot == Constants.BOSS_SLOT else BattleParticleArt.IMPACT
	combat_effect.burst(pet.effect_position() if turn.counter_targets_pet else player.effect_position(),
		_config.feedback.block_color if protected else _config.feedback.hurt_color, _config.impact_effect_duration, 1.0, particle)
	shake(_config.shake_strength * 0.7)
	if turn.reflected_damage > 0:
		var target: BattleFighter = enemies[turn.counter_slot]
		target.show_health(turn.action_enemy_health[turn.counter_slot])
		target.impact("−%d" % turn.reflected_damage, Color.YELLOW_GREEN, _config.impact_effect_duration, false, SHIELD_ICON)
		_drop_bounty(turn.counter_slot, turn.action_enemy_health[turn.counter_slot])
	if turn.enemy_healing > 0:
		var enemy: BattleFighter = enemies[turn.counter_slot]
		enemy.show_health(turn.action_enemy_health[turn.counter_slot])
		enemy.impact("+%d" % turn.enemy_healing, Color.GREEN, _config.impact_effect_duration, false, HEAL_ICON)


func _present_player_ailment(turn: BattleTurn, burning: bool) -> void:
	var damage: int = turn.player_burn_damage if burning else turn.player_poison_damage
	var health: int = turn.after_player_burn_health if burning else turn.player_health
	var color: Color = Color("ef792c") if burning else Color("72a943")
	player.show_health(health)
	SB.player_health_presented.emit(health)
	player.impact("−%d" % damage, color, _config.status_tick_duration)
	AM.play_battle_sfx(Constants.Sfx.BURN if burning else Constants.Sfx.POISON)
	var snapshot: BattleStatusSnapshot = turn.after_player_burn_statuses if burning else turn.final_statuses
	if snapshot != null:
		_show_player_statuses(snapshot)


func _present_pet_ailment(turn: BattleTurn, burning: bool) -> void:
	var color: Color = Color("ef792c") if burning else Color("72a943")
	pet.show_health(turn.after_pet_burn_health if burning else turn.pet_health)
	pet.impact(color, _config.status_tick_duration)
	AM.play_battle_sfx(Constants.Sfx.BURN if burning else Constants.Sfx.POISON)
	var snapshot: BattleStatusSnapshot = turn.after_pet_burn_statuses if burning else turn.final_statuses
	if snapshot != null:
		pet.show_timed_statuses(snapshot.pet)


func _player_poison_particle() -> Texture2D:
	if _config.boss_phases.is_empty():
		return null
	return _config.boss_phases[maxi(0, _phase_animation_key.x)].poison_particle


func _present_skill(activation: SkillActivation) -> void:
	var targets: Array[Vector2] = []
	for slot: int in activation.enemy_damage.size():
		if activation.enemy_damage[slot] > 0 or activation.applied_burn[slot] or activation.applied_poison[slot]:
			targets.append(enemies[slot].home_effect_position())
	if activation.skill.has_effect(SkillEffectData.Kind.FREEZE):
		for enemy: BattleFighter in enemies:
			if enemy.visible:
				targets.append(enemy.home_status_position())
	var ultimate: bool = activation.skill.slot.kind == Constants.SkillKind.ULTIMATE
	var duration: float = _config.ultimate_duration if ultimate else _config.skill_duration
	var origin: Vector2 = player.home_effect_position()
	if activation.skill.visual in [Constants.SkillVisual.SHIELD, Constants.SkillVisual.THORNS]:
		origin = player.home_status_position()
	skill_effect.play(activation.skill, origin, targets, duration)
	var sound: Constants.Sfx = [Constants.Sfx.SKILL_ATTACK, Constants.Sfx.SKILL_SUPPORT, Constants.Sfx.ULTIMATE][activation.skill.slot.kind]
	if activation.skill.visual == Constants.SkillVisual.POISON:
		sound = Constants.Sfx.POISON
	elif activation.skill.visual == Constants.SkillVisual.ICE:
		sound = Constants.Sfx.FREEZE
	AM.play_battle_sfx(sound)
	SB.skill_presented.emit(activation)


func _skill_impact(activation: SkillActivation) -> void:
	var damaging: bool = activation.enemy_damage.any(func(amount: int) -> bool: return amount > 0)
	if damaging:
		hit_stop.play()
	for slot: int in activation.enemy_damage.size():
		if activation.enemy_damage[slot] > 0:
			enemies[slot].show_health(activation.enemy_health[slot])
			enemies[slot].impact("−%d" % activation.enemy_damage[slot], activation.skill.color, _config.impact_duration, false, null, true)
			combat_effect.burst(enemies[slot].effect_position(), activation.skill.color,
				_config.impact_effect_duration, 1.3, BattleParticleArt.for_visual(activation.skill.visual))
			_drop_bounty(slot, activation.enemy_health[slot])
	if activation.skill.has_effect(SkillEffectData.Kind.HEAL):
		player.show_health(activation.player_health)
		SB.player_health_presented.emit(activation.player_health)
		player.impact("+%d" % activation.healing, activation.skill.color,
			_config.impact_duration, false, HEAL_ICON)
	if activation.skill.has_effect(SkillEffectData.Kind.SHIELD):
		player.impact("+%d" % activation.shielding, activation.skill.color,
			_config.impact_duration, false, SHIELD_ICON)
	if activation.skill.has_effect(SkillEffectData.Kind.HINT):
		player.impact("+%d" % activation.skill.effect_duration(SkillEffectData.Kind.HINT), activation.skill.color,
			_config.impact_effect_duration, false, activation.skill.icon_texture)
	if activation.skill.has_effect(SkillEffectData.Kind.FREEZE):
		player.impact("+%d" % activation.skill.effect_duration(SkillEffectData.Kind.FREEZE), activation.skill.color,
			_config.impact_effect_duration, false, activation.skill.icon_texture)
	if activation.skill.has_effect(SkillEffectData.Kind.REFLECT):
		player.impact("+%d" % activation.skill.effect_duration(SkillEffectData.Kind.REFLECT), activation.skill.color,
			_config.impact_effect_duration, false, activation.skill.icon_texture)
	if activation.pet_state != null:
		pet.display(activation.pet_state)
		if activation.pet_healing > 0:
			pet.impact(Color.GREEN, _config.impact_effect_duration)
			combat_effect.burst(pet.effect_position(), Color.GREEN, _config.impact_effect_duration, 0.8, BattleParticleArt.HEAL_LEAF)
	_show_status_snapshot(activation.statuses)
	if activation.skill.slot.kind != Constants.SkillKind.SUPPORT:
		shake(_config.shake_strength * (1.5 if activation.skill.slot.kind == Constants.SkillKind.ULTIMATE else 1.0))
	if damaging:
		AM.play_battle_sfx(Constants.Sfx.HIT)


func _present_ailment_tick(turn: BattleTurn, burning: bool) -> void:
	var amounts: Array[int] = turn.burn_damage if burning else turn.poison_damage
	var health: Array[int] = turn.after_burn_health if burning else turn.enemy_health
	var color: Color = Color("ef792c") if burning else Color("72a943")
	for slot: int in amounts.size():
		if amounts[slot] <= 0:
			continue
		enemies[slot].show_health(health[slot])
		enemies[slot].impact("−%d" % amounts[slot], color, _config.impact_duration)
		_drop_bounty(slot, health[slot])
	var snapshot: BattleStatusSnapshot = turn.after_burn_statuses if burning else turn.after_enemy_statuses
	if snapshot != null:
		_show_enemy_statuses(snapshot)
	AM.play_battle_sfx(Constants.Sfx.BURN if burning else Constants.Sfx.POISON)


func _show_status_snapshot(snapshot: BattleStatusSnapshot) -> void:
	if snapshot == null:
		return
	_show_player_statuses(snapshot)
	pet.show_timed_statuses(snapshot.pet)
	_show_enemy_statuses(snapshot)


func _show_player_statuses(snapshot: BattleStatusSnapshot) -> void:
	player.show_statuses(snapshot.shield, 0, snapshot.reflect_charges,
		snapshot.hint_charges + int(snapshot.hint_visible),
		BattleStatusSnapshot.remaining(snapshot.player, SkillEffectData.Kind.BURN),
		BattleStatusSnapshot.remaining(snapshot.player, SkillEffectData.Kind.POISON), _player_poison_particle())
	player.show_timed_statuses(snapshot.player)


func _show_enemy_statuses(snapshot: BattleStatusSnapshot) -> void:
	for slot: int in enemies.size():
		var effects: Array[BattleStatusEffect] = snapshot.enemy_effects(slot)
		enemies[slot].show_statuses(0, snapshot.freeze_charges, 0, 0,
			BattleStatusSnapshot.remaining(effects, SkillEffectData.Kind.BURN),
			BattleStatusSnapshot.remaining(effects, SkillEffectData.Kind.POISON))
		enemies[slot].show_timed_statuses(effects)


func _drop_bounty(slot: int, health: int) -> void:
	if health > 0 or _dropped[slot]:
		return
	_dropped[slot] = true
	if not _config.boss_phases.is_empty() and slot == Constants.BOSS_SLOT and _phase_animation_key.x < _config.boss_phases.size() - 1:
		return
	var origin: Vector2 = to_global(enemies[slot].effect_position())
	combat_effect.burst(enemies[slot].effect_position(), Color.GOLD, _config.impact_effect_duration)
	if _config.coins_per_enemy > 0:
		SB.coin_pickup_presented.emit(origin, _config.coins_per_enemy)
		AM.play_battle_sfx(Constants.Sfx.COIN)
