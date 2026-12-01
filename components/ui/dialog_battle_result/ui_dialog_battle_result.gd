class_name BattleResultDialog extends BaseDialog

# --- @onready ---

@onready var title_label: Label = %ResultTitle
@onready var panel: Backplate = %Panel
@onready var achievement: LevelAchievement = %ResultAchievement
@onready var answer_stats: Label = %AnswerStats
@onready var rewards_section: VBoxContainer = %Rewards
@onready var reward_card: PanelContainer = %RewardCard
@onready var reward: LevelReward = %Reward
@onready var continue_button: Button = %ContinueButton
@onready var retry_button: Button = %RetryButton
@onready var pause_button: Button = %PauseButton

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
	achievement.value = data["rating"]
	achievement.visible = achievement.value == Constants.LevelState.GOLD
	answer_stats.text = data["stats"]
	var content: BaseGameData = data["reward"]
	rewards_section.visible = content != null
	if content != null:
		var owned: bool = PD.campaign.owned_item_ids.has(content.id) if content is ItemData \
			else PD.campaign.owned_skill_ids.has(content.id)
		reward.configure(content, owned or data["reward_unlocked"], BattleText.reward_unlock_requirement())
