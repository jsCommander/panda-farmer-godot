class_name BattleAnswers extends HBoxContainer

# --- Signals ---

signal selected(slot: int)

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus

# --- State ---

var buttons: Array[Button] = []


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
		button.pressed.connect(selected.emit.bind(slot))
		add_child(button)
		buttons.append(button)


# --- Handlers ---

func _on_question_changed(battle: BattleLevel) -> void:
	present(battle.options, battle.state == Constants.BattleState.AWAITING_ANSWER)


func _on_combat_started(_result: BattleSimulationResult) -> void:
	set_enabled(false)


func _on_answer_submitted(slot: int, correct: bool) -> void:
	show_answer(slot, correct)


func _on_battle_changed(battle: BattleLevel) -> void:
	set_enabled(battle.state == Constants.BattleState.AWAITING_ANSWER)


# --- Public ---

func answer_center(slot: int) -> Vector2:
	return buttons[slot].get_global_rect().get_center()


func connect_campaign() -> void:
	selected.connect(SB.answer_selected.emit)
	SB.question_changed.connect(_on_question_changed)
	SB.combat_started.connect(_on_combat_started)
	SB.answer_submitted.connect(_on_answer_submitted)
	SB.battle_changed.connect(_on_battle_changed)


func present(options: Array[String], enabled: bool = true) -> void:
	for slot: int in buttons.size():
		buttons[slot].text = options[slot]
		buttons[slot].modulate = Color.WHITE
	set_enabled(enabled)


func set_enabled(enabled: bool) -> void:
	for button: Button in buttons:
		button.disabled = not enabled


func show_answer(slot: int, correct: bool) -> void:
	buttons[slot].modulate = Color("a9d58c") if correct else Color("edb5ae")


func set_answer_font(font: Font) -> void:
	for button: Button in buttons:
		button.add_theme_font_override("font", font)
