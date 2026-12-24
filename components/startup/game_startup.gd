extends RefCounted

# --- Constants ---

const CATALOG_PATH: String = "res://game_data/catalog/main_catalog.tres"

# --- State ---

var _shell: BaseAppShell
var _player_template: PlayerData
var _map_level_init: MapLevelInit

# --- Handlers ---

func _on_map_progress(sample: StartupProgress) -> void:
	_shell.report_progress(sample.completed, sample.total, sample.detail)

# --- Public ---

func start_direct() -> void:
	_register_services()
	var registry: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
	var profile: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
	registry.initialize(load(CATALOG_PATH) as GameContentCatalog)
	profile.initialize()


func startup_steps(shell: BaseAppShell) -> Array[StartupStep]:
	_shell = shell
	_register_services()
	return [
		StartupStep.new(&"game_data", "Читаем данные игры…", _load_game_data),
		StartupStep.new(&"profile", "Восстанавливаем прогресс…", _restore_profile),
		StartupStep.new(&"resources", GameSceneLoader.MAP_LOADING_TITLE, _load_map),
		StartupStep.new(&"map", "Открываем карту…", _open_map),
	]

# --- Private ---

static func _register_services() -> void:
	var services: Dictionary[StringName, Node] = {
		Constants.SERVICE_SIGNAL_BUS: GameSignalBus.new(),
		Constants.SERVICE_DATA_REGISTRY: GameDataRegistry.new(),
		Constants.SERVICE_SAVE_DATA: GameSaveData.new(),
		Constants.SERVICE_PLAYER_STATE: GamePlayerState.new(),
		Constants.SERVICE_AUDIO: GameAudioManager.new(),
	}
	for id: StringName in services:
		var service: Node = services[id]
		service.name = id
		Services.register(id, service)
	# All references must resolve before the first service enters the tree.
	for service: Node in services.values():
		Services.add_child(service)


func _load_game_data() -> Error:
	var loader: ResourceBatchLoader = ResourceBatchLoader.new()
	_shell.add_child(loader)
	var paths: Array[String] = [
		CATALOG_PATH, GamePlayerState.PLAYER_TEMPLATE_PATH,
	]
	var resources: Array[Resource] = await loader.load_paths(paths, "Startup/GameData", _shell.report_progress)
	loader.queue_free()
	if resources.is_empty():
		return ERR_CANT_OPEN
	var catalog: GameContentCatalog = resources[0] as GameContentCatalog
	_player_template = resources[1] as PlayerData
	var registry: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
	registry.initialize(catalog)
	return OK


func _load_map() -> Error:
	var loader: GameSceneLoader = GameSceneLoader.new()
	_shell.add_child(loader)
	loader.progress.connect(_on_map_progress)
	loader.load_level(Constants.WORLD_MAP)
	var result: GameSceneLoader.Result = await loader.finished
	loader.queue_free()
	_map_level_init = result.level_init as MapLevelInit
	return result.error


func _restore_profile() -> Error:
	await _shell.get_tree().process_frame
	var profile: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
	profile.initialize()
	_player_template = null
	return OK


func _open_map() -> Error:
	await _shell.get_tree().process_frame
	var error: Error = _shell.get_tree().change_scene_to_node(BaseLevel.instantiate_level(_map_level_init))
	if error == OK:
		_map_level_init = null
		_shell.report_progress(1.0, 1.0)
	return error
