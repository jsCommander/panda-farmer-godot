class_name SpriteEffect extends BasePooledEffect

# --- @onready ---

@onready var artwork: Sprite2D = %Artwork

# --- State ---

var _motion: Tween

# --- Lifecycle ---

func _exit_tree() -> void:
	if _motion != null:
		_motion.kill()

# --- Handlers ---

func _on_motion_finished() -> void:
	finished.emit()

# --- Public ---

func play(data: EffectData) -> void:
	var visual: SpriteEffectData = data as SpriteEffectData
	assert(visual != null and visual.texture != null and visual.duration > 0.0
		and visual.size.x > 0.0 and visual.size.y > 0.0,
		"SpriteEffect requires SpriteEffectData with a texture, positive duration and size: " + scene_file_path)
	process_mode = Node.PROCESS_MODE_INHERIT
	artwork.texture = visual.texture
	artwork.modulate = visual.color
	artwork.scale = visual.size / visual.texture.get_size()
	_motion = create_tween()
	_motion.tween_interval(visual.duration)
	_motion.finished.connect(_on_motion_finished)
	show()


func cancel() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null
	artwork.texture = null
	artwork.transform = Transform2D.IDENTITY
	artwork.modulate = Color.WHITE
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED
