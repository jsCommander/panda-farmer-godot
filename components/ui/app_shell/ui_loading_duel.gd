extends Control

# --- Constants ---

const CANVAS: Vector2 = Vector2(1536, 864)
const FLOOR_Y: float = 730.0
const PANDA_FRAMES: Array[Texture2D] = [
	preload("res://assets/images/application/duel/panda_0.png"),
	preload("res://assets/images/application/duel/panda_1.png"),
	preload("res://assets/images/application/duel/panda_2.png"),
]
const GOBLIN_FRAMES: Array[Texture2D] = [
	preload("res://assets/images/application/duel/goblin_0.png"),
	preload("res://assets/images/application/duel/goblin_1.png"),
	preload("res://assets/images/application/duel/goblin_2.png"),
]
const FRAMES_PER_SHEET: int = 8
const CONTACT: float = 0.62
const CYCLE: float = 1.85

# --- @onready ---

@onready var stage: Node2D = %Stage
@onready var panda: Sprite2D = %Panda
@onready var panda_shadow: Sprite2D = %PandaShadow
@onready var goblin: Sprite2D = %Goblin
@onready var goblin_shadow: Sprite2D = %GoblinShadow
@onready var mushroom: Sprite2D = %Mushroom
@onready var mushroom_shadow: Sprite2D = %MushroomShadow
@onready var charge: Sprite2D = %Charge
@onready var spark: Sprite2D = %Spark

# --- State ---

var _elapsed: float = 0.0

# --- Lifecycle ---

func _ready() -> void:
	GroundedSprite.configure_flat(mushroom_shadow, 143.0)
	GroundedSprite.configure_flat(panda_shadow, 332.0)
	GroundedSprite.configure_flat(goblin_shadow, 332.0)
	resized.connect(_on_resized)
	_on_resized()
	_play_duel(0.0)


func _process(delta: float) -> void:
	_elapsed += delta
	var phase: float = fmod(_elapsed, CYCLE)
	_play_duel(phase)
	var hover: Vector2 = Vector2(0, sin(_elapsed * 3.2) * 11.0)
	mushroom.position = Vector2(968, 83) + hover
	var origin: Vector2 = mushroom.position + Vector2(65, 141)
	charge.position = origin.lerp(goblin.position + Vector2(0, -315), smoothstep(0.78, 1.20, phase))
	charge.rotation = _elapsed * 4.5
	charge.scale = Vector2.ONE * (0.45 + 0.55 * smoothstep(0.0, 0.73, phase) + 0.08 * sin(_elapsed * 13.0))
	charge.modulate.a = 1.0 - smoothstep(1.16, 1.31, phase)

# --- Handlers ---

func _on_resized() -> void:
	stage.scale = Vector2.ONE * minf(size.x / CANVAS.x, size.y / CANVAS.y)
	stage.position = (size - CANVAS * stage.scale) * 0.5

# --- Private ---

func _play_duel(phase: float) -> void:
	var windup: float = clampf(phase / CONTACT, 0, 1)
	var recovery: float = clampf((phase - CONTACT - 0.09) / 0.56, 0, 1)
	var frame: int = roundi(13 * windup + 10 * recovery)
	_set_frame(panda, PANDA_FRAMES, frame)
	_set_frame(goblin, GOBLIN_FRAMES, frame)
	var approach: float = smoothstep(0.31, CONTACT, phase) - smoothstep(0.74, 1.22, phase)
	var jump: float = 1.0 - (1.0 - approach) ** 2
	panda.position = Vector2(346 + 211 * approach, FLOOR_Y - 104 * jump)
	goblin.position = Vector2(1210 - 165 * approach, FLOOR_Y - 90 * jump)
	panda_shadow.position.x = panda.position.x
	goblin_shadow.position.x = goblin.position.x
	var flash: float = clampf((phase - CONTACT) / 0.15, 0, 1)
	spark.modulate.a = 1.0 - flash if phase >= CONTACT else 0.0
	spark.scale = Vector2.ONE * lerpf(0.7, 1.4, flash)


func _set_frame(actor: Sprite2D, sheets: Array[Texture2D], index: int) -> void:
	actor.texture = sheets[floori(float(index) / FRAMES_PER_SHEET)]
	actor.frame = index % FRAMES_PER_SHEET
