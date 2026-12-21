class_name DialoguePanel extends BaseDialog

# --- Constants ---

const CHARACTERS_PER_SECOND: float = 42.0
const SOUND_INTERVAL: float = 0.095
const TEXT_MARGIN: float = 60.0
const PORTRAIT_INSET: float = 430.0

class Line:
	var speaker: String
	var text: String
	var portrait_texture: Texture2D

	func _init(speaker_name: String, message_text: String, image: Texture2D = null) -> void:
		speaker = speaker_name
		text = message_text
		portrait_texture = image

# --- @onready ---

@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var heading: Label = %Heading
@onready var message: RichTextLabel = %Message
@onready var medallion: Panel = %Medallion
@onready var portrait: TextureRect = %Portrait

# --- State ---

var _lines: Array[Line] = []
var _index: int
var _elapsed: float
var _next_sound: float

# --- Lifecycle ---

func _ready() -> void:
	set_process(false)


func _process(delta: float) -> void:
	_elapsed += delta / Engine.time_scale
	var count: int = mini(int(_elapsed * CHARACTERS_PER_SECOND), message.get_total_character_count())
	if count > message.visible_characters and _elapsed >= _next_sound:
		AM.play_ui_sfx(Constants.Sfx.HOVER)
		_next_sound = _elapsed + SOUND_INTERVAL
	message.visible_characters = count
	if count == message.get_total_character_count():
		_reveal_line()


func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var tap: bool = event is InputEventScreenTouch and event.pressed
	var click: bool = event is InputEventMouseButton and event.pressed \
		and event.button_index == MOUSE_BUTTON_LEFT
	if tap or click or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_advance()


# --- Public ---

func set_data(data: Dictionary) -> void:
	_lines.assign(data["lines"])
	assert(not _lines.is_empty(), "DialoguePanel requires at least one dialogue line.")
	_index = 0
	_show_line()


# --- Private ---

func _advance() -> void:
	if is_processing():
		_reveal_line()
	elif _index + 1 < _lines.size():
		_index += 1
		_show_line()
	else:
		close_dialog({})


func _show_line() -> void:
	var line: Line = _lines[_index]
	heading.text = line.speaker
	message.text = line.text
	message.visible_characters = 0
	portrait.texture = line.portrait_texture
	medallion.visible = line.portrait_texture != null
	message.offset_right = -PORTRAIT_INSET if medallion.visible else -TEXT_MARGIN
	_elapsed = 0.0
	_next_sound = 0.0
	set_process(true)


func _reveal_line() -> void:
	set_process(false)
	message.visible_characters = -1
