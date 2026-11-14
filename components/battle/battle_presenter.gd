extends Node2D

# --- @onready ---

@onready var player: BattleFighter = %Player
@onready var enemies: Array[BattleFighter] = [%Enemy1, %Enemy2, %Enemy3]
@onready var skill_effect: SkillEffect = %SkillEffect
@onready var combat_effect: CombatEffect = %CombatEffect
@onready var boss_body: Sprite2D = %BossBody

# --- State ---

var _config: BattleData
var _sequence: Tween
var _shake: Tween
var _generations: Array[int] = []
var _dropped: Array[bool] = []

# --- Lifecycle ---

func _ready() -> void:
	SB.battle_started.connect(_on_battle_started)
	SB.question_changed.connect(_on_question_changed)
	SB.turn_started.connect(_on_turn_started)
	SB.battle_changed.connect(_on_battle_changed)
	SB.battle_finished.connect(_on_battle_finished)
	for enemy: BattleFighter in enemies:
		enemy.selected.connect(_on_enemy_selected)

# --- Handlers ---

func _on_battle_started(config: BattleData) -> void:
	if _sequence != null:
		_sequence.kill()
	if _shake != null:
		_shake.kill()
	position = Vector2.ZERO
	_config = config
	boss_body.texture = config.boss_texture
	boss_body.visible = config.boss_texture != null
	skill_effect.cancel()
	combat_effect.cancel()
	player.configure(config.player, -1)
	_generations.clear()
	_dropped.clear()
	for slot: int in enemies.size():
		_generations.append(0)
		_dropped.append(false)
		enemies[slot].reset_effects()
		enemies[slot].visible = slot < config.enemies.size()
		if slot < config.enemies.size():
			enemies[slot].configure(config.enemies[slot], slot)
			enemies[slot].set_boss_target(config.boss_texture != null)
		else:
			enemies[slot].set_selectable(false)


func _on_question_changed(session: BattleSession) -> void:
	for slot: int in session.options.size():
		enemies[slot].set_option(session.options[slot], true)
	if session.hint_visible:
		enemies[session.options.find(session.entry)].mark_answer(_config.feedback.hit_color)


func _on_enemy_selected(slot: int) -> void:
	SB.answer_selected.emit(slot)


func _on_battle_changed(session: BattleSession) -> void:
	player.show_health(session.player_health)
	player.show_statuses(session.shield, 0, session.reflect_charges,
		session.hint_charges + int(session.hint_visible))
	for slot: int in session.enemy_health.size():
		if _generations[slot] != session.enemy_generations[slot]:
			_generations[slot] = session.enemy_generations[slot]
			enemies[slot].configure(_config.enemies[slot], slot)
			enemies[slot].set_boss_target(_config.boss_texture != null)
			if _config.boss_texture == null:
				enemies[slot].arrive(_config.approach_duration)
			AM.play_battle_sfx(Constants.Sfx.SPAWN)
		enemies[slot].show_health(session.enemy_health[slot])
		enemies[slot].show_statuses(0, session.freeze_charges, 0, 0,
			session.enemy_burn_turns[slot], session.enemy_poison_turns[slot])


func _on_turn_started(turn: BattleTurn) -> void:
	_dropped.fill(false)
	AM.play_battle_sfx(Constants.Sfx.DASH)
	for enemy: BattleFighter in enemies:
		enemy.set_selectable(false)
	var target: BattleFighter = enemies[turn.selected_slot]
	var contact: Vector2 = target.home_position + Vector2(-230, 0)
	combat_effect.dash(player.home_effect_position(), contact + _config.player.impact_offset,
		_config.approach_duration + _config.impact_duration, _config.feedback.hit_color)
	_sequence = create_tween()
	_sequence.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_sequence.tween_property(player, "position", contact, _config.approach_duration)
	_sequence.tween_callback(_player_impact.bind(turn))
	_sequence.tween_interval(_config.impact_duration)
	_sequence.tween_property(player, "position", player.home_position, _config.return_duration)
	for activation: SkillActivation in turn.skills:
		_sequence.tween_callback(_present_skill.bind(activation))
		var duration: float = _config.ultimate_duration if activation.skill.slot.kind == Constants.SkillKind.ULTIMATE else _config.skill_duration
		_sequence.tween_interval(duration * 0.45)
		_sequence.tween_callback(_skill_impact.bind(activation))
		_sequence.tween_interval(duration * 0.55)
	if not turn.is_correct:
		if not turn.counter_frozen:
			_sequence.tween_callback(func() -> void: combat_effect.dash(target.home_effect_position(),
				player.home_effect_position() + Vector2(220, 0), _config.approach_duration, _config.feedback.hurt_color))
			if _config.boss_texture == null:
				_sequence.tween_property(target, "position", player.home_position + Vector2(220, 0), _config.approach_duration)
			else:
				_sequence.tween_interval(_config.approach_duration)
		_sequence.tween_callback(_counter_impact.bind(turn))
		_sequence.tween_interval(_config.impact_duration)
		if _config.boss_texture == null:
			_sequence.tween_property(target, "position", target.home_position, _config.return_duration)
		else:
			_sequence.tween_interval(_config.return_duration)
	if turn.burn_damage.any(func(amount: int) -> bool: return amount > 0):
		_sequence.tween_callback(_present_ailment_tick.bind(turn, true))
		_sequence.tween_interval(_config.status_tick_duration)
	if turn.poison_damage.any(func(amount: int) -> bool: return amount > 0):
		_sequence.tween_callback(_present_ailment_tick.bind(turn, false))
		_sequence.tween_interval(_config.status_tick_duration)
	_sequence.tween_interval(_config.feedback_duration)
	_sequence.tween_callback(func() -> void: SB.turn_presented.emit(turn.battle_id, turn.turn_id))


func _on_battle_finished(session: BattleSession) -> void:
	AM.play_battle_sfx(Constants.Sfx.WIN if session.state == Constants.BattleState.VICTORY else Constants.Sfx.LOSE)

# --- Private ---

func _player_impact(turn: BattleTurn) -> void:
	var target: BattleFighter = enemies[turn.selected_slot]
	player.punch(_config.impact_duration)
	if turn.is_correct:
		target.show_health(turn.base_enemy_health[turn.selected_slot])
		target.impact("−%d" % _config.hit_damage, _config.feedback.hit_color, _config.impact_duration)
		AM.play_battle_sfx(Constants.Sfx.HIT)
		combat_effect.burst(target.effect_position(), _config.feedback.hit_color, _config.impact_effect_duration)
		shake(_config.shake_strength)
		_drop_bounty(turn.selected_slot, turn.base_enemy_health[turn.selected_slot])
	else:
		target.impact("БЛОК", _config.feedback.block_color, _config.impact_duration, true)
		AM.play_battle_sfx(Constants.Sfx.BLOCK)
		combat_effect.burst(target.effect_position(), _config.feedback.block_color, _config.impact_effect_duration, 0.7)
	enemies[turn.correct_slot].mark_answer(_config.feedback.hit_color)


func _counter_impact(turn: BattleTurn) -> void:
	player.show_statuses(turn.shield, 0, turn.reflect_charges, turn.hint_charges)
	_show_enemy_ailments(turn.action_burn_turns, turn.action_poison_turns, turn.freeze_charges)
	if turn.counter_frozen:
		enemies[turn.selected_slot].impact("ЗАМОРОЖЕН", Color.SKY_BLUE, _config.impact_effect_duration)
		AM.play_battle_sfx(Constants.Sfx.FREEZE)
		return
	enemies[turn.selected_slot].punch(_config.impact_duration)
	var protected: bool = turn.player_damage == 0
	player.show_health(turn.player_health)
	SB.player_health_presented.emit(turn.player_health)
	player.impact("ЩИТ" if protected else "−%d" % turn.player_damage,
		_config.feedback.block_color if protected else _config.feedback.hurt_color,
		_config.impact_duration, protected)
	AM.play_battle_sfx(Constants.Sfx.COUNTER)
	combat_effect.burst(player.effect_position(),
		_config.feedback.block_color if protected else _config.feedback.hurt_color, _config.impact_effect_duration)
	shake(_config.shake_strength * 0.7)
	if turn.reflected_damage > 0:
		var target: BattleFighter = enemies[turn.selected_slot]
		target.show_health(turn.action_enemy_health[turn.selected_slot])
		target.impact("СТРАЖ −%d" % turn.reflected_damage, Color.YELLOW_GREEN, _config.impact_effect_duration)
		_drop_bounty(turn.selected_slot, turn.action_enemy_health[turn.selected_slot])


func _present_skill(activation: SkillActivation) -> void:
	var targets: Array[Vector2] = []
	for slot: int in activation.enemy_damage.size():
		if activation.enemy_damage[slot] > 0 or activation.applied_burn[slot] or activation.applied_poison[slot]:
			targets.append(enemies[slot].home_effect_position())
	if activation.skill.freeze_charges > 0:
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
	player.show_statuses(activation.shield, 0, activation.reflect_charges, activation.hint_charges)
	_show_enemy_ailments(activation.enemy_burn_turns, activation.enemy_poison_turns, activation.freeze_charges)
	for slot: int in activation.enemy_damage.size():
		if activation.enemy_damage[slot] > 0:
			enemies[slot].show_health(activation.enemy_health[slot])
			enemies[slot].impact("−%d" % activation.enemy_damage[slot], activation.skill.color, _config.impact_duration)
			combat_effect.burst(enemies[slot].effect_position(), activation.skill.color,
				_config.impact_effect_duration, 1.3)
			_drop_bounty(slot, activation.enemy_health[slot])
	if activation.skill.healing > 0:
		player.show_health(activation.player_health)
		SB.player_health_presented.emit(activation.player_health)
		player.impact("+%d HP" % activation.healing if activation.healing > 0 else "HP полные",
			activation.skill.color, _config.impact_duration)
	if activation.skill.shielding > 0:
		player.impact("+%d защиты" % activation.shielding, activation.skill.color, _config.impact_duration)
	if activation.skill.hints > 0:
		player.impact("ПОДСКАЗКА", activation.skill.color, _config.impact_effect_duration)
	if activation.skill.freeze_charges > 0:
		player.impact("ВРЕМЯ ЗАМЕРЛО", activation.skill.color, _config.impact_effect_duration)
	if activation.skill.reflect_charges > 0:
		player.impact("СТРАЖ ГОТОВ", activation.skill.color, _config.impact_effect_duration)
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
		combat_effect.burst(enemies[slot].effect_position(), color, _config.status_tick_duration, 0.65)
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


func shake(strength: float) -> void:
	if _shake != null:
		_shake.kill()
	_shake = create_tween()
	_shake.tween_property(self, "position", Vector2(strength, -strength * 0.5), 0.025)
	_shake.tween_property(self, "position", Vector2(-strength * 0.6, strength * 0.3), 0.035)
	_shake.tween_property(self, "position", Vector2.ZERO, 0.06)
