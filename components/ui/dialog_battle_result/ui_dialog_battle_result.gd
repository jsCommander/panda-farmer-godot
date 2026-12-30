class_name BattleResultDialog extends BaseDialog

# --- Constants ---

const POP_DURATION: float = 0.28
const Loot = preload("res://components/ui/ui_loot.gd")
const REVEAL_DURATION: float = 0.55

# --- @onready ---

@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var title_label: Label = %ResultTitle
@onready var layout: CenterContainer = %Layout
@onready var panel: Backplate = %Panel
@onready var answer_stats: Label = %AnswerStats
@onready var loot: Loot = %Loot
@onready var rewards_section: VBoxContainer = %Rewards
@onready var reward_card: PanelContainer = %RewardCard
@onready var reward: LevelReward = %Reward
@onready var level_gains: LevelGains = %LevelGains
@onready var continue_button: Button = %ContinueButton
@onready var retry_button: Button = %RetryButton
@onready var pause_button: Button = %PauseButton

# --- State ---

var _victory_sequence: Tween

# --- Lifecycle ---

func _ready() -> void:
	continue_button.pressed.connect(func() -> void: close_dialog({"map": true}))
	retry_button.pressed.connect(func() -> void: close_dialog({"retry": true}))
	pause_button.pressed.connect(func() -> void: close_dialog({"pause": true}))
	layout.resized.connect(_on_layout_resized)
	_on_layout_resized()
	continue_button.grab_focus()


func _exit_tree() -> void:
	if _victory_sequence == null:
		return
	_victory_sequence.kill()
	AM.stop_result_sfx()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		accept_event()
		close_dialog({"pause": true})

# --- Handlers ---

func _on_layout_resized() -> void:
	layout.pivot_offset = layout.size * 0.5

# --- Public ---

func set_data(data: Dictionary) -> void:
	title_label.text = data["title"]
	var won: bool = data["won"]
	continue_button.theme_type_variation = &"PrimaryAction" if won else &"SecondaryAction"
	var animate: bool = won and data.get("animate_victory", true)
	answer_stats.visible = not won
	if not won:
		answer_stats.text = data["stats"]
	loot.configure(data.get("region", 0), data.get("ore", 0), data.get("essence", 0), data.get("coins", 0),
		false, data.get("key", false), data.get("wood", 0))
	var content: BaseGameData = data["reward"]
	var reveal: bool = false
	reward.visible = content != null
	rewards_section.visible = reward.visible
	var gains: Dictionary[BaseGameData, Vector2i] = {}
	gains.assign(data.get("experience_gains", {}))
	level_gains.configure(gains, animate)
	retry_button.visible = not won
	if content != null:
		reward.configure(content, data["reward_unlocked"])
		reveal = animate and data["reward_new"]
		if reveal:
			reward.prepare_reveal()
	if animate:
		_play_victory(reveal)


# --- Private ---

func _play_victory(reveal: bool) -> void:
	layout.scale = Vector2.ONE * 0.9
	layout.modulate.a = 0.0
	_victory_sequence = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_victory_sequence.tween_property(layout, "scale", Vector2.ONE, POP_DURATION).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_victory_sequence.parallel().tween_property(layout, "modulate:a", 1.0, POP_DURATION * 0.65)

	AM.play_result_sfx(Constants.Sfx.COMPLETE, 0.85)
	if reveal:
		_victory_sequence.tween_interval(0.22)
		_victory_sequence.tween_callback(_reveal_reward)
	if level_gains.visible:
		_victory_sequence.tween_callback(level_gains.animate_progress)


func _reveal_reward() -> void:
	AM.play_result_sfx(Constants.Sfx.REWARD, 0.55)
	reward.reveal_artwork(REVEAL_DURATION)
