extends BaseDialog

# Adapted from the pause menu shared by game-teamlead and ld60.
func _ready() -> void:
	%MusicSlider.set_value_no_signal(SD.music_volume)
	%SfxSlider.set_value_no_signal(SD.sfx_volume)
	%MusicSlider.value_changed.connect(AM.set_music_volume)
	%SfxSlider.value_changed.connect(AM.set_sfx_volume)
	%ResumeButton.pressed.connect(func() -> void: close_dialog({"resume": true}))
	%RestartButton.pressed.connect(func() -> void: close_dialog({"restart": true}))
	%MapButton.pressed.connect(func() -> void: close_dialog({"map": true}))
	%ExitButton.pressed.connect(func() -> void: close_dialog({"exit": true}))
	%ResumeButton.grab_focus()


func set_data(data: Dictionary) -> void:
	%RestartButton.visible = data.get("in_battle", true)
	%MapButton.visible = data.get("in_battle", true)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		accept_event()
		close_dialog({"resume": true})
