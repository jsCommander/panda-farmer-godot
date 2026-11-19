class_name BattleResultDialog extends BaseDialog

# --- Constants ---

const REWARD: PackedScene = preload("res://components/ui/dialog_battle_result/battle_result_row.tscn")

# --- @onready ---

@onready var title_label: Label = %ResultTitle
@onready var stars: StarRating = %ResultStars
@onready var reward_label: Label = %RewardLabel
@onready var reward_row: HBoxContainer = %RewardRow
@onready var rewards: VBoxContainer = %Rewards
@onready var continue_button: Button = %ContinueButton
@onready var retry_button: Button = %RetryButton
@onready var pause_button: Button = %PauseButton

# --- State ---

var reward_rows: Array[BattleResultRow] = []

# --- Lifecycle ---

func _ready() -> void:
	continue_button.pressed.connect(func() -> void: close_dialog({"map": true}))
	retry_button.pressed.connect(func() -> void: close_dialog({"retry": true}))
	pause_button.pressed.connect(func() -> void: close_dialog({"pause": true}))
	continue_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		accept_event()
		close_dialog({"pause": true})

# --- Public ---

func set_data(data: Dictionary) -> void:
	title_label.text = data["title"]
	stars.value = data["stars"]
	reward_label.text = str(data["coins"]).trim_prefix("+")
	for row: BattleResultRow in reward_rows:
		rewards.remove_child(row)
		row.queue_free()
	reward_rows.clear()
	for tier: BattleResultTier in data["tiers"]:
		for reward: ContentRewardData in tier.rewards:
			var row: BattleResultRow = REWARD.instantiate()
			rewards.add_child(row)
			row.configure(tier, reward)
			reward_rows.append(row)
