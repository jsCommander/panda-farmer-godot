class_name GameSceneLoader extends Node

# --- Enums ---

enum Step { MAP, BATTLE }

# --- Constants ---

const MAP_LOADING_TITLE: String = "Загружаем карту…"

# --- Signals ---

signal progress(sample: StartupProgress)
signal finished(result: Result)

# --- State ---

var _reader: ResourceBatchLoader
var _loading: bool = false
var _step: Step

# --- Lifecycle ---

func _ready() -> void:
	_reader = ResourceBatchLoader.new()
	add_child(_reader)

# --- Public ---

func load_map() -> void:
	_start(Step.MAP, MAP_LOADING_TITLE, _read_map)


func load_battle(level: CampaignLevelData, slots: Array[SkillSlotData]) -> void:
	_start(Step.BATTLE, "Читаем данные боя…", _read_battle.bind(level, slots))

# --- Private ---

func _start(step: Step, title: String, read: Callable) -> void:
	assert(is_inside_tree() and not _loading, "Add the scene loader to the tree and run one load at a time.")
	_loading = true
	_step = step
	_report_progress(0, 0, title)
	_run.call_deferred(read)


func _run(read: Callable) -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var result: Result = await read.call()
	if not is_inside_tree():
		return
	# Let the last progress sample draw before the caller can replace the scene.
	if result.error == OK:
		await get_tree().process_frame
	if is_inside_tree():
		_loading = false
		finished.emit(result)


func _read_map() -> Result:
	var paths: Array[String] = []
	for dependency: String in ResourceLoader.get_dependencies(Constants.MAP_SCENE):
		var path: String = dependency.get_slice("::", 0)
		if path.begins_with("uid://") and not ResourceLoader.exists(path):
			path = dependency.get_slice("::", 2)
		paths.append(path)
	paths.append(Constants.MAP_SCENE)
	var report: Callable = _report_progress.bind(MAP_LOADING_TITLE)
	report.call(0, paths.size())
	var resources: Array[Resource] = await _reader.load_paths(paths, "Map", report)
	if resources.is_empty():
		return Result.new(ERR_CANT_OPEN)
	var scene: PackedScene = resources.back() as PackedScene
	assert(scene != null, "The map path must point to a PackedScene.")
	return Result.new(OK, scene)


func _read_battle(level: CampaignLevelData, slots: Array[SkillSlotData]) -> Result:
	var content: BattleContent = await _read_battle_content(level)
	if content == null or not is_inside_tree():
		return Result.new(ERR_CANT_OPEN)
	var groups: BattleVisuals.PathGroups = BattleVisuals.grouped_paths_for(content.waves,
		BattleVisuals.equipped_skills(slots))
	var paths: Array[String] = [Constants.BATTLE_SCENE]
	paths.append_array(groups.enemies)
	var skills_start: int = paths.size()
	paths.append_array(groups.player_skills)
	var report: Callable = _report_battle_progress.bind(skills_start)
	report.call(0, paths.size())
	var visuals: Array[Resource] = await _reader.load_paths(paths, "BattleVisuals/%s" % level.id, report)
	if visuals.is_empty():
		return Result.new(ERR_CANT_OPEN)
	var scene: PackedScene = visuals.pop_front() as PackedScene
	assert(scene != null, "The arena path must point to a PackedScene.")
	return Result.new(OK, scene, content, visuals)


func _read_battle_content(level: CampaignLevelData) -> BattleContent:
	if level.battle_override != null:
		return level.battle_override
	var resources: Array[Resource] = await _reader.load_paths(level.battle_source_paths(), "BattleData/%s" % level.id)
	if resources.is_empty():
		return null
	var source: BattleContent = resources[0] as BattleContent
	var background_source: BattleContent = resources[1] as BattleContent if resources.size() == 2 else null
	return level.resolve_battle(source, background_source)


func _report_battle_progress(completed: int, total: int, skills_start: int) -> void:
	var title: String
	if completed == total:
		title = "Открываем бой…"
	elif completed == 0:
		title = "Готовим арену…"
	elif completed < skills_start:
		title = "Загружаем графику врагов…"
	else:
		title = "Готовим навыки панды…"
	_report_progress(completed, total, title)


func _report_progress(completed: int, total: int, title: String) -> void:
	var step_id: StringName = StringName(String(Step.find_key(_step)).to_lower())
	progress.emit(StartupProgress.new(step_id, title, completed, total, ""))


class Result extends RefCounted:
	# --- State ---

	var error: Error
	var scene: PackedScene
	var battle_content: BattleContent
	var visuals: Array[Resource]

	# --- Lifecycle ---

	func _init(load_error: Error, loaded_scene: PackedScene = null,
			content: BattleContent = null, loaded_visuals: Array[Resource] = []) -> void:
		error = load_error
		scene = loaded_scene
		battle_content = content
		visuals = loaded_visuals
