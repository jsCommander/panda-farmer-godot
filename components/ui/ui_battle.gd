class_name BattleUI extends LevelUI

# --- @onready ---

# Only actionable learning content and a compact player status stay on the battlefield.
@onready var panda_status: PandaStatus = %PandaStatus
@onready var coin_flight: CoinFlight = %CoinFlight
@onready var prompt_label: Label = %PromptLabel
@onready var question_panel: PanelContainer = %QuestionPanel
@onready var answers: BattleAnswers = %Answers
@onready var skill_hand: BattleSkillHand = %SkillHand
@onready var battle_progress: BattleProgress = %BattleProgress
@onready var poison_status: HBoxContainer = %PoisonStatus
@onready var burn_status: HBoxContainer = %BurnStatus
@onready var weak_status: HBoxContainer = %WeakStatus
@onready var poison_count: Label = %PoisonCount
@onready var burn_count: Label = %BurnCount
@onready var weak_count: Label = %WeakCount
@onready var ailments_panel: PanelContainer = %AilmentsPanel

# --- State ---

var panda_data: PandaStatusData = PandaStatusData.new()
var _current_question: LearningQuestion


# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	panda_status.data = panda_data
	SB.player_changed.connect(_on_player_changed)
	SB.battle_started.connect(_on_battle_started)
	SB.question_changed.connect(_on_question_changed)
	SB.battle_changed.connect(_on_battle_changed)
	SB.combat_started.connect(_on_combat_started)
	SB.skill_presented.connect(_on_skill_presented)
	SB.player_health_presented.connect(_on_player_health_presented)
	SB.coin_pickup_presented.connect(_on_coin_pickup)
	coin_flight.arrived.connect(_on_coin_arrived)
	skill_hand.skill_requested.connect(_on_skill_requested)
	skill_hand.skill_preview_requested.connect(_on_skill_preview_requested)
	_refresh_wallet()


# --- Handlers ---

func _on_player_changed() -> void:
	# A purchase/reward notification must not overwrite live combat stats.
	_refresh_wallet()


func _on_player_health_presented(current: int) -> void:
	panda_data.health = current


func _on_coin_pickup(origin: Vector2, amount: int) -> void:
	coin_flight.launch(origin, panda_status.coin_target(), amount)


func _on_coin_arrived() -> void:
	panda_status.flash_coins()


func _on_skill_requested(slot: int) -> void:
	SB.skill_use_requested.emit(slot)


func _on_skill_preview_requested(slot: int) -> void:
	SB.skill_preview_requested.emit(slot)


func _on_battle_started() -> void:
	coin_flight.cancel()
	panda_status.reset_coin_flash()


func _on_question_changed(battle: BattleLevel) -> void:
	_current_question = battle.question
	_show_question(battle.answer_revealed)
	var progress: Dictionary = battle.get_learning_progress()
	var history: QuestionProgress = progress.question_progress.get(battle.question.id)
	prompt_label.tooltip_text = LearningText.accuracy(history.shown_count, history.correct_count) if history != null else "Нет ответов"
	var source: LearningTopic = battle.question_topic()
	if source != null and battle.level_data.is_boss:
		prompt_label.tooltip_text = "Повторение · %s\n%s" % [source.title, prompt_label.tooltip_text]


func _on_battle_changed(battle: BattleLevel) -> void:
	if battle_progress.total != battle.waves.size():
		battle_progress.configure(battle.waves.size(), false)
	panda_data.max_health = battle.player_stats.max_health
	panda_data.health = battle.player_health
	panda_data.attack = battle.player_stat_value(Constants.CombatStat.STRENGTH)
	panda_data.magic = battle.player_stat_value(Constants.CombatStat.MAGIC)
	panda_data.defense = battle.defense
	panda_data.magic_defense = battle.magic_defense
	skill_hand.configure(battle)
	battle_progress.set_progress(battle.waves_completed)
	poison_status.visible = battle.player_poison_turns > 0
	burn_status.visible = battle.player_burn_turns > 0
	weak_status.visible = battle.player_weakness_turns > 0
	poison_count.text = str(battle.player_poison_turns)
	burn_count.text = str(battle.player_burn_turns)
	weak_count.text = str(battle.player_weakness_turns)
	ailments_panel.visible = battle.player_poison_turns + battle.player_burn_turns + battle.player_weakness_turns > 0


func _on_combat_started(result: BattleSimulationResult) -> void:
	skill_hand.lock(result.state.charges)


func _on_skill_presented(slot: int) -> void:
	skill_hand.flash(slot)


# --- Private ---

func _show_question(reveal_answer: bool) -> void:
	prompt_label.text = _current_question.text
	if reveal_answer:
		prompt_label.text += " → " + _current_question.correct_answer
	var length: int = prompt_label.text.length()
	prompt_label.add_theme_font_size_override("font_size", 40 if length > 30 else (54 if length > 16 else 72))

func _refresh_wallet() -> void:
	panda_data.money = PD.player.money
