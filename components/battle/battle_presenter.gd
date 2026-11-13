extends Node2D

# --- @onready ---

@onready var player: BattleFighter = %Player
@onready var enemies: Array[BattleFighter] = [%Enemy1, %Enemy2, %Enemy3]

# --- State ---

var _config: BattleData
var _sequence: Tween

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
	_config = config
	player.configure(config.player, -1)
	for slot: int in enemies.size():
		enemies[slot].reset_effects()
		enemies[slot].visible = slot < config.enemies.size()
		if slot < config.enemies.size():
			enemies[slot].configure(config.enemies[slot], slot)
		else:
			enemies[slot].set_selectable(false)


func _on_question_changed(session: BattleSession) -> void:
	for slot: int in session.options.size():
		enemies[slot].set_option(session.options[slot], true)


func _on_enemy_selected(slot: int) -> void:
	SB.answer_selected.emit(slot)


func _on_battle_changed(session: BattleSession) -> void:
	player.show_health(session.player_health)
	for slot: int in session.enemy_health.size():
		enemies[slot].show_health(session.enemy_health[slot])


func _on_turn_started(turn: BattleTurn) -> void:
	for enemy: BattleFighter in enemies:
		enemy.set_selectable(false)
	var target: BattleFighter = enemies[turn.selected_slot]
	var contact: Vector2 = target.home_position + Vector2(-230, 0)
	_sequence = create_tween()
	_sequence.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_sequence.tween_property(player, "position", contact, _config.approach_duration)
	_sequence.tween_callback(_player_impact.bind(turn))
	_sequence.tween_interval(_config.impact_duration)
	_sequence.tween_property(player, "position", player.home_position, _config.return_duration)
	if not turn.is_correct:
		_sequence.tween_property(target, "position", player.home_position + Vector2(220, 0), _config.approach_duration)
		_sequence.tween_callback(_counter_impact.bind(turn))
		_sequence.tween_interval(_config.impact_duration)
		_sequence.tween_property(target, "position", target.home_position, _config.return_duration)
	_sequence.tween_interval(_config.feedback_duration)
	_sequence.tween_callback(func() -> void: SB.turn_presented.emit(turn.battle_id, turn.turn_id))


func _on_battle_finished(session: BattleSession) -> void:
	AM.play_battle_sfx(Constants.Sfx.WIN if session.state == Constants.BattleState.VICTORY else Constants.Sfx.LOSE)

# --- Private ---

func _player_impact(turn: BattleTurn) -> void:
	var target: BattleFighter = enemies[turn.selected_slot]
	player.punch(_config.impact_duration)
	if turn.is_correct:
		target.impact("−%d" % _config.hit_damage, _config.feedback.hit_color, _config.impact_duration)
		AM.play_battle_sfx(Constants.Sfx.HIT)
	else:
		target.impact("БЛОК", _config.feedback.block_color, _config.impact_duration, true)
		AM.play_battle_sfx(Constants.Sfx.BLOCK)
	enemies[turn.correct_slot].mark_answer(_config.feedback.hit_color)


func _counter_impact(turn: BattleTurn) -> void:
	enemies[turn.selected_slot].punch(_config.impact_duration)
	player.impact("−%d" % _config.mistake_damage, _config.feedback.hurt_color, _config.impact_duration)
	AM.play_battle_sfx(Constants.Sfx.COUNTER)
