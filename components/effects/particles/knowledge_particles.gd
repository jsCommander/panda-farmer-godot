class_name KnowledgeParticles extends BasePooledEffect

# --- Constants ---

const MOTE_COUNT: int = 5
const MOTE_SPACING: float = 0.055
const TRAVEL_TIME: float = 0.65
const DURATION: float = TRAVEL_TIME + (MOTE_COUNT - 1) * MOTE_SPACING
const ARC_HEIGHT: float = 100.0
const MOTE_SIZE: float = 54.0

# --- Exports ---

@export var mote_texture: Texture2D

# --- State ---

var _motes: Array[Sprite2D] = []
var _motion: Tween

# --- Lifecycle ---

func _ready() -> void:
	for index: int in MOTE_COUNT:
		var mote: Sprite2D = Sprite2D.new()
		add_child(mote)
		_motes.append(mote)

# --- Public ---

func play(data: EffectData) -> void:
	var flight: ParticleEffectData = data as ParticleEffectData
	assert(flight != null, "Knowledge particles require an origin and target.")
	var texture: Texture2D = flight.texture if flight.texture != null else mote_texture
	var size: Vector2 = texture.get_size()
	var local_space: Transform2D = global_transform.affine_inverse() * flight.emission_space
	for index: int in _motes.size():
		var mote: Sprite2D = _motes[index]
		mote.texture = texture
		mote.scale = local_space.get_scale() * (MOTE_SIZE / maxf(size.x, size.y)) * (1.0 - 0.105 * index)
		mote.hide()
	var destination: Vector2 = to_local(flight.target)
	var arc: Vector2 = local_space.basis_xform(Vector2.UP * ARC_HEIGHT)
	process_mode = Node.PROCESS_MODE_INHERIT
	show()
	_motion = create_tween()
	_motion.tween_method(_draw_motes.bind(destination, arc), 0.0, DURATION, DURATION)
	_motion.finished.connect(finished.emit)


func cancel() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED

# --- Private ---

func _draw_motes(time: float, target: Vector2, arc: Vector2) -> void:
	for index: int in _motes.size():
		var mote: Sprite2D = _motes[index]
		var travel: float = (time - index * MOTE_SPACING) / TRAVEL_TIME
		mote.visible = travel > 0.0 and travel < 1.0
		if mote.visible:
			var progress: float = travel * (0.65 + 0.35 * travel)
			mote.position = target * progress + arc * sin(progress * PI) * (1.0 + index * 0.045)
			mote.modulate.a = minf(1.0, (1.0 - travel) * 7.0) * (1.0 - index * 0.09)
