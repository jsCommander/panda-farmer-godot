extends Node2D

# --- Constants ---

const FEEDBACK: BattleFeedback = preload("res://game_data/battle/default_feedback.tres")
const SHIELD_ICON: Texture2D = preload("res://assets/battle/icons/skills/shield.png")
const HEAL_ICON: Texture2D = preload("res://assets/battle/icons/skills/heal.png")
const ICE_ICON: Texture2D = preload("res://assets/battle/icons/skills/ice.png")
const FORM_FORMATION: Array[Vector2] = [Vector2(950, 642), Vector2(950, 932),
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

func _on_battle_started() -> void:
	hit_stop.cancel()
	if _sequence != null:
		_sequence.kill()
	if _shake != null:
		_shake.kill()
	position = Vector2.ZERO
	_session = null
	_phase_animation_key = Vector2i(-1, -1)
	boss_body.hide()
	skill_effect.cancel()
	combat_effect.cancel()
	boss_phase_effect.cancel()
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
	if _session != session:
		player.configure_player(session.player_stats)
	_session = session
	var phased: bool = session.is_form_actor(Constants.FORM_ACTOR_SLOT)
	player.show_health(session.player_health)
	pet.display(session.pet)
	player.show_statuses(session.shield, 0, session.reflect_charges,
		session.hint_charges + int(session.hint_visible), session.player_burn_turns, session.player_poison_turns)
	player.show_timed_statuses(session.timed_statuses())
	for slot: int in session.enemy_health.size():
		var data: EnemyData = session.enemy_data(slot)
		if data == null:
			enemies[slot].hide()
			enemies[slot].reset_effects()
			continue
		if _generations[slot] != session.enemy_generations[slot]:
			_generations[slot] = session.enemy_generations[slot]
			var actor_scale: Vector2 = Vector2.ONE if session.is_form_actor(slot) else Vector2.ONE * 0.68
			enemies[slot].set_formation(FORM_FORMATION[slot] if phased else _home_positions[slot],
				actor_scale if phased else _home_scales[slot])
			enemies[slot].configure(data, slot)
			enemies[slot].set_option(null, false)
			if not phased and session.enemy_health[slot] > 0:
				enemies[slot].arrive(Constants.APPROACH_DURATION)
				AM.play_battle_sfx(Constants.Sfx.SPAWN)
		enemies[slot].visible = session.enemy_health[slot] > 0 or data.defeated_texture != null
		if session.state == Constants.BattleState.SUMMONING and session.summoned_slots.has(slot):
			enemies[slot].hide()
		enemies[slot].show_health(session.enemy_health[slot])
		enemies[slot].show_statuses(0, session.freeze_charges, 0, 0,
			session.enemy_burn_turns[slot], session.enemy_poison_turns[slot])
		enemies[slot].show_timed_statuses(session.timed_statuses(slot))
	if session.state in [Constants.BattleState.FORM_TRANSITION, Constants.BattleState.SUMMONING]:
		var key: Vector2i = Vector2i(session.transition_id, session.state)
		if key != _phase_animation_key:
			_phase_animation_key = key
			_present_transition(session)


func _on_turn_started(turn: BattleTurn) -> void:
	_on_skill_preview_requested(-1)
	_dropped.fill(false)
	var target: BattleFighter = enemies[turn.target_slot]
	var counter: BattleFighter = enemies[turn.counter_slot] if turn.counter_slot >= 0 else target
	var ranged_counter: bool = turn.counter_skill != null and turn.counter_skill.particle_texture != null
	var contact: Vector2 = target.home_position + Vector2(-230, 0)
	var counter_contact: Vector2 = pet.position if turn.counter_targets_pet else player.home_position
	var counter_impact: Vector2 = pet.effect_position() if turn.counter_targets_pet else player.home_effect_position()
	_sequence = create_tween()
	_sequence.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if turn.is_correct and not turn.is_skill_action:
		AM.play_battle_sfx(Constants.Sfx.CORRECT)
		AM.play_battle_sfx(Constants.Sfx.DASH)
		combat_effect.dash(player.home_effect_position(), contact + Vector2(0, -120),
			Constants.APPROACH_DURATION + Constants.IMPACT_DURATION, FEEDBACK.hit_color)
		_sequence.tween_property(player, "position", contact, Constants.APPROACH_DURATION)
		_sequence.tween_callback(_player_impact.bind(turn))
		_sequence.tween_interval(Constants.IMPACT_DURATION)
		_sequence.tween_property(player, "position", player.home_position, Constants.RETURN_DURATION)
	elif not turn.is_skill_action:
		# Dedicated wrong-answer feedback, even when a shield/freeze blocks damage.
		AM.play_battle_sfx(Constants.Sfx.BLOCK)
	if turn.pet_target_slot >= 0:
		_sequence.tween_callback(func() -> void: pet.strike(Constants.APPROACH_DURATION + Constants.IMPACT_DURATION))
		_sequence.tween_interval(Constants.APPROACH_DURATION)
		_sequence.tween_callback(_pet_impact.bind(turn))
		_sequence.tween_interval(Constants.IMPACT_DURATION)
	for activation: SkillActivation in turn.skills:
		_sequence.tween_callback(_present_skill.bind(activation))
		var duration: float = Constants.ULTIMATE_DURATION if activation.skill.slot.kind == Constants.SkillKind.ULTIMATE else Constants.SKILL_DURATION
		_sequence.tween_interval(duration * 0.45)
		_sequence.tween_callback(_skill_impact.bind(activation))
		_sequence.tween_interval(duration * 0.55)
	if not turn.is_correct and not turn.is_skill_action:
		if not turn.counter_frozen:
			if ranged_counter:
				_sequence.tween_callback(_present_skill_attack.bind(turn))
			else:
				_sequence.tween_callback(func() -> void: combat_effect.dash(counter.home_effect_position(),
					counter_impact + Vector2(140, 0), Constants.APPROACH_DURATION, FEEDBACK.hurt_color))
			if not ranged_counter:
				_sequence.tween_property(counter, "position", counter_contact + Vector2(220, 0), Constants.APPROACH_DURATION)
			else:
				_sequence.tween_interval(Constants.APPROACH_DURATION)
		_sequence.tween_callback(_counter_impact.bind(turn))
		_sequence.tween_interval(Constants.IMPACT_DURATION)
		if not ranged_counter:
			_sequence.tween_property(counter, "position", counter.home_position, Constants.RETURN_DURATION)
		else:
			_sequence.tween_interval(Constants.RETURN_DURATION)
	if turn.burn_damage.any(func(amount: int) -> bool: return amount > 0):
		_sequence.tween_callback(_present_ailment_tick.bind(turn, true))
		_sequence.tween_interval(Constants.STATUS_TICK_DURATION)
	if turn.poison_damage.any(func(amount: int) -> bool: return amount > 0):
		_sequence.tween_callback(_present_ailment_tick.bind(turn, false))
		_sequence.tween_interval(Constants.STATUS_TICK_DURATION)
	if turn.player_burn_damage > 0:
		_sequence.tween_callback(_present_player_ailment.bind(turn, true))
		_sequence.tween_interval(Constants.STATUS_TICK_DURATION)
	if turn.player_poison_damage > 0:
		_sequence.tween_callback(_present_player_ailment.bind(turn, false))
		_sequence.tween_interval(Constants.STATUS_TICK_DURATION)
	if turn.pet_burn_damage > 0:
		_sequence.tween_callback(_present_pet_ailment.bind(turn, true))
		_sequence.tween_interval(Constants.STATUS_TICK_DURATION)
	if turn.pet_poison_damage > 0:
		_sequence.tween_callback(_present_pet_ailment.bind(turn, false))
		_sequence.tween_interval(Constants.STATUS_TICK_DURATION)
	_sequence.tween_callback(_show_status_snapshot.bind(turn.final_statuses))
	_sequence.tween_interval(Constants.FEEDBACK_DURATION)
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
	target.impact("−%d" % turn.pet_damage, FEEDBACK.hit_color, Constants.IMPACT_DURATION, false, null, true)
	combat_effect.burst(target.effect_position(), FEEDBACK.hit_color, Constants.IMPACT_EFFECT_DURATION, 0.7)
	AM.play_battle_sfx(Constants.Sfx.HIT)
	_drop_bounty(turn.pet_target_slot, turn.pet_enemy_health[turn.pet_target_slot])


func _present_transition(session: BattleSession) -> void:
	var actor: BattleFighter = enemies[session.transition_slot]
	var data: EnemyData = session.enemy_data(session.transition_slot)
	var presentation_state: Constants.BattleState = session.state
	var run_id: int = session.battle_id
	var token: int = session.transition_id
	_sequence = create_tween()
	if presentation_state == Constants.BattleState.FORM_TRANSITION:
		var duration: float = data.phase_transition_duration
		_sequence.tween_interval(0.18)
		_sequence.tween_callback(func() -> void:
			boss_phase_effect.transform_form(actor.home_effect_position(), duration, data.phase_transition_particle)
			AM.play_battle_sfx(Constants.Sfx.ULTIMATE))
		_sequence.tween_interval(duration * 0.65)
		_sequence.tween_callback(actor.flash_visual)
		_sequence.tween_interval(duration * 0.35)
	else:
		var targets: Array[Vector2] = []
		for slot: int in session.summoned_slots:
			targets.append(enemies[slot].home_effect_position())
		actor.punch(0.35)
		boss_phase_effect.summon(actor.home_effect_position(), targets, 0.7, data.phase_transition_particle)
		_sequence.tween_interval(0.25)
		for slot: int in session.summoned_slots:
			_sequence.tween_callback(_summon_helper.bind(slot, data.phase_transition_particle))
			_sequence.tween_interval(0.07)
		_sequence.tween_interval(0.25)
	_sequence.tween_callback(boss_phase_effect.cancel)
	_sequence.tween_callback(func() -> void: SB.battle_transition_presented.emit(run_id, token, presentation_state))


func _summon_helper(slot: int, particle: Texture2D) -> void:
	combat_effect.burst(enemies[slot].home_effect_position(), Color.WHITE, 0.35, 1.0,
		particle if particle != null else BattleParticleArt.HEAL_LEAF)
	AM.play_battle_sfx(Constants.Sfx.SPAWN)
	enemies[slot].show()
	enemies[slot].arrive(Constants.APPROACH_DURATION)


func _present_skill_attack(turn: BattleTurn) -> void:
	enemies[turn.counter_slot].punch(Constants.APPROACH_DURATION)
	var destination: Vector2 = pet.effect_position() if turn.counter_targets_pet else player.home_effect_position()
	boss_phase_effect.attack(enemies[turn.counter_slot].home_effect_position(), destination,
		turn.counter_skill.particle_texture, Constants.APPROACH_DURATION + Constants.IMPACT_DURATION, 1)


func _player_impact(turn: BattleTurn) -> void:
	var target: BattleFighter = enemies[turn.target_slot]
	player.punch(Constants.IMPACT_DURATION)
	if turn.is_correct:
		target.show_health(turn.base_enemy_health[turn.target_slot])
		target.impact("−%d" % turn.hit_damage, FEEDBACK.hit_color, Constants.IMPACT_DURATION, false, null, true)
		hit_stop.play()
		AM.play_battle_sfx(Constants.Sfx.HIT)
		combat_effect.burst(target.effect_position(), FEEDBACK.hit_color, Constants.IMPACT_EFFECT_DURATION,
			1.0, turn.hit_skill.particle_texture if turn.hit_skill != null and turn.hit_skill.particle_texture != null else BattleParticleArt.IMPACT)
		shake(Constants.SHAKE_STRENGTH)
		_drop_bounty(turn.target_slot, turn.base_enemy_health[turn.target_slot])
		_show_status_snapshot(turn.base_statuses)
	else:
		target.impact("0", FEEDBACK.block_color, Constants.IMPACT_DURATION, true, SHIELD_ICON)
		AM.play_battle_sfx(Constants.Sfx.BLOCK)
		combat_effect.burst(target.effect_position(), FEEDBACK.block_color, Constants.IMPACT_EFFECT_DURATION, 0.7)


func _counter_impact(turn: BattleTurn) -> void:
	SB.player_stats_presented.emit(turn.defense)
	_show_status_snapshot(turn.action_statuses)
	if turn.counter_frozen:
		enemies[turn.counter_slot].impact("0", Color.SKY_BLUE, Constants.IMPACT_EFFECT_DURATION, true, ICE_ICON)
		AM.play_battle_sfx(Constants.Sfx.FREEZE)
		return
	enemies[turn.counter_slot].punch(Constants.IMPACT_DURATION)
	var damage: int = turn.pet_damage_taken if turn.counter_targets_pet else turn.player_damage
	var protected: bool = damage == 0
	player.show_health(turn.counter_player_health)
	SB.player_health_presented.emit(turn.counter_player_health)
	if turn.counter_targets_pet:
		pet.show_health(turn.counter_pet_health)
		pet.impact(FEEDBACK.hurt_color, Constants.IMPACT_DURATION)
	else:
		player.impact(str(turn.absorbed_damage) if protected else "−%d" % damage,
			FEEDBACK.block_color if protected else FEEDBACK.hurt_color,
			Constants.IMPACT_DURATION, protected, SHIELD_ICON if protected else null, not protected)
	AM.play_battle_sfx(Constants.Sfx.COUNTER)
	var particle: Texture2D = turn.counter_skill.particle_texture if turn.counter_skill != null and turn.counter_skill.particle_texture != null else BattleParticleArt.IMPACT
	combat_effect.burst(pet.effect_position() if turn.counter_targets_pet else player.effect_position(),
		FEEDBACK.block_color if protected else FEEDBACK.hurt_color, Constants.IMPACT_EFFECT_DURATION, 1.0, particle)
	shake(Constants.SHAKE_STRENGTH * 0.7)
	if turn.reflected_damage > 0:
		var target: BattleFighter = enemies[turn.counter_slot]
		target.show_health(turn.action_enemy_health[turn.counter_slot])
		target.impact("−%d" % turn.reflected_damage, Color.YELLOW_GREEN, Constants.IMPACT_EFFECT_DURATION, false, SHIELD_ICON)
		_drop_bounty(turn.counter_slot, turn.action_enemy_health[turn.counter_slot])
	if turn.enemy_healing > 0:
		var enemy: BattleFighter = enemies[turn.counter_slot]
		enemy.show_health(turn.action_enemy_health[turn.counter_slot])
		enemy.impact("+%d" % turn.enemy_healing, Color.GREEN, Constants.IMPACT_EFFECT_DURATION, false, HEAL_ICON)


func _present_player_ailment(turn: BattleTurn, burning: bool) -> void:
	var damage: int = turn.player_burn_damage if burning else turn.player_poison_damage
	var health: int = turn.after_player_burn_health if burning else turn.player_health
	var color: Color = Color("ef792c") if burning else Color("72a943")
	player.show_health(health)
	SB.player_health_presented.emit(health)
	player.impact("−%d" % damage, color, Constants.STATUS_TICK_DURATION)
	AM.play_battle_sfx(Constants.Sfx.BURN if burning else Constants.Sfx.POISON)
	var snapshot: BattleStatusSnapshot = turn.after_player_burn_statuses if burning else turn.final_statuses
	if snapshot != null:
		_show_player_statuses(snapshot)


func _present_pet_ailment(turn: BattleTurn, burning: bool) -> void:
	var color: Color = Color("ef792c") if burning else Color("72a943")
	pet.show_health(turn.after_pet_burn_health if burning else turn.pet_health)
	pet.impact(color, Constants.STATUS_TICK_DURATION)
	AM.play_battle_sfx(Constants.Sfx.BURN if burning else Constants.Sfx.POISON)
	var snapshot: BattleStatusSnapshot = turn.after_pet_burn_statuses if burning else turn.final_statuses
	if snapshot != null:
		pet.show_timed_statuses(snapshot.pet)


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
	var duration: float = Constants.ULTIMATE_DURATION if ultimate else Constants.SKILL_DURATION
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
			enemies[slot].impact("−%d" % activation.enemy_damage[slot], activation.skill.color, Constants.IMPACT_DURATION, false, null, true)
			combat_effect.burst(enemies[slot].effect_position(), activation.skill.color,
				Constants.IMPACT_EFFECT_DURATION, 1.3, activation.skill.particle_texture if activation.skill.particle_texture != null else BattleParticleArt.for_visual(activation.skill.visual))
			_drop_bounty(slot, activation.enemy_health[slot])
	if activation.skill.has_effect(SkillEffectData.Kind.HEAL):
		player.show_health(activation.player_health)
		SB.player_health_presented.emit(activation.player_health)
		player.impact("+%d" % activation.healing, activation.skill.color,
			Constants.IMPACT_DURATION, false, HEAL_ICON)
	if activation.skill.has_effect(SkillEffectData.Kind.SHIELD):
		player.impact("+%d" % activation.shielding, activation.skill.color,
			Constants.IMPACT_DURATION, false, SHIELD_ICON)
	if activation.skill.has_effect(SkillEffectData.Kind.HINT):
		player.impact("+%d" % activation.skill.effect_duration(SkillEffectData.Kind.HINT), activation.skill.color,
			Constants.IMPACT_EFFECT_DURATION, false, activation.skill.icon_texture)
	if activation.skill.has_effect(SkillEffectData.Kind.FREEZE):
		player.impact("+%d" % activation.skill.effect_duration(SkillEffectData.Kind.FREEZE), activation.skill.color,
			Constants.IMPACT_EFFECT_DURATION, false, activation.skill.icon_texture)
	if activation.skill.has_effect(SkillEffectData.Kind.REFLECT):
		player.impact("+%d" % activation.skill.effect_duration(SkillEffectData.Kind.REFLECT), activation.skill.color,
			Constants.IMPACT_EFFECT_DURATION, false, activation.skill.icon_texture)
	if activation.pet_state != null:
		pet.display(activation.pet_state)
		if activation.pet_healing > 0:
			pet.impact(Color.GREEN, Constants.IMPACT_EFFECT_DURATION)
			combat_effect.burst(pet.effect_position(), Color.GREEN, Constants.IMPACT_EFFECT_DURATION, 0.8, BattleParticleArt.HEAL_LEAF)
	_show_status_snapshot(activation.statuses)
	if activation.skill.slot.kind != Constants.SkillKind.SUPPORT:
		shake(Constants.SHAKE_STRENGTH * (1.5 if activation.skill.slot.kind == Constants.SkillKind.ULTIMATE else 1.0))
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
		enemies[slot].impact("−%d" % amounts[slot], color, Constants.IMPACT_DURATION)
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
		BattleStatusSnapshot.remaining(snapshot.player, SkillEffectData.Kind.POISON))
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
	if _session.has_next_form(slot):
		return
	var origin: Vector2 = to_global(enemies[slot].effect_position())
	combat_effect.burst(enemies[slot].effect_position(), Color.GOLD, Constants.IMPACT_EFFECT_DURATION)
	if _session.enemy_money(slot) > 0:
		SB.coin_pickup_presented.emit(origin, _session.enemy_money(slot))
		AM.play_battle_sfx(Constants.Sfx.COIN)
