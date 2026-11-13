extends Control

# --- @onready ---

@onready var title_label: Label = %TitleLabel
@onready var subtitle_label: Label = %SubtitleLabel
@onready var deck_label: Label = %DeckLabel
@onready var instruction_label: Label = %InstructionLabel
@onready var prompt_label: Label = %PromptLabel
@onready var turn_label: Label = %TurnLabel
@onready var stats_label: Label = %StatsLabel
@onready var feedback_label: Label = %FeedbackLabel
@onready var detail_label: Label = %DetailLabel
@onready var result_overlay: Control = %ResultOverlay
@onready var result_title: Label = %ResultTitle
@onready var result_detail: Label = %ResultDetail
@onready var result_stats: Label = %ResultStats
@onready var audio_button: Button = %AudioButton
@onready var replay_button: Button = %ReplayButton

# --- State ---

var _feedback: BattleFeedback

# --- Lifecycle ---

func _ready() -> void:
	SB.battle_started.connect(_on_battle_started)
	SB.question_changed.connect(_on_question_changed)
	SB.turn_started.connect(_on_turn_started)
	SB.battle_changed.connect(_on_battle_changed)
	SB.battle_finished.connect(_on_battle_finished)
	SB.audio_mute_changed.connect(_on_audio_mute_changed)
	%RestartButton.pressed.connect(_on_restart_pressed)
	replay_button.pressed.connect(_on_restart_pressed)
	audio_button.pressed.connect(func() -> void: SB.audio_toggle_requested.emit())
	result_overlay.hide()
	_on_audio_mute_changed(AM.muted)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		get_viewport().set_input_as_handled()
		SB.restart_requested.emit()

# --- Handlers ---

func _on_battle_started(config: BattleData) -> void:
	_feedback = config.feedback
	title_label.text = config.title
	subtitle_label.text = config.subtitle
	deck_label.text = config.deck.title
	instruction_label.text = config.deck.instruction
	feedback_label.text = "Твой ход. Найди подходящее слово!"
	feedback_label.modulate = Color.WHITE
	detail_label.text = "Верный ответ — удар. Ошибка — блок и ответный удар."
	result_overlay.hide()
	replay_button.release_focus()


func _on_question_changed(session: BattleSession) -> void:
	prompt_label.text = session.entry.prompt
	turn_label.text = "ХОД %02d  /  ТВОЯ ОЧЕРЕДЬ" % (session.turns + 1)


func _on_battle_changed(session: BattleSession) -> void:
	stats_label.text = "Верно: %d    ·    Ошибок: %d" % [session.correct_answers, session.turns - session.correct_answers]


func _on_turn_started(turn: BattleTurn) -> void:
	turn_label.text = "ХОД %02d  /  АТАКА" % turn.turn_id
	if turn.is_correct:
		feedback_label.text = "Верно! Панда наносит удар."
		feedback_label.modulate = _feedback.hit_color.darkened(0.25)
	else:
		feedback_label.text = "Блок! Враг отвечает на ошибку."
		feedback_label.modulate = _feedback.hurt_color.darkened(0.25)
	detail_label.text = "%s  →  %s" % [turn.prompt, turn.expected_answer]


func _on_battle_finished(session: BattleSession) -> void:
	var won: bool = session.state == Constants.BattleState.VICTORY
	result_title.text = "Отличный бой!" if won else "Попробуем ещё?"
	result_detail.text = "Все овечки побеждены. Слова стали сильнее!" if won else "Жизни закончились, но новые слова остались с тобой."
	result_stats.text = "%d верных ответов     ·     %d ошибок\nТочность — %d%%" % [
		session.correct_answers, session.turns - session.correct_answers,
		LearningUtils.accuracy(session.correct_answers, session.turns)]
	turn_label.text = "ПОБЕДА" if won else "БОЙ ЗАВЕРШЁН"
	result_overlay.show()
	replay_button.grab_focus()


func _on_audio_mute_changed(muted: bool) -> void:
	audio_button.text = "Звук: выкл." if muted else "Звук: вкл."


func _on_restart_pressed() -> void:
	SB.restart_requested.emit()
