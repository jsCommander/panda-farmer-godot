class_name BattleLoadingDialog extends BaseDialog

# --- @onready ---

@onready var progress_view: StartupProgressView = %ProgressView
@onready var level_title: LoadingTitle = %LevelTitle
@onready var back_button: Button = %BackButton

# --- State ---

var _level: CampaignLevelData
var _slots: Array[SkillSlotData]
var _loading_path: String

# --- Lifecycle ---

func _ready() -> void:
	progress_view.retry_requested.connect(_load_battle)
	back_button.pressed.connect(func() -> void: close_dialog({}))


func _exit_tree() -> void:
	if not _loading_path.is_empty():
		ResourceLoader.load_threaded_get(_loading_path)
		_loading_path = ""


func _unhandled_key_input(event: InputEvent) -> void:
	if back_button.visible:
		super._unhandled_key_input(event)
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()

# --- Public ---

func set_data(data: Dictionary) -> void:
	_level = data["level"]
	_slots = data["slots"]
	level_title.set_title(data["title"])
	get_viewport().gui_release_focus()
	_load_battle()

# --- Private ---

func _load_battle() -> void:
	back_button.hide()
	progress_view.present_progress(StartupProgress.new(&"battle", "Загружаем бой…", 0.0, 0.0, ""))
	# Let the loading screen draw before reading the arena scene.
	await get_tree().process_frame
	var scene: PackedScene
	if ResourceLoader.exists(Constants.BATTLE_SCENE):
		scene = load(Constants.BATTLE_SCENE) as PackedScene
	if scene != null:
		var content: BattleContent = await _load_content()
		if not is_inside_tree() or get_tree().paused:
			return
		if content != null:
			var equipped: Array[SkillData] = BattleVisuals.equipped_skills(_slots)
			var visuals: Array[Resource] = []
			if BattleVisuals.load_into(BattleVisuals.paths_for(content.waves, equipped), visuals):
				close_dialog({"scene": scene, "content": content, "visuals": visuals})
				return
	progress_view.show_failure("Не удалось загрузить бой.")
	back_button.show()
	back_button.grab_focus()


func _load_content() -> BattleContent:
	if _level.battle_override != null:
		return _level.battle_override
	var path: String = _level.battle_path
	assert(not path.is_empty(), "Level '%s' needs a battle resource." % _level.id)
	if not ResourceLoader.exists(path) or ResourceLoader.load_threaded_request(path) != OK:
		return null
	_loading_path = path
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var source: BattleContent = ResourceLoader.load_threaded_get(path) as BattleContent
	_loading_path = ""
	return _level.resolve_battle(source)
