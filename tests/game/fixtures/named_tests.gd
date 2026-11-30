extends Node

# --- @onready ---

@onready var tests: TestSuite = %Tests

# --- State ---

var _value: int = 0
var _preparations: int = 0
var _cleanups: int = 0

# --- Lifecycle ---

func _ready() -> void:
	if tests.safe:
		tests.before_each = _prepare
		tests.after_each = _cleanup
		tests.before_finish = _verify_hooks
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	if OS.get_cmdline_user_args().has("--empty-suite"):
		await tests.describe("Reporting", func() -> void: pass)
		await tests.finish()
		return
	if OS.get_cmdline_user_args().has("--timeout"):
		tests.timeout_seconds = 0.05
	await tests.describe("Reporting", func() -> void:
		await tests.it("runs a synchronous body", func() -> void:
			if OS.get_cmdline_user_args().has("--empty-body"):
				return
			_value = 17
			tests.check(not OS.get_cmdline_user_args().has("--fail-first"), "Intentional reporting fixture failure")
			if OS.get_cmdline_user_args().has("--assert-first"):
				assert(false, "Intentional internal contract failure")
			if OS.get_cmdline_user_args().has("--error-first"):
				push_error("Intentional engine diagnostic")
		)
		await tests.describe("Isolation", func() -> void:
			await tests.it("runs an asynchronous body with fresh state", func() -> void:
				if OS.get_cmdline_user_args().has("--timeout"):
					await get_tree().create_timer(5.0, true, false, true).timeout
				else:
					await get_tree().process_frame
				tests.check(_value == 0, "The previous test's state does not leak into this test")
			)
		)
	)
	await tests.finish()


func _prepare() -> void:
	_preparations += 1
	_value = 0
	if _preparations == 1 and OS.get_cmdline_user_args().has("--assert-setup"):
		assert(false, "Intentional setup contract failure")


func _cleanup() -> void:
	await get_tree().process_frame
	_cleanups += 1
	print("CLEANUP " + str(_cleanups))
	if _cleanups == 1 and OS.get_cmdline_user_args().has("--assert-cleanup"):
		assert(false, "Intentional cleanup contract failure")


func _verify_hooks() -> void:
	# Listing deliberately does not run hooks or add assertions.
	if OS.get_cmdline_user_args().has("--list-tests"):
		assert(_preparations == 0 and _cleanups == 0, "Listing must not execute test hooks.")
	elif tests.tests > 0:
		tests.check(_preparations == tests.tests and _cleanups == tests.tests,
			"Preparation and cleanup run once per selected test, including failures")
