class_name SpellCast extends BasePooledEffect

# --- Constants ---

const ARCANE: Texture2D = preload("res://assets/images/effects/particles/arcane_spark.png")
const SIZE: float = 88.0

# --- @onready ---

@onready var motion: Node2D = %Motion
@onready var artwork: Sprite2D = %Artwork
@onready var player: AnimationPlayer = %AnimationPlayer

# --- State ---

var _cast: SpellCastData

# --- Lifecycle ---

func _process(_delta: float) -> void:
	motion.global_position = _cast.anchor.global_position

# --- Handlers ---

func _on_released() -> void:
	_finish()

# --- Public ---

func play(data: EffectData) -> void:
	_cast = data as SpellCastData
	assert(_cast != null and _cast.anchor != null, "SpellCast requires a caster's release point.")
	_cast.released.connect(_on_released)
	_cast.anchor.tree_exiting.connect(_on_released)
	artwork.texture = _cast.texture if _cast.texture != null else ARCANE
	var size: Vector2 = artwork.texture.get_size()
	artwork.scale = Vector2.ONE * SIZE / maxf(size.x, size.y)
	motion.global_transform = Transform2D(_cast.space.x, _cast.space.y, _cast.anchor.global_position)
	process_mode = Node.PROCESS_MODE_INHERIT
	player.play(&"cast")
	player.advance(0.0)
	show()


func cancel() -> void:
	if _cast != null:
		_cast.released.disconnect(_on_released)
		_cast.anchor.tree_exiting.disconnect(_on_released)
		_cast = null
	player.stop()
	artwork.texture = null
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED
