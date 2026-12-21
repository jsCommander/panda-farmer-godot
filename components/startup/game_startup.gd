extends RefCounted

# --- State ---

var _shell: BaseAppShell
var _entry_scene: PackedScene

# --- Public ---

func start_direct() -> void:
	_register_services()
	var catalog: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
	var profile: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
	catalog.initialize()
	profile.initialize()


func startup_steps(shell: BaseAppShell) -> Array[StartupStep]:
	_shell = shell
	_register_services()
	return [
		StartupStep.new(&"resources", "Загружаем ресурсы игры…", _load_resources),
		StartupStep.new(&"profile", "Восстанавливаем прогресс…", _restore_profile),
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


func _load_resources() -> Error:
	await _shell.get_tree().process_frame
	var catalog: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
	catalog.initialize()
	# A worker loading scene dependencies with script preloads leaks LoadTokens in Godot 4.7.2 (#120661).
	_entry_scene = load(Constants.MAP_SCENE) as PackedScene
	if _entry_scene == null:
		return ERR_CANT_OPEN
	return OK


func _restore_profile() -> Error:
	await _shell.get_tree().process_frame
	var profile: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
	profile.initialize()
	return OK


func _open_map() -> Error:
	await _shell.get_tree().process_frame
	var error: Error = _shell.get_tree().change_scene_to_packed(_entry_scene)
	if error == OK:
		_shell.report_progress(1.0, 1.0)
	return error
