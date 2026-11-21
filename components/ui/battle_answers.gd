class_name BattleAnswers extends HBoxContainer

# --- State ---

var buttons: Array[Button] = []
var _correct_slot: int = -1


# --- Lifecycle ---

func _ready() -> void:
	add_theme_constant_override("separation", 18)
	for slot: int in 3:
		var button: Button = Button.new()
		button.custom_minimum_size = Vector2(0, 112)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.theme_type_variation = &"Answer"
		button.focus_mode = Control.FOCUS_NONE
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.shortcut = LearningUtils.number_shortcut(slot)
		button.shortcut_in_tooltip = false
		button.pressed.connect(func() -> void: SB.answer_selected.emit(slot))
		add_child(button)
		buttons.append(button)
	SB.question_changed.connect(_on_question_changed)
	SB.combat_started.connect(_on_combat_started)
	SB.answer_submitted.connect(_on_answer_submitted)
	SB.battle_changed.connect(_on_battle_changed)


# --- Handlers ---

func _on_question_changed(battle: BattleLevel) -> void:
	_correct_slot = battle.correct_slot
	for slot: int in buttons.size():
		var button: Button = buttons[slot]
		button.text = battle.options[slot]
		button.modulate = Color.WHITE
		button.disabled = battle.state != Constants.BattleState.AWAITING_ANSWER
		var font_size: int = 22 if button.text.length() > 48 else (24 if button.text.length() > 32 else (28 if button.text.length() > 18 else 36))
		button.add_theme_font_size_override("font_size", font_size)
	if battle.answer_revealed:
		buttons[_correct_slot].modulate = preload("res://game_data/battle/default_feedback.tres").hit_color.lightened(0.35)


func _on_combat_started(_result: BattleSimulationResult) -> void:
	for button: Button in buttons:
		button.disabled = true


func _on_answer_submitted(slot: int, correct: bool) -> void:
	buttons[slot].modulate = Color("a9d58c") if correct else Color("edb5ae")


func _on_battle_changed(battle: BattleLevel) -> void:
	for button: Button in buttons:
		button.disabled = battle.state != Constants.BattleState.AWAITING_ANSWER
