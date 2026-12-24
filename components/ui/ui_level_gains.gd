class_name LevelGains extends VBoxContainer

# --- Constants ---

const EXPERIENCE_ROW: PackedScene = preload("res://components/ui/ui_experience_gain.tscn")

# --- @onready ---

@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var entries: GridContainer = %Entries

# --- State ---

var _level_chime: Tween

# --- Handlers ---

func _on_level_reached() -> void:
	if _level_chime != null and _level_chime.is_running():
		return
	_level_chime = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	for pitch: float in [1.0, 1.25, 1.5]:
		_level_chime.tween_callback(AM.play_result_sfx.bind(Constants.Sfx.MENU_CLOSE, 0.48, pitch))
		_level_chime.tween_interval(0.10)

# --- Public ---

func configure(gains: Dictionary[BaseGameData, Vector2i], icons: Dictionary[BaseGameData, Texture2D], animate: bool) -> void:
	entries.columns = 2 if gains.size() <= 4 else 3
	for child: Node in entries.get_children():
		entries.remove_child(child)
		child.queue_free()
	for content: BaseGameData in gains:
		var row: ExperienceGain = EXPERIENCE_ROW.instantiate() as ExperienceGain
		entries.add_child(row)
		row.level_reached.connect(_on_level_reached)
		row.configure(content, icons[content], gains[content], animate)
	visible = not gains.is_empty()


func animate_progress() -> void:
	for row: ExperienceGain in entries.get_children():
		row.animate_progress()
