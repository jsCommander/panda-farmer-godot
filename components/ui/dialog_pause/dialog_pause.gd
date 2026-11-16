extends BaseDialog

const MUSIC_ON: Texture2D = preload("res://assets/battle/icons/rough/music_on.png")
const MUSIC_OFF: Texture2D = preload("res://assets/battle/icons/rough/music_off.png")
const SOUND_ON: Texture2D = preload("res://assets/battle/icons/rough/sound_on.png")
const SOUND_OFF: Texture2D = preload("res://assets/battle/icons/rough/sound_off.png")

# Adapted from the pause menu shared by game-teamlead and ld60.
func _ready() -> void:
	%MusicSlider.set_value_no_signal(SD.music_volume)
	%SfxSlider.set_value_no_signal(SD.sfx_volume)
	%MusicSlider.value_changed.connect(AM.set_music_volume)
	%SfxSlider.value_changed.connect(AM.set_sfx_volume)
	%MusicSlider.value_changed.connect(_refresh_audio_icons)
	%SfxSlider.value_changed.connect(_refresh_audio_icons)
	_refresh_audio_icons()
	%ResumeButton.pressed.connect(func() -> void: close_dialog({"resume": true}))
	%RestartButton.pressed.connect(func() -> void: close_dialog({"restart": true}))
	%MapButton.pressed.connect(func() -> void: close_dialog({"map": true}))
	%ExitButton.pressed.connect(func() -> void: close_dialog({"exit": true}))
	%ResumeButton.grab_focus()


func _refresh_audio_icons(_value: float = 0.0) -> void:
	%MusicIcon.texture = MUSIC_OFF if is_zero_approx(%MusicSlider.value) else MUSIC_ON
	%SfxIcon.texture = SOUND_OFF if is_zero_approx(%SfxSlider.value) else SOUND_ON


func set_data(data: Dictionary) -> void:
	%RestartButton.visible = data.get("in_battle", true)
	%MapButton.visible = data.get("in_battle", true)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		accept_event()
		close_dialog({"resume": true})
