class_name GameAppShell extends BaseAppShell

# --- Constants ---

const CONTENT_CONFIG: String = "res://panda-content.json"
const GAME_STARTUP: String = "res://components/startup/game_startup.gd"
const STEP_VIEW: PackedScene = preload("res://game_kit/components/ui/app_shell/ui_startup_progress_view.tscn")

# --- Exports ---

@export var logs_open_by_default: bool = false
@export var cache_path: String = "user://content"

# --- @onready ---

@onready var log_view: BaseStartupLogView = %LogView
@onready var steps: VBoxContainer = %Steps

# --- State ---

var _installer: ContentInstaller
var _game_startup: RefCounted
var _current_step: StringName
var _row: StartupProgressView

# --- Lifecycle ---

func _ready() -> void:
	progress_changed.connect(_on_progress_changed)
	log_added.connect(_on_log_added)
	startup_failed.connect(_on_startup_failed)
	startup_completed.connect(_on_startup_completed)
	if FileAccess.file_exists(CONTENT_CONFIG):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONTENT_CONFIG))
		assert(parsed is Dictionary, "The AppShell build must include valid content settings.")
		_installer = ContentInstaller.new(parsed, cache_path)
		_installer.bytes_received.connect(_on_bytes_received)
		add_child(_installer)
	if logs_open_by_default:
		show_logs()
	await start()

# --- Handlers ---

func _on_progress_changed(sample: StartupProgress) -> void:
	if sample.step != _current_step:
		if _row != null:
			_row.finish_step(_step_result())
		_current_step = sample.step
		_row = STEP_VIEW.instantiate() as StartupProgressView
		steps.add_child(_row)
		_row.use_compact_layout()
	_row.present_progress(sample)


func _on_bytes_received(received: int, total: int) -> void:
	report_progress(float(received), float(total), "%s из %s" % [_size_text(received), _size_text(total)])


func _on_log_added(entry: StartupLogEntry) -> void:
	if log_view.visible:
		log_view.append_entry(entry)


func _on_startup_completed() -> void:
	_row.finish_step()
	if _installer != null and not _installer.commit():
		write_log("Не удалось сохранить выбор версии игры.")
	write_log("Игра готова.")


func _on_startup_failed(_step_id: StringName, error: Error) -> void:
	if _installer != null and _installer.has_update() and _installer.request_rollback():
		_row.show_action("Откройте игру заново для запуска прошлой версии.", "Закрыть игру")
	else:
		_row.show_action("Не удалось открыть игру. Восстановите установку.", "Закрыть игру")
	await _row.retry_requested
	get_tree().quit(error)

# --- Public ---

func startup_steps() -> Array[StartupStep]:
	var plan: Array[StartupStep] = []
	if _installer != null:
		plan.assign([
			StartupStep.new(&"check", "Проверяем обновления…", _install.bind(_installer.check), _installer.is_configured),
			StartupStep.new(&"download", "Скачиваем обновление…", _install.bind(_installer.download), _installer.needs_download),
			StartupStep.new(&"extract", "Извлекаем игру…", _install.bind(_installer.extract), _installer.needs_extraction),
			StartupStep.new(&"verify", "Проверяем пакеты…", _install.bind(_installer.verify), _installer.needs_verification),
		])
	plan.append(StartupStep.new(&"mount", "Подключаем игру…", _start_game))
	return plan


func show_logs() -> void:
	log_view.replace_entries(log_entries())
	log_view.show()


func hide_logs() -> void:
	log_view.hide()

# --- Private ---

func _step_result() -> String:
	if _current_step == &"check":
		return "Новая версия" if _installer.has_update() else "Обновлений нет"
	return "Готово"


func _install(operation: Callable) -> Error:
	var failure: String = await operation.call()
	if failure.is_empty():
		return OK
	write_log(failure, StartupLogEntry.Level.WARNING)
	_installer.use_installed()
	var action: String = "Играть в установленную версию" if _installer.has_installed_update() else "Играть во встроенную версию"
	_row.show_action("Не удалось проверить обновления." if _current_step == &"check" else failure, action)
	await _row.retry_requested
	_row.dismiss_action()
	_row = null
	return OK


func _start_game() -> Error:
	await get_tree().process_frame
	if _installer != null:
		var error: Error = _installer.mount()
		if error != OK:
			return error
	var script: Script = load(GAME_STARTUP) as Script
	if script == null:
		return ERR_CANT_OPEN
	_game_startup = script.new()
	var game_steps: Array[StartupStep] = _game_startup.call(&"startup_steps", self)
	append_startup_steps(game_steps)
	return OK


func _size_text(bytes: int) -> String:
	if bytes >= 1024 * 1024:
		return "%.1f МБ" % (float(bytes) / (1024.0 * 1024.0))
	return "%d КБ" % roundi(float(bytes) / 1024.0)
