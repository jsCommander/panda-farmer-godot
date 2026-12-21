class_name GameServices extends "res://game_kit/autoloads/service_registry.gd"

# --- Lifecycle ---

func _ready() -> void:
	if not OS.has_feature("editor_runtime") or OS.has_feature("template"):
		return
	var entry: Node = get_tree().current_scene
	if entry == null:
		get_tree().node_added.connect(_on_entry_added)
	else:
		_start_entry(entry)

# --- Handlers ---

func _on_entry_added(entry: Node) -> void:
	if entry.get_parent() != get_tree().root or entry.scene_file_path.is_empty():
		return
	get_tree().node_added.disconnect(_on_entry_added)
	_start_entry(entry)

# --- Private ---

func _start_entry(entry: Node) -> void:
	if entry is BaseAppShell:
		return
	var script: Script = load(GameAppShell.GAME_STARTUP) as Script
	assert(script != null, "The project must include Panda's game startup.")
	var startup: RefCounted = script.new()
	startup.call(&"start_direct")
