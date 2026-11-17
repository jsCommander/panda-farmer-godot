class_name MapUI extends LevelUI


func _ready() -> void:
	super._ready()
	SB.save_failed.connect(_on_save_failed)
	%SaveErrorPlate.hide()


func contains_pointer(point: Vector2) -> bool:
	if super.contains_pointer(point):
		return true
	return _contains_pointer(%SaveErrorPlate, point)


func _on_save_failed(reason: String) -> void:
	%SaveError.text = "Не удалось сохранить прогресс"
	%SaveError.tooltip_text = reason
	%SaveErrorPlate.show()
