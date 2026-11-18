class_name BattleResultDialog extends BaseDialog

# --- @onready ---

@onready var title_label: Label = %ResultTitle
@onready var detail_label: Label = %ResultDetail
@onready var stars: StarRating = %ResultStars
@onready var stats_label: Label = %ResultStats
@onready var reward_label: Label = %RewardLabel
@onready var reward_row: HBoxContainer = %RewardRow
@onready var continue_button: Button = %ContinueButton
@onready var pause_button: Button = %PauseButton

# --- Lifecycle ---

func _ready() -> void:
	continue_button.pressed.connect(func() -> void: close_dialog({"map": true}))
	pause_button.pressed.connect(func() -> void: close_dialog({"pause": true}))
	continue_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		accept_event()
		close_dialog({"pause": true})

# --- Public ---

func set_data(data: Dictionary) -> void:
	title_label.text = data["title"]
	detail_label.text = data["detail"]
	stats_label.text = data["stats"]
	stars.value = data["stars"]
	reward_label.text = data["coins"]
	reward_row.tooltip_text = data["coin_details"]
