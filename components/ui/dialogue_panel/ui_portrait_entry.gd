extends TextureRect

# --- Exports ---

@export var from_left: bool = false
@export var face: Texture2D
@export var fill_frame: bool = false

# --- @onready ---

@onready var portrait: TextureRect = %Portrait

# --- State ---

var _entry: Tween

# --- Lifecycle ---

func _ready() -> void:
	portrait.texture = face
	# У отдельных голов оставляем зазор до обода. Кадры из атласа заполняют маску.
	portrait.scale = Vector2.ONE * (1.06 if fill_frame else 0.94)
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()

# --- Handlers ---

func _on_visibility_changed() -> void:
	if _entry:
		_entry.kill()
	if not is_visible_in_tree():
		return
	portrait.pivot_offset = portrait.size * 0.5
	var direction: float = -1.0 if from_left else 1.0
	var start: Vector2 = portrait.size * Vector2(direction * 0.38, 1.0)
	var end: Vector2 = portrait.size * Vector2(-direction * 0.025, 0.015)
	_entry = create_tween().set_ignore_time_scale(true).set_parallel()
	_entry.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_entry.tween_property(portrait, "position", end, 0.35).from(start)
	_entry.tween_property(portrait, "rotation", 0.0, 0.35).from(direction * PI * 0.5)

# --- Public ---

func set_face(image: Texture2D) -> void:
	portrait.texture = image
