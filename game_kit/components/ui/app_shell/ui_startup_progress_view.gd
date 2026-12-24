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

func use_compact_layout() -> void:
	progress_bar.custom_minimum_size.y = 54
	status.theme_type_variation = &"ProgressMetrics"


func finish_step(result: String = "Готово") -> void:
	progress_bar.indeterminate = false
	progress_bar.value = progress_bar.max_value
	amount.text = result


func show_action(message: String, action: String) -> void:
	show_failure(message)
	retry_button.text = action
	retry_button.grab_focus()


func dismiss_action() -> void:
	retry_button.hide()


func present_progress(sample: StartupProgress) -> void:
	retry_button.hide()
	status.text = sample.title
	progress_bar.indeterminate = sample.total == 0.0
	amount.text = sample.detail
	if sample.total > 0.0:
		progress_bar.max_value = sample.total
		progress_bar.value = sample.completed
		if amount.text.is_empty():
			amount.text = "%d%%" % roundi(100.0 * sample.completed / sample.total)


func show_failure(message: String) -> void:
	progress_bar.indeterminate = false
	progress_bar.value = 0.0
	status.text = message
	amount.text = ""
	retry_button.show()
