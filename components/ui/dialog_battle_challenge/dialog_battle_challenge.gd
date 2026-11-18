class_name BattleChallengeDialog extends BaseDialog

# --- @onready ---

@onready var accept_button: Button = %Accept
@onready var decline_button: Button = %Decline
@onready var attack_value: Label = %AttackValue
@onready var defense_value: Label = %DefenseValue
@onready var stars_value: Label = %StarsValue
@onready var pause_button: Button = %PauseButton

# --- Lifecycle ---

func _ready() -> void:
	accept_button.pressed.connect(func() -> void: close_dialog({"accepted": true}))
	decline_button.pressed.connect(func() -> void: close_dialog({"accepted": false}))
	pause_button.pressed.connect(func() -> void: close_dialog({"pause": true}))
	decline_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		accept_event()
		close_dialog({"pause": true})

# --- Public ---

func set_data(data: Dictionary) -> void:
	attack_value.text = data["attack"]
	defense_value.text = data["shield"]
	stars_value.text = data["stars"]
