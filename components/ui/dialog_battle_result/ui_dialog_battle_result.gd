class_name BattleResultDialog extends BaseDialog

# --- Constants ---

const POP_DURATION: float = 0.28
const FILL_DURATION: float = 1.15
const REVEAL_DURATION: float = 0.55
const TROPHY_DIM: Color = Color(0.43, 0.42, 0.37)
const TROPHY_FLASH: Color = Color(1.85, 1.52, 0.75)

# --- @onready ---

@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var title_label: Label = %ResultTitle
@onready var layout: CenterContainer = %Layout
@onready var panel: Backplate = %Panel
@onready var achievement: LevelAchievement = %ResultAchievement
@onready var answer_stats: Label = %AnswerStats
@onready var accuracy_meter: Control = %AccuracyMeter
@onready var accuracy_bar: ProgressBar = %AccuracyBar
@onready var gold_marker: Control = %GoldMarker
@onready var gold_threshold: Label = %GoldThreshold
@onready var rewards_section: VBoxContainer = %Rewards
@onready var reward_card: PanelContainer = %RewardCard
@onready var reward: LevelReward = %Reward
@onready var level_gains: LevelGains = %LevelGains
@onready var continue_button: Button = %ContinueButton
@onready var retry_button: Button = %RetryButton
@onready var pause_button: Button = %PauseButton

# --- State ---

var _victory_sequence: Tween
var _last_tick: int = 0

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
	AM.stop_sfx_group(GameAudioManager.RESULT_SFX)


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
	var gold: bool = data["rating"] == Constants.LevelState.GOLD
	var animate: bool = won and data.get("animate_victory", true)
	var accuracy: float = data["accuracy"]
	answer_stats.text = data["stats"]
	accuracy_meter.visible = won
	accuracy_bar.value = 0.0 if animate else accuracy
	gold_marker.anchor_left = BattleBalance.GOLD_ACCURACY
	gold_marker.anchor_right = BattleBalance.GOLD_ACCURACY
	gold_threshold.text = "%s%%" % ProgressionUtils.percent(BattleBalance.GOLD_ACCURACY)
	achievement.value = Constants.LevelState.GOLD
	_set_trophy(gold and not animate)
	var content: BaseGameData = data["reward"]
	var reveal: bool = false
	reward.visible = content != null
	rewards_section.visible = reward.visible
	var gains: Dictionary[BaseGameData, Vector2i] = {}
	gains.assign(data.get("experience_gains", {}))
	level_gains.configure(gains, animate)
	retry_button.visible = data.get("can_retry", true)
	if content != null:
		var requirement: String = "Нужен кубок" if won else BattleText.reward_unlock_requirement()
		reward.configure(content, data["reward_unlocked"], requirement)
		reveal = animate and data["reward_new"]
		if reveal:
			reward.prepare_reveal()
	if animate:
		_play_victory(accuracy, gold, reveal)


# --- Private ---

func _play_victory(accuracy: float, gold: bool, reveal: bool) -> void:
	layout.scale = Vector2.ONE * 0.9
	layout.modulate.a = 0.0
	_victory_sequence = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_victory_sequence.tween_property(layout, "scale", Vector2.ONE, POP_DURATION).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_victory_sequence.parallel().tween_property(layout, "modulate:a", 1.0, POP_DURATION * 0.65)

	var first_stop: float = BattleBalance.GOLD_ACCURACY if gold else accuracy
	_victory_sequence.tween_method(_fill_accuracy, 0.0, first_stop, maxf(0.18, FILL_DURATION * first_stop))
	if gold:
		_victory_sequence.tween_callback(_celebrate_gold)
		if accuracy > first_stop:
			_victory_sequence.tween_property(accuracy_bar, "value", accuracy, FILL_DURATION * (accuracy - first_stop))
	else:
		_victory_sequence.tween_callback(_settle_accuracy)
	if reveal:
		_victory_sequence.tween_interval(0.22)
		_victory_sequence.tween_callback(_reveal_reward)
	if level_gains.visible:
		_victory_sequence.tween_callback(level_gains.animate_progress)


func _fill_accuracy(value: float) -> void:
	accuracy_bar.value = value
	var tick: int = floori(value * 10.0)
	if tick > _last_tick:
		_last_tick = tick
		AM.stop_sfx(Constants.Sfx.HOVER, GameAudioManager.RESULT_SFX)
		AM.play_sfx(Constants.Sfx.HOVER, 0.0, 0.75, lerpf(0.8, 1.7, value), GameAudioManager.RESULT_SFX)


func _set_trophy(gold: bool) -> void:
	achievement.modulate = Color.WHITE if gold else TROPHY_DIM
	achievement.accessibility_name = "Кубок получен" if gold else "Кубок не получен"


func _celebrate_gold() -> void:
	AM.stop_sfx(Constants.Sfx.HOVER, GameAudioManager.RESULT_SFX)
	AM.play_sfx(Constants.Sfx.COMPLETE, 0.0, 0.85, 1.0, GameAudioManager.RESULT_SFX)
	_set_trophy(true)
	var pulse: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	achievement.modulate = TROPHY_FLASH
	pulse.tween_property(achievement, "scale", Vector2.ONE * 1.22, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	pulse.tween_property(achievement, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pulse.parallel().tween_property(achievement, "modulate", Color.WHITE, 0.25)


func _settle_accuracy() -> void:
	AM.play_sfx(Constants.Sfx.MENU_CLOSE, 0.0, 0.55, 0.9, GameAudioManager.RESULT_SFX)


func _reveal_reward() -> void:
	AM.play_sfx(Constants.Sfx.REWARD, 0.0, 0.55, 1.0, GameAudioManager.RESULT_SFX)
	reward.reveal_artwork(REVEAL_DURATION)
