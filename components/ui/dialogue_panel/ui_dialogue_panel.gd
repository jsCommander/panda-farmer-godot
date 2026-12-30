class_name DialoguePanel extends BaseDialog

# --- Constants ---

const PortraitEntry = preload("res://components/ui/dialogue_panel/ui_portrait_entry.gd")
const CHARACTERS_PER_SECOND: float = 42.0
const SOUND_INTERVAL: float = 0.095
const PORTRAIT_INSET: float = 430.0
const TEXT_MARGIN: float = 138.0
# Кадры морд на эскизах 120 × 120 для второй и третьей форм.
const FACES: Dictionary[String, Rect2] = {
	"abyss/phase_2": Rect2(26, 53, 49, 51), "abyss/phase_3": Rect2(16, 29, 57, 73),
	"computer/phase_2": Rect2(37, 7, 42, 57), "computer/phase_3": Rect2(36, 4, 43, 58),
	"demon_zoo/phase_2": Rect2(32, 12, 56, 88), "demon_zoo/phase_3": Rect2(30, 0, 59, 93),
	"dinosaurs/phase_2": Rect2(33, 2, 41, 47), "dinosaurs/phase_3": Rect2(40, 2, 39, 43),
	"district/phase_2": Rect2(37, 4, 47, 49), "district/phase_3": Rect2(37, 1, 47, 48),
	"dunes/phase_2": Rect2(42, 59, 31, 39), "dunes/phase_3": Rect2(37, 39, 45, 50),
	"forest/phase_2": Rect2(41, 39, 31, 40), "forest/phase_3": Rect2(37, 29, 35, 46),
	"forge/phase_2": Rect2(41, 24, 39, 48), "forge/phase_3": Rect2(43, 13, 37, 47),
	"ice/phase_2": Rect2(40, 9, 41, 54), "ice/phase_3": Rect2(41, 2, 40, 50),
	"lab/phase_2": Rect2(29, 55, 37, 45), "lab/phase_3": Rect2(23, 45, 43, 50),
	"lava/phase_2": Rect2(42, 25, 38, 46), "lava/phase_3": Rect2(33, 3, 54, 59),
	"necropolis/phase_2": Rect2(46, 16, 38, 53), "necropolis/phase_3": Rect2(43, 3, 41, 61),
	"ocean/phase_2": Rect2(38, 15, 49, 59), "ocean/phase_3": Rect2(37, 18, 50, 59),
	"robots/phase_2": Rect2(44, 24, 31, 39), "robots/phase_3": Rect2(42, 24, 32, 35),
	"space/phase_2": Rect2(43, 15, 36, 49), "space/phase_3": Rect2(40, 3, 41, 55),
}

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
@onready var dialogue: Panel = %Dialogue
@onready var bubble: TextureRect = %Bubble
@onready var words: RichTextLabel = %Words
@onready var message: RichTextLabel = %Message
@onready var medallion: PortraitEntry = %Medallion
@onready var panda_face: PortraitEntry = %PandaFace

# --- State ---

var _lines: Array[Line] = []
var _index: int
var _elapsed: float
var _next_sound: float
var _guide_head: Vector2
var _panda_head: Vector2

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
	if data.has("guide_head"):
		_guide_head = data.guide_head
		_panda_head = data.panda_head
		dialogue.hide()
		bubble.show()
		message = words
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
	if bubble.visible:
		var panda: bool = line.portrait_texture == null
		var head: Vector2 = _panda_head if panda else _guide_head
		var line_width: float = message.get_theme_font("normal_font").get_string_size(
			line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, message.get_theme_font_size("normal_font")).x
		bubble.size.x = clampf(line_width + 160.0, 680.0, 1100.0)
		bubble.size.y = message.get_content_height() + 120.0
		bubble.flip_h = head.x > get_viewport_rect().size.x * 0.5
		var tail: Vector2 = Vector2(bubble.size.x * (0.8 if bubble.flip_h else 0.2), bubble.size.y)
		bubble.position = (head - tail).clamp(Vector2.ONE * 16.0, get_viewport_rect().size - bubble.size - Vector2.ONE * 16.0)
		message.accessibility_name = line.speaker
	else:
		var panda: bool = line.portrait_texture == null
		panda_face.visible = panda
		medallion.visible = not panda
		if not panda:
			medallion.set_face(_face(line.portrait_texture))
		message.offset_left = PORTRAIT_INSET if panda else TEXT_MARGIN
		heading.position.x = message.offset_left
		message.offset_right = -TEXT_MARGIN if panda else -PORTRAIT_INSET
	_elapsed = 0.0
	_next_sound = 0.0
	set_process(true)


func _face(art: Texture2D) -> AtlasTexture:
	var face: AtlasTexture = AtlasTexture.new()
	face.atlas = art
	var key: String = art.resource_path.trim_prefix("res://assets/images/bosses/").get_basename()
	var frame: Rect2 = Rect2(39, 0, 56, 72) if key.begins_with("time_library/portrait") else FACES[key]
	var scale_factor: Vector2 = art.get_size() / 120.0
	var pixels: Vector2 = frame.size * scale_factor
	# Оставляем место вокруг глаз и подбородка у круглого края.
	var size: Vector2 = Vector2.ONE * minf(maxf(pixels.x, pixels.y) * 1.2, minf(art.get_width(), art.get_height()))
	var origin: Vector2 = frame.get_center() * scale_factor - size * 0.5
	face.region = Rect2(origin.clamp(Vector2.ZERO, art.get_size() - size), size)
	return face


func _reveal_line() -> void:
	set_process(false)
	message.visible_characters = -1
