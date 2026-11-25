class_name FixturePooledEffect extends BasePooledEffect

class Data extends EffectData:
	# --- State ---

	var score: int = 0

# --- @onready ---

@onready var lifetime: Timer = %Lifetime

# --- State ---

var received: Data
var play_count: int = 0
var finish_count: int = 0
var cancel_count: int = 0

# --- Lifecycle ---

func _ready() -> void:
	lifetime.timeout.connect(_on_lifetime_timeout)

# --- Handlers ---

func _on_lifetime_timeout() -> void:
	finish_count += 1
	finished.emit()

# --- Public ---

func play(data: EffectData) -> void:
	received = data as Data
	assert(received != null, "Fixture pooled effect requires its custom Data.")
	play_count += 1
	process_mode = Node.PROCESS_MODE_INHERIT
	show()
	lifetime.start()


func cancel() -> void:
	lifetime.stop()
	received = null
	cancel_count += 1
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED
