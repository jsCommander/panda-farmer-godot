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
	var prepared: BattleLevelInit = _prepare_battle(data as CampaignLevelData)
	_start(Step.BATTLE, "Читаем данные боя…", _read_battle.bind(prepared))


static func direct_map(data: MapData) -> MapLevelInit:
	var prepared: MapLevelInit = MapLevelInit.new()
	prepared.scene = load(data.scene_path) as PackedScene
	prepared.music = load(data.music_path) as AudioStream
	return prepared


static func direct_battle(level: CampaignLevelData) -> BattleLevelInit:
	var prepared: BattleLevelInit = _prepare_battle(level)
	prepared.content = level.load_battle()
	assert(prepared.content != null, "Level '%s' needs loadable battle content." % level.id)
	var dependencies: BattleDependencies = BattleDependencies.new(prepared)
	var loaded: Array[Resource] = []
	for path: String in dependencies.paths:
		var resource: Resource = load(path)
		assert(resource != null, "Could not load battle dependency: " + path)
		loaded.append(resource)
	dependencies.bind_resources(prepared, loaded)
	return prepared

# --- Private ---

static func _prepare_battle(level: CampaignLevelData) -> BattleLevelInit:
	assert(level != null, "Assign campaign level data before preparing the battle.")
	var profile: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
	var prepared: BattleLevelInit = BattleLevelInit.new()
	prepared.level = level
	prepared.player_stats = profile.effective_stats
	prepared.skill_slots = profile.player.skill_slots.duplicate()
	prepared.reward = level.reward
	var registry: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
	for id: String in profile.campaign.owned_item_ids:
		var item: ItemData = registry.item_by_id(id)
		if item.earns_experience or profile.player.is_item_equipped(id):
			prepared.items[id] = ItemData.Prepared.new(item)
	return prepared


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
	var prepared: MapLevelInit = MapLevelInit.new()
	prepared.scene = resources[-2] as PackedScene
	prepared.music = resources[-1] as AudioStream
	return Result.new(OK, prepared)


func _read_battle(prepared: BattleLevelInit) -> Result:
	prepared.content = await _read_battle_content(prepared.level)
	if prepared.content == null or not is_inside_tree():
		return Result.new(ERR_CANT_OPEN)
	var dependencies: BattleDependencies = BattleDependencies.new(prepared)
	var report: Callable = _report_battle_progress.bind(dependencies.skills_start)
	report.call(0, dependencies.paths.size())
	var assets: Array[Resource] = await _reader.load_paths(dependencies.paths, "BattleAssets/%s" % prepared.level.id, report)
	if assets.is_empty():
		return Result.new(ERR_CANT_OPEN)
	dependencies.bind_resources(prepared, assets)
	return Result.new(OK, prepared)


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
	var level_init: LevelInit

	# --- Lifecycle ---

	func _init(load_error: Error, prepared: LevelInit = null) -> void:
		error = load_error
		level_init = prepared
