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

func load_level(data: BaseGameData) -> void:
	if data is MapData:
		_start(Step.MAP, MAP_LOADING_TITLE, _read_map.bind(data))
		return
	assert(data is CampaignLevelData, "Pass a map or campaign lesson to the scene loader.")
	var profile: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
	var slots: Array[SkillSlotData] = profile.player.skill_slots.duplicate()
	_start(Step.BATTLE, "Читаем данные боя…", _read_battle.bind(data, profile.effective_stats, slots))


static func direct_map(data: MapData) -> MapEntry:
	return MapEntry.new(load(data.scene_path) as PackedScene, load(data.music_path) as AudioStream)


static func direct_battle(level: CampaignLevelData, stats: CharacterData, slots: Array[SkillSlotData]) -> BattleEntry:
	var content: BattleContent = level.load_battle()
	assert(content != null, "Level '%s' needs loadable battle content." % level.id)
	var skills: Array[SkillData] = BattleVisuals.equipped_skills(slots)
	var visuals: Array[Resource] = BattleVisuals.load_all(BattleVisuals.paths_for(content.waves, skills))
	return BattleEntry.new(load(Constants.BATTLE_SCENE) as PackedScene, load(level.battle_music_path) as AudioStream,
		level, stats, slots.duplicate(), content, visuals)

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


func _read_map(data: MapData) -> Result:
	var paths: Array[String] = []
	for dependency: String in ResourceLoader.get_dependencies(data.scene_path):
		var path: String = dependency.get_slice("::", 0)
		if path.begins_with("uid://") and not ResourceLoader.exists(path):
			path = dependency.get_slice("::", 2)
		paths.append(path)
	paths.append(data.scene_path)
	paths.append(data.music_path)
	var report: Callable = _report_progress.bind(MAP_LOADING_TITLE)
	report.call(0, paths.size())
	var resources: Array[Resource] = await _reader.load_paths(paths, "Map", report)
	if resources.is_empty():
		return Result.new(ERR_CANT_OPEN)
	return Result.new(OK, MapEntry.new(resources[-2] as PackedScene, resources[-1] as AudioStream))


func _read_battle(level: CampaignLevelData, stats: CharacterData, slots: Array[SkillSlotData]) -> Result:
	var content: BattleContent = await _read_battle_content(level)
	if content == null or not is_inside_tree():
		return Result.new(ERR_CANT_OPEN)
	var groups: BattleVisuals.PathGroups = BattleVisuals.grouped_paths_for(content.waves,
		BattleVisuals.equipped_skills(slots))
	var paths: Array[String] = [Constants.BATTLE_SCENE]
	paths.append_array(groups.enemies)
	var skills_start: int = paths.size()
	paths.append_array(groups.player_skills)
	paths.append(level.battle_music_path)
	var report: Callable = _report_battle_progress.bind(skills_start)
	report.call(0, paths.size())
	var assets: Array[Resource] = await _reader.load_paths(paths, "BattleAssets/%s" % level.id, report)
	if assets.is_empty():
		return Result.new(ERR_CANT_OPEN)
	var scene: PackedScene = assets.pop_front() as PackedScene
	var music: AudioStream = assets.pop_back() as AudioStream
	return Result.new(OK, BattleEntry.new(scene, music, level, stats, slots, content, assets))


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
	elif completed == total - 1:
		title = "Загружаем музыку…"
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
	var entry: LevelEntry

	# --- Lifecycle ---

	func _init(load_error: Error, loaded_entry: LevelEntry = null) -> void:
		error = load_error
		entry = loaded_entry
