extends RefCounted

# --- Constants ---

const REGISTRY_PATH: String = "res://game_data/registry/registry_data.tres"
const MAP_PATH: String = "res://levels/world/world_map.tscn"
const BATTLE_PATH: String = "res://levels/battle/battle_level.tscn"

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
	var data: RegistryData = await _load_resource(REGISTRY_PATH) as RegistryData
	if data == null:
		return ERR_CANT_OPEN
	_shell.report_progress(1, 3)
	BaseLevel.map_scene = await _load_resource(MAP_PATH) as PackedScene
	if BaseLevel.map_scene == null:
		return ERR_CANT_OPEN
	_shell.report_progress(2, 3)
	BaseLevel.battle_scene = await _load_resource(BATTLE_PATH) as PackedScene
	if BaseLevel.battle_scene == null:
		return ERR_CANT_OPEN
	_register_services(data)
	return OK


func _load_resource(path: String) -> Resource:
	var tree: SceneTree = _shell.get_tree()
	await tree.process_frame
	if not OS.has_feature("threads"):
		return load(path)
	# Godot 4.7 leaks nested preload() tokens with load_threaded_request() (#120661).
	var thread: Thread = Thread.new()
	if thread.start(ResourceLoader.load.bind(path), Thread.PRIORITY_LOW) != OK:
		return null
	_shell.tree_exiting.connect(thread.wait_to_finish, CONNECT_ONE_SHOT)
	while thread.is_alive():
		await tree.process_frame
	if not thread.is_started():
		return null
	_shell.tree_exiting.disconnect(thread.wait_to_finish)
	return thread.wait_to_finish() as Resource


func _restore_profile() -> Error:
	await _shell.get_tree().process_frame
	var profile: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
	profile.initialize()
	return OK


func _open_map() -> Error:
	await _shell.get_tree().process_frame
	return _shell.get_tree().change_scene_to_packed(BaseLevel.map_scene)
