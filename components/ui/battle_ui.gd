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


# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	panda_status.data = panda_data
	SB.player_changed.connect(_on_player_changed)
	SB.battle_started.connect(_on_battle_started)
	SB.question_changed.connect(_on_question_changed)
	SB.battle_changed.connect(_on_battle_changed)
	SB.turn_started.connect(_on_turn_started)
	SB.skill_presented.connect(_on_skill_presented)
	SB.player_health_presented.connect(_on_player_health_presented)
	SB.player_stats_presented.connect(_on_player_stats_presented)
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


func _on_player_stats_presented(defense: int) -> void:
	panda_data.defense = defense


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


func _on_question_changed(session: BattleSession) -> void:
	prompt_label.text = session.entry.prompt
	var length: int = session.entry.prompt.length()
	prompt_label.add_theme_font_size_override("font_size", 40 if length > 30 else (54 if length > 16 else 72))


func _on_battle_changed(session: BattleSession) -> void:
	if battle_progress.total != session.waves.size():
		battle_progress.configure(session.waves.size(), false)
	panda_data.max_health = session.player_stats.max_health
	panda_data.health = session.player_health
	panda_data.attack = session.hit_damage()
	panda_data.defense = session.defense
	skill_hand.configure(session)
	battle_progress.set_progress(session.waves_completed)
	poison_status.visible = session.player_poison_turns > 0
	burn_status.visible = session.player_burn_turns > 0
	weak_status.visible = session.player_weakness_turns > 0
	poison_count.text = str(session.player_poison_turns)
	burn_count.text = str(session.player_burn_turns)
	weak_count.text = str(session.player_weakness_turns)
	ailments_panel.visible = session.player_poison_turns + session.player_burn_turns + session.player_weakness_turns > 0


func _on_turn_started(turn: BattleTurn) -> void:
	skill_hand.lock(turn.charges)


func _on_skill_presented(activation: SkillActivation) -> void:
	skill_hand.flash(activation.slot)


# --- Private ---

func _refresh_wallet() -> void:
	panda_data.money = PD.player.money
