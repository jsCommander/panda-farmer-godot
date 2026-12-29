@tool
@abstract
class_name BaseEnemyRig extends Node2D

# --- Constants ---

const CAST_WINDUP_SPEED: float = 0.4

# --- Signals ---

signal contact
signal approach_changed(progress: float)

# --- @onready ---

@onready var player: AnimationPlayer = %AnimationPlayer
@onready var skeleton: Skeleton2D = %Skeleton
@onready var body: Bone2D = %Body
@onready var body_art: Sprite2D = %BodyArt
@onready var mouth_art: Sprite2D = %MouthArt
@onready var eyes: EnemyEyes = %Eyes
@onready var cast_side: Node2D = %CastSide
@onready var spell_anchor: Marker2D = %SpellAnchor

# --- State ---

var approach_progress: float = 0.0:
	set(value):
		approach_progress = value
		approach_changed.emit(value)
var expression: float = 0.0:
	set(value):
		expression = value
		if is_instance_valid(mouth_art):
			mouth_art.scale.y = 1.0 + value
var _parts: BaseEnemyParts
var _random: RandomNumberGenerator = RandomNumberGenerator.new()

# --- Lifecycle ---

func _ready() -> void:
	if Engine.is_editor_hint():
		configure(_sample(), 1.0)
		return
	player.animation_finished.connect(_on_finished)
	if get_parent() == get_tree().root:
		position = get_viewport_rect().size * Vector2(0.5, 0.85)
		configure(_sample(), 1.0)

# --- Handlers ---

func _on_finished(clip: StringName) -> void:
	if clip != &"fright":
		_play(&"idle")

# --- Public ---

func configure(parts: BaseEnemyParts, artwork_scale: float, faces_right: bool = false) -> void:
	_parts = parts
	cast_side.scale.x = 1.0 if faces_right else -1.0
	scale = Vector2.ONE * artwork_scale
	if player.get_animation_library(&"") != parts.motion:
		player.remove_animation_library(&"")
		player.add_animation_library(&"", parts.motion)
	body.position = parts.body_pivot
	body.rest = Transform2D(0.0, parts.body_pivot)
	body_art.texture = parts.body_texture
	body_art.position = parts.body_offset
	mouth_art.texture = parts.mouth_texture
	mouth_art.centered = not parts.full_canvas
	mouth_art.position = Vector2.ZERO
	if mouth_art.centered and parts.mouth_texture != null:
		mouth_art.position = parts.mouth_offset - parts.body_offset + parts.mouth_texture.get_size() * 0.5
	mouth_art.z_index = 0 if parts.full_canvas else 1
	eyes.z_index = 0 if parts.full_canvas else 1
	eyes.position = parts.eyes_origin
	eyes.configure(parts)
	_apply_parts(parts)
	if not Engine.is_editor_hint():
		_play(&"idle")
		player.seek(_random.randf_range(0.0, player.current_animation_length), true)


func play_skill(skill: SkillData, speed: float = 1.0) -> void:
	_play(&"cast" if skill.motion == SkillData.Motion.CAST else &"attack", speed)


func strike() -> void:
	# A long frame can skip the entire contact pose.
	approach_changed.emit(1.0)
	contact.emit()


func release_spell() -> void:
	player.speed_scale = 1.0
	contact.emit()


func hit() -> void:
	_play(&"hit")


func play_fright() -> void:
	_play(&"fright")
	await player.animation_finished


func run_away() -> void:
	skeleton.scale.x = -1.0
	_play(&"flee")


func set_running(active: bool) -> void:
	_play(&"flee" if active else &"idle")

# --- Private ---

@abstract func _sample() -> BaseEnemyParts
@abstract func _apply_parts(parts: BaseEnemyParts) -> void


func _play(clip: StringName, speed: float = 1.0) -> void:
	player.speed_scale = CAST_WINDUP_SPEED if clip == &"cast" else 1.0
	eyes.set_idle(clip == &"idle")
	player.play(&"RESET")
	player.advance(0.0)
	player.play(clip, -1.0, speed)
	player.advance(0.0)
