class_name StatusText extends BasePooledEffect

# --- Constants ---

const RISE_DURATION: float = 0.20
const HOLD_DURATION: float = 0.38
const FALL_DURATION: float = 0.32
const RISE: Vector2 = Vector2(4, -76)
const FALL: Vector2 = Vector2(8, 112)

# --- @onready ---

@onready var motion: Node2D = %Motion
@onready var content: Node2D = %Content
@onready var row: HBoxContainer = %Row
@onready var icon: TextureRect = %Icon
@onready var amount: Label = %Amount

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
	var status: StatusTextData = data as StatusTextData
	assert(status != null, "StatusText requires StatusTextData.")
	process_mode = Node.PROCESS_MODE_INHERIT
	amount.text = status.text
	amount.add_theme_color_override("font_color", status.color.lightened(0.4))
	icon.texture = status.icon
	icon.visible = icon.texture != null
	row.size = row.get_combined_minimum_size()
	row.position = -row.size * 0.5
	_motion = _create_animation()
	_motion.finished.connect(_on_motion_finished)
	show()


func cancel() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null
	modulate = Color.WHITE
	motion.transform = Transform2D.IDENTITY
	content.transform = Transform2D.IDENTITY
	amount.text = ""
	amount.remove_theme_color_override("font_color")
	icon.texture = null
	icon.hide()
	row.size = Vector2.ZERO
	row.position = Vector2.ZERO
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED

# --- Private ---

func _create_animation() -> Tween:
	content.scale = Vector2.ONE * 0.65
	content.rotation = -0.14
	var animation: Tween = create_tween().set_parallel(true)
	animation.tween_property(motion, "position", RISE, RISE_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	animation.tween_property(content, "scale", Vector2.ONE * 1.24, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	animation.tween_property(content, "scale", Vector2.ONE, 0.12).set_delay(0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	animation.tween_property(content, "rotation", 0.0, RISE_DURATION)
	animation.chain().tween_method(_shiver, 0.0, 1.0, HOLD_DURATION)
	animation.chain().tween_property(motion, "position", RISE + FALL, FALL_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	animation.parallel().tween_property(content, "rotation", 0.18, FALL_DURATION)
	animation.parallel().tween_property(content, "scale", Vector2.ONE * 0.84, FALL_DURATION)
	animation.parallel().tween_property(self, "modulate:a", 0.0, FALL_DURATION * 0.5).set_delay(FALL_DURATION * 0.5)
	return animation


func _shiver(progress: float) -> void:
	var wave: float = sin(progress * TAU * 3.0) * (1.0 - progress * 0.5)
	content.position.x = wave * 3.0
	content.rotation = wave * 0.045
