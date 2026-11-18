extends Node2D

# --- Constants ---

const SHIELD_ICON: Texture2D = preload("res://assets/battle/icons/skills/shield.png")
const HEAL_ICON: Texture2D = preload("res://assets/battle/icons/skills/heal.png")
const ICE_ICON: Texture2D = preload("res://assets/battle/icons/skills/ice.png")

# --- @onready ---

@onready var player: BattleFighter = %Player
@onready var enemies: Array[BattleFighter] = [%Enemy1, %Enemy2, %Enemy3, %Enemy4, %Enemy5, %Enemy6]
@onready var skill_effect: SkillEffect = %SkillEffect
@onready var combat_effect: CombatEffect = %CombatEffect
@onready var boss_body: Sprite2D = %BossBody
@onready var hit_stop: HitStop = %HitStop

# --- State ---

var _config: BattleData
var _sequence: Tween
var _shake: Tween
var _generations: Array[int] = []
var _dropped: Array[bool] = []

# --- Lifecycle ---

func _ready() -> void:
	SB.battle_started.connect(_on_battle_started)
	SB.turn_started.connect(_on_turn_started)
	SB.battle_changed.connect(_on_battle_changed)
	SB.battle_finished.connect(_on_battle_finished)

# --- Handlers ---

func _on_battle_started(config: BattleData) -> void:
	hit_stop.cancel()
	if _sequence != null:
		_sequence.kill()
	if _shake != null:
		_shake.kill()
	position = Vector2.ZERO
	_config = config
	boss_body.texture = config.boss_texture
	boss_body.hide()
	skill_effect.cancel()
	combat_effect.cancel()
	player.configure(config.player, -1)
	_generations.clear()
	_dropped.clear()
	for slot: int in enemies.size():
		_generations.append(-1)
		_dropped.append(false)
		enemies[slot].reset_effects()
		enemies[slot].hide()
		enemies[slot].set_selectable(false)


func _on_battle_changed(session: BattleSession) -> void:
	boss_body.visible = session.is_boss_pack()
	if _generations[0] != session.enemy_generations[0] and session.pack_healing_received > 0:
		player.impact("+%d" % session.pack_healing_received, _config.feedback.hit_color,
			_config.impact_effect_duration, false, HEAL_ICON)
	player.show_health(session.player_health)
	player.show_statuses(session.shield, 0, session.reflect_charges,
		session.hint_charges + int(session.hint_visible), session.player_burn_turns, session.player_poison_turns)
	for slot: int in session.enemy_health.size():
		if _generations[slot] != session.enemy_generations[slot]:
			_generations[slot] = session.enemy_generations[slot]
			enemies[slot].configure(session.enemy_data(slot), slot)
			enemies[slot].answer_button.hide()
			enemies[slot].set_selectable(false)
			enemies[slot].overhead.position = Vector2(0, -280)
			enemies[slot].set_boss_target(session.is_boss_pack())
			if session.enemy_health[slot] > 0:
				enemies[slot].arrive(_config.approach_duration)
				AM.play_battle_sfx(Constants.Sfx.SPAWN)
		enemies[slot].visible = session.enemy_health[slot] > 0
		enemies[slot].show_health(session.enemy_health[slot])
		enemies[slot].show_statuses(0, session.freeze_charges, 0, 0,
			session.enemy_burn_turns[slot], session.enemy_poison_turns[slot])


func _on_turn_started(turn: BattleTurn) -> void:
	_dropped.fill(false)
	var target: BattleFighter = enemies[turn.target_slot]
	var contact: Vector2 = target.home_position + Vector2(-230, 0)
	_sequence = create_tween()
	_sequence.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if turn.is_correct and not turn.is_skill_action:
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
	for activation: SkillActivation in turn.skills:
		_sequence.tween_callback(_present_skill.bind(activation))
		var duration: float = _config.ultimate_duration if activation.skill.slot.kind == Constants.SkillKind.ULTIMATE else _config.skill_duration
		_sequence.tween_interval(duration * 0.45)
		_sequence.tween_callback(_skill_impact.bind(activation))
		_sequence.tween_interval(duration * 0.55)
	if not turn.is_correct and not turn.is_skill_action:
		if not turn.counter_frozen:
			_sequence.tween_callback(func() -> void: combat_effect.dash(target.home_effect_position(),
				player.home_effect_position() + Vector2(220, 0), _config.approach_duration, _config.feedback.hurt_color))
			if not boss_body.visible:
				_sequence.tween_property(target, "position", player.home_position + Vector2(220, 0), _config.approach_duration)
			else:
				_sequence.tween_interval(_config.approach_duration)
		_sequence.tween_callback(_counter_impact.bind(turn))
		_sequence.tween_interval(_config.impact_duration)
		if not boss_body.visible:
			_sequence.tween_property(target, "position", target.home_position, _config.return_duration)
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
	_sequence.tween_interval(_config.feedback_duration)
	_sequence.tween_callback(func() -> void: SB.turn_presented.emit(turn.battle_id, turn.action_id))


func _on_battle_finished(session: BattleSession) -> void:
	AM.play_battle_sfx(Constants.Sfx.WIN if session.state == Constants.BattleState.VICTORY else Constants.Sfx.LOSE)

# --- Public ---

func shake(strength: float) -> void:
	if _shake != null:
		_shake.kill()
	_shake = create_tween()
	_shake.tween_property(self, "position", Vector2(strength, -strength * 0.5), 0.025)
	_shake.tween_property(self, "position", Vector2(-strength * 0.6, strength * 0.3), 0.035)
	_shake.tween_property(self, "position", Vector2.ZERO, 0.06)

# --- Private ---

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
	else:
		target.impact("0", _config.feedback.block_color, _config.impact_duration, true, SHIELD_ICON)
		AM.play_battle_sfx(Constants.Sfx.BLOCK)
		combat_effect.burst(target.effect_position(), _config.feedback.block_color, _config.impact_effect_duration, 0.7)


func _counter_impact(turn: BattleTurn) -> void:
	SB.player_stats_presented.emit(turn.armor)
	player.show_statuses(turn.shield, 0, turn.reflect_charges, turn.hint_charges,
		turn.player_burn_turns, turn.player_poison_turns)
	_show_enemy_ailments(turn.action_burn_turns, turn.action_poison_turns, turn.freeze_charges)
	if turn.counter_frozen:
		enemies[turn.target_slot].impact("0", Color.SKY_BLUE, _config.impact_effect_duration, true, ICE_ICON)
		AM.play_battle_sfx(Constants.Sfx.FREEZE)
		return
	enemies[turn.target_slot].punch(_config.impact_duration)
	var protected: bool = turn.player_damage == 0
	player.show_health(turn.counter_player_health)
	SB.player_health_presented.emit(turn.counter_player_health)
	player.impact(str(turn.absorbed_damage) if protected else "−%d" % turn.player_damage,
		_config.feedback.block_color if protected else _config.feedback.hurt_color,
		_config.impact_duration, protected, SHIELD_ICON if protected else null, not protected)
	AM.play_battle_sfx(Constants.Sfx.COUNTER)
	combat_effect.burst(player.effect_position(),
		_config.feedback.block_color if protected else _config.feedback.hurt_color, _config.impact_effect_duration)
	shake(_config.shake_strength * 0.7)
	if turn.reflected_damage > 0:
		var target: BattleFighter = enemies[turn.target_slot]
		target.show_health(turn.action_enemy_health[turn.target_slot])
		target.impact("−%d" % turn.reflected_damage, Color.YELLOW_GREEN, _config.impact_effect_duration, false, SHIELD_ICON)
		_drop_bounty(turn.target_slot, turn.action_enemy_health[turn.target_slot])
	if turn.enemy_healing > 0:
		var enemy: BattleFighter = enemies[turn.target_slot]
		enemy.show_health(turn.action_enemy_health[turn.target_slot])
		enemy.impact("+%d" % turn.enemy_healing, Color.GREEN, _config.impact_effect_duration, false, HEAL_ICON)


func _present_player_ailment(turn: BattleTurn, burning: bool) -> void:
	var damage: int = turn.player_burn_damage if burning else turn.player_poison_damage
	var health: int = turn.after_player_burn_health if burning else turn.player_health
	var color: Color = Color("ef792c") if burning else Color("72a943")
	player.show_health(health)
	SB.player_health_presented.emit(health)
	player.impact("−%d" % damage, color, _config.status_tick_duration)
	combat_effect.burst(player.effect_position(), color, _config.status_tick_duration, 0.65,
		BattleParticleArt.FLAME if burning else BattleParticleArt.POISON_BUBBLE)
	AM.play_battle_sfx(Constants.Sfx.BURN if burning else Constants.Sfx.POISON)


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
	if activation.enemy_damage.any(func(amount: int) -> bool: return amount > 0):
		hit_stop.play()
	player.show_statuses(activation.shield, 0, activation.reflect_charges, activation.hint_charges)
	_show_enemy_ailments(activation.enemy_burn_turns, activation.enemy_poison_turns, activation.freeze_charges)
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
	if activation.skill.slot.kind != Constants.SkillKind.SUPPORT:
		shake(_config.shake_strength * (1.5 if activation.skill.slot.kind == Constants.SkillKind.ULTIMATE else 1.0))
	AM.play_battle_sfx(Constants.Sfx.HIT)


func _show_enemy_ailments(burn_turns: Array[int], poison_turns: Array[int], freeze: int) -> void:
	for slot: int in burn_turns.size():
		enemies[slot].show_statuses(0, freeze, 0, 0, burn_turns[slot], poison_turns[slot])


func _present_ailment_tick(turn: BattleTurn, burning: bool) -> void:
	var amounts: Array[int] = turn.burn_damage if burning else turn.poison_damage
	var health: Array[int] = turn.after_burn_health if burning else turn.enemy_health
	var color: Color = Color("ef792c") if burning else Color("72a943")
	for slot: int in amounts.size():
		if amounts[slot] <= 0:
			continue
		enemies[slot].show_health(health[slot])
		enemies[slot].impact("−%d" % amounts[slot], color, _config.impact_duration)
		combat_effect.burst(enemies[slot].effect_position(), color, _config.status_tick_duration, 0.65,
			BattleParticleArt.FLAME if burning else BattleParticleArt.POISON_BUBBLE)
		_drop_bounty(slot, health[slot])
	if burning:
		_show_enemy_ailments(turn.after_burn_turns, turn.action_poison_turns, turn.freeze_charges)
	else:
		_show_enemy_ailments(turn.enemy_burn_turns, turn.enemy_poison_turns, turn.freeze_charges)
	AM.play_battle_sfx(Constants.Sfx.BURN if burning else Constants.Sfx.POISON)


func _drop_bounty(slot: int, health: int) -> void:
	if health > 0 or _dropped[slot]:
		return
	_dropped[slot] = true
	var origin: Vector2 = to_global(enemies[slot].effect_position())
	combat_effect.burst(enemies[slot].effect_position(), Color.GOLD, _config.impact_effect_duration)
	if _config.coins_per_enemy > 0:
		SB.coin_pickup_presented.emit(origin, _config.coins_per_enemy)
		AM.play_battle_sfx(Constants.Sfx.COIN)
