class_name PauseDialog extends BaseDialog

# --- Constants ---

const MUSIC_ON: Texture2D = preload("res://assets/images/icons/rough/music_on.png")
const MUSIC_OFF: Texture2D = preload("res://assets/images/icons/rough/music_off.png")
const SOUND_ON: Texture2D = preload("res://assets/images/icons/rough/sound_on.png")
const SOUND_OFF: Texture2D = preload("res://assets/images/icons/rough/sound_off.png")

# --- @onready ---

@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var music_slider: HSlider = %MusicSlider
@onready var sfx_slider: HSlider = %SfxSlider
@onready var voice_slider: HSlider = %VoiceSlider
@onready var music_icon: TextureRect = %MusicIcon
@onready var sfx_icon: TextureRect = %SfxIcon
@onready var voice_icon: TextureRect = %VoiceIcon
@onready var resume_button: Button = %ResumeButton
@onready var restart_button: Button = %RestartButton
@onready var map_button: Button = %MapButton
@onready var language_button: Button = %LanguageButton
@onready var saves_button: Button = %SavesButton
@onready var logs_button: Button = %LogsButton
@onready var exit_button: Button = %ExitButton
@onready var title: Label = %Title

# --- Lifecycle ---

# Adapted from the pause menu shared by game-teamlead and ld60.
func _ready() -> void:
	music_slider.set_value_no_signal(SD.music_volume)
	sfx_slider.set_value_no_signal(SD.sfx_volume)
	voice_slider.set_value_no_signal(SD.voice_volume)
	music_slider.value_changed.connect(AM.set_music_volume)
	sfx_slider.value_changed.connect(AM.set_sfx_volume)
	voice_slider.value_changed.connect(AM.set_voice_volume)
	music_slider.value_changed.connect(_on_volume_changed)
	sfx_slider.value_changed.connect(_on_volume_changed)
	voice_slider.value_changed.connect(_on_volume_changed)
	_refresh_audio_icons()
	resume_button.pressed.connect(func() -> void: close_dialog({"resume": true}))
	restart_button.pressed.connect(func() -> void: close_dialog({"restart": true}))
	map_button.pressed.connect(func() -> void: close_dialog({"map": true}))
	language_button.pressed.connect(func() -> void: close_dialog({"learning_language": true}))
	saves_button.pressed.connect(func() -> void: close_dialog({"saves": true}))
	logs_button.pressed.connect(func() -> void: close_dialog({"logs": true}))
	exit_button.pressed.connect(func() -> void: close_dialog({"exit": true}))
	resume_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		accept_event()
		close_dialog({"resume": true})


# --- Handlers ---

func _on_volume_changed(_value: float) -> void:
	_refresh_audio_icons()

# --- Public ---

func set_data(data: Dictionary) -> void:
	restart_button.visible = data.get("in_battle", true) and data.get("can_restart", true)
	map_button.visible = data.get("in_battle", true)
	language_button.visible = not data.get("in_battle", true)
	saves_button.visible = not data.get("in_battle", true)
	logs_button.visible = not data.get("in_battle", true)
	title.text = "Пауза" if data.get("in_battle", true) else "Настройки"


# --- Private ---

func _refresh_audio_icons(_value: float = 0.0) -> void:
	music_icon.texture = MUSIC_OFF if is_zero_approx(music_slider.value) else MUSIC_ON
	sfx_icon.texture = SOUND_OFF if is_zero_approx(sfx_slider.value) else SOUND_ON
	voice_icon.texture = SOUND_OFF if is_zero_approx(voice_slider.value) else SOUND_ON
