extends RefCounted

# --- Constants ---

const REGISTRY_PATH: String = "res://game_data/registry/registry_data.tres"
const MAP_PATH: String = "res://levels/world/world_map.tscn"
const BATTLE_PATH: String = "res://levels/battle/battle_level.tscn"
const RESOURCE_COUNT: int = 3

# --- State ---

var _shell: BaseAppShell

# --- Public ---

func start_direct() -> void:
	var data: RegistryData = load(REGISTRY_PATH)
	BaseLevel.map_scene = load(MAP_PATH)
	BaseLevel.battle_scene = load(BATTLE_PATH)
	_register_services(data)
	var profile: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
	profile.initialize()


func startup_steps(shell: BaseAppShell) -> Array[StartupStep]:
	_shell = shell
	# После сброса в редакторе службы уже работают, а PD восстановил новый профиль.
	if BaseLevel.map_scene != null:
		return [StartupStep.new(&"map", "Возвращаемся на корабль…", _open_map)]
	return [
		StartupStep.new(&"game_data", "Загружаем игру…", _load_game_data),
		StartupStep.new(&"profile", "Восстанавливаем прогресс…", _restore_profile),
		StartupStep.new(&"map", "Открываем карту…", _open_map),
	]

# --- Private ---

static func _register_services(data: RegistryData) -> void:
	var services: Dictionary[StringName, Node] = {
		Constants.SERVICE_SIGNAL_BUS: GameSignalBus.new(),
		Constants.SERVICE_DATA_REGISTRY: GameDataRegistry.new(data),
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
	var data: RegistryData = await _load_resource(REGISTRY_PATH, 0) as RegistryData
	if data == null:
		return ERR_CANT_OPEN
	BaseLevel.map_scene = await _load_resource(MAP_PATH, 1) as PackedScene
	if BaseLevel.map_scene == null:
		return ERR_CANT_OPEN
	BaseLevel.battle_scene = await _load_resource(BATTLE_PATH, 2) as PackedScene
	if BaseLevel.battle_scene == null:
		return ERR_CANT_OPEN
	_register_services(data)
	return OK


func _load_resource(path: String, completed: int) -> Resource:
	var tree: SceneTree = _shell.get_tree()
	_shell.report_progress(completed, RESOURCE_COUNT)
	await tree.process_frame
	if ResourceLoader.load_threaded_request(path) != OK:
		return null
	var collect: Callable = ResourceLoader.load_threaded_get.bind(path)
	_shell.tree_exiting.connect(collect, CONNECT_ONE_SHOT)
	var progress: Array[float] = []
	var previous: float = 0.0
	while ResourceLoader.load_threaded_get_status(path, progress) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if progress[0] > previous:
			previous = progress[0]
			_shell.report_progress(completed + previous, RESOURCE_COUNT)
		await tree.process_frame
	_shell.tree_exiting.disconnect(collect)
	return ResourceLoader.load_threaded_get(path)


func _restore_profile() -> Error:
	await _shell.get_tree().process_frame
	var profile: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
	profile.initialize()
	return OK


func _open_map() -> Error:
	await _shell.get_tree().process_frame
	return _shell.get_tree().change_scene_to_packed(BaseLevel.map_scene)
