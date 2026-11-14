class_name BaseDialog extends Control

# Adapted from game-teamlead/game_kit/components/dialog_manager/base_dialog.gd.
signal finished(data: Dictionary)


func set_data(_data: Dictionary) -> void:
	pass


func close_dialog(data: Dictionary) -> void:
	finished.emit(data)
