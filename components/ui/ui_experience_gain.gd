class_name ExperienceGain extends PanelContainer

# --- Signals ---

signal level_reached

# --- @onready ---

@onready var artwork: TextureRect = %Artwork
@onready var level_label: Label = %Level
@onready var progress: ProgressBar = %Progress
@onready var previous_progress: ProgressBar = %PreviousProgress

# --- State ---

var _experience: Vector2i
var _level_xp: int
var _level: int
var _skill: bool

# --- Lifecycle ---

func _ready() -> void:
	progress.value_changed.connect(_on_progress_changed)

# --- Handlers ---

func _on_progress_changed(value: float) -> void:
	level_label.text = ProgressionUtils.experience_label(_level, int(value), _level_xp, _skill)

# --- Public ---

func configure(content: BaseGameData, experience: Vector2i, animate: bool) -> void:
	var item: ItemData = content as ItemData
	var skill: SkillData = content as SkillData
	_skill = skill != null
	var icon: Texture2D = item.texture if item != null else skill.icon_texture
	var visible_bounds: Rect2i = icon.get_image().get_used_rect()
	var thumbnail: AtlasTexture = AtlasTexture.new()
	thumbnail.atlas = icon
	thumbnail.region = visible_bounds
	artwork.texture = thumbnail
	accessibility_name = ("Вещь: " + item.display_name) if item != null else ("Навык: " + skill.display_name)
	_experience = experience
	_level_xp = Constants.EQUIPMENT_LEVEL_XP if item != null else skill.experience_per_level()
	progress.max_value = _level_xp
	previous_progress.max_value = _level_xp
	var shown: int = _experience.x if animate else _experience.y
	_level = ProgressionUtils.level_from_experience(shown, _level_xp)
	var previous_level: int = ProgressionUtils.level_from_experience(_experience.x, _level_xp)
	previous_progress.value = _experience.x % _level_xp if previous_level == _level else 0
	progress.value = shown % _level_xp
	_on_progress_changed(progress.value)


func animate_progress() -> void:
	if _experience.x == _experience.y:
		return
	var fill: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var first_level: int = ProgressionUtils.level_from_experience(_experience.x, _level_xp)
	var final_level: int = ProgressionUtils.level_from_experience(_experience.y, _level_xp)
	for level: int in range(first_level, final_level):
		fill.tween_property(progress, "value", float(_level_xp), 0.48)
		fill.tween_callback(_advance_level.bind(level + 1))
		fill.tween_interval(0.35)
	if final_level == first_level or _experience.y % _level_xp != 0:
		fill.tween_property(progress, "value", float(_experience.y % _level_xp), 0.55)

# --- Private ---

func _advance_level(level: int) -> void:
	_level = level
	previous_progress.value = 0.0
	progress.value = 0.0
	level_label.pivot_offset = level_label.size * 0.5
	var pulse: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	pulse.tween_property(level_label, "scale", Vector2.ONE * 1.12, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pulse.parallel().tween_property(level_label, "modulate", Color(1.25, 1.15, 1.4), 0.12)
	pulse.tween_property(level_label, "scale", Vector2.ONE, 0.23)
	pulse.parallel().tween_property(level_label, "modulate", Color.WHITE, 0.23)
	level_reached.emit()
