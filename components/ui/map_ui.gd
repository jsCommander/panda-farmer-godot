class_name MapUI extends LevelUI

# --- @onready ---

@onready var save_error_plate: Backplate = %SaveErrorPlate
@onready var save_error: Label = %SaveError

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	SB.save_failed.connect(_on_save_failed)
	save_error_plate.hide()


# --- Handlers ---

func _on_save_failed(reason: String) -> void:
	save_error.text = "Не удалось сохранить прогресс"
	save_error.tooltip_text = reason
	save_error_plate.show()

# --- Public ---

func contains_pointer(point: Vector2) -> bool:
	if super.contains_pointer(point):
		return true
	return _contains_pointer(save_error_plate, point)
