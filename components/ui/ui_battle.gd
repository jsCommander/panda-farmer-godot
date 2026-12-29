class_name BattleUI extends LevelUI

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
# Only actionable learning content and a compact player status stay on the battlefield.
@onready var panda_status: PandaStatus = %PandaStatus
@onready var coin_flight: CoinFlight = %CoinFlight
@onready var prompt_label: Label = %PromptLabel
@onready var question_panel: PanelContainer = %QuestionPanel
@onready var answers: BattleAnswers = %Answers
@onready var skill_hand: BattleSkillHand = %SkillHand
@onready var battle_progress: BattleProgress = %BattleProgress

# --- State ---

var panda_data: PandaStatusData = PandaStatusData.new()


# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	answers.connect_campaign()
	panda_status.data = panda_data
	SB.player_changed.connect(_on_player_changed)
	SB.battle_started.connect(_on_battle_started)
	SB.question_changed.connect(_on_question_changed)
	SB.battle_changed.connect(_on_battle_changed)
	SB.combat_started.connect(_on_combat_started)
	SB.answer_submitted.connect(_on_answer_submitted)
	SB.skill_presented.connect(_on_skill_presented)
	SB.player_health_presented.connect(_on_player_health_presented)
	SB.coin_pickup_presented.connect(_on_coin_pickup)
	coin_flight.arrived.connect(_on_coin_arrived)
	skill_hand.skill_requested.connect(_on_skill_requested)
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


func _on_skill_requested(slot: int, target: int) -> void:
	SB.skill_use_requested.emit(slot, target)


func _on_battle_started() -> void:
	answers.set_answer_font(PD.campaign.learning_course.answer_font)
	coin_flight.cancel()
	panda_status.reset_coin_flash()


func _on_question_changed(battle: BattleLevel) -> void:
	prompt_label.text = battle.question.text
	var length: int = prompt_label.text.length()
	prompt_label.add_theme_font_size_override("font_size", 40 if length > 30 else (54 if length > 16 else 72))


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


func _on_answer_submitted(slot: int, correct: bool) -> void:
	if correct:
		skill_hand.collect_from(answers.answer_center(slot))


func _on_combat_started(result: BattleSimulationResult) -> void:
	skill_hand.lock(result.state.light)


func _on_skill_presented(slot: int) -> void:
	skill_hand.flash(slot)


# --- Private ---

func _refresh_wallet() -> void:
	panda_data.money = PD.player.money
