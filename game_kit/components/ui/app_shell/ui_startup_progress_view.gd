class_name StartupProgressView extends VBoxContainer

# --- Signals ---

signal retry_requested

# --- @onready ---

@onready var progress_bar: ProgressBar = %Progress
@onready var status: Label = %Status
@onready var amount: Label = %Amount
@onready var retry_button: Button = %RetryButton

# --- Lifecycle ---

func _ready() -> void:
	retry_button.pressed.connect(_on_retry_pressed)

# --- Handlers ---

func _on_retry_pressed() -> void:
	retry_requested.emit()

# --- Public ---

func show_action(message: String, action: String) -> void:
	show_failure(message)
	retry_button.text = action
	retry_button.grab_focus()


func present_progress(sample: StartupProgress) -> void:
	retry_button.hide()
	status.text = sample.title
	progress_bar.ratio = sample.completed / sample.total if sample.total > 0.0 else 0.0
	amount.text = sample.detail
	if sample.total > 0.0 and amount.text.is_empty():
		amount.text = "%d%%" % floori(100.0 * progress_bar.ratio)


func show_failure(message: String) -> void:
	progress_bar.value = 0.0
	status.text = message
	amount.text = ""
	retry_button.show()
