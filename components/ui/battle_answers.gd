class_name BattleAnswers extends HBoxContainer

var buttons: Array[Button] = []


func _ready() -> void:
	add_theme_constant_override("separation", 18)
	minimum_size_changed.connect(func() -> void: _fit_height.call_deferred())
	for slot: int in 3:
		var button: Button = Button.new()
		button.custom_minimum_size = Vector2(0, 160)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.theme_type_variation = &"Answer"
		button.focus_mode = Control.FOCUS_NONE
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.shortcut = LearningUtils.number_shortcut(slot)
		button.shortcut_in_tooltip = false
		button.pressed.connect(func() -> void: SB.answer_selected.emit(slot))
		add_child(button)
		buttons.append(button)
	SB.question_changed.connect(_question)
	SB.turn_started.connect(_turn)
	SB.battle_changed.connect(_state)


func _question(session: BattleSession) -> void:
	for slot: int in buttons.size():
		var button: Button = buttons[slot]
		button.text = session.options[slot].answer
		button.modulate = Color.WHITE
		button.disabled = session.state != Constants.BattleState.AWAITING_ANSWER
		var font_size: int = 22 if button.text.length() > 48 else (24 if button.text.length() > 32 else (28 if button.text.length() > 18 else 36))
		button.add_theme_font_size_override("font_size", font_size)
	if session.hint_visible:
		buttons[session.options.find(session.entry)].modulate = session.config.feedback.hit_color.lightened(0.35)
	_fit_height.call_deferred()


func _fit_height() -> void:
	# Keep width fixed while wrapped text settles; shrink after a longer answer.
	size.y = maxf(160.0, get_combined_minimum_size().y)


func _turn(turn: BattleTurn) -> void:
	for button: Button in buttons:
		button.disabled = true
	buttons[turn.selected_slot].modulate = Color("a9d58c") if turn.is_correct else Color("edb5ae")


func _state(session: BattleSession) -> void:
	for button: Button in buttons:
		button.disabled = session.state != Constants.BattleState.AWAITING_ANSWER
