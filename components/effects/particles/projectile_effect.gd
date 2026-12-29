class_name ProjectileEffect extends BasePooledEffect

# --- Enums ---

enum PathKind { DIRECT, ARC, AIR_DROP, LIGHTNING, LINK }

# --- Exports ---

@export var path_kind: PathKind = PathKind.DIRECT
@export var sky_y: float = 270.0
@export var arc_height: float = 145.0

# --- @onready ---

@onready var space: Node2D = %Space
@onready var sprite: Sprite2D = %Projectile
@onready var bolt: Line2D = %Bolt
@onready var _texture: Texture2D = sprite.texture

# --- State ---

var origin: Vector2
var target: Vector2
var flight_time: float
var _lifetime: Tween

# --- Public ---

func play(data: EffectData) -> void:
	var shot: ParticleEffectData = data as ParticleEffectData
	assert(shot != null, "ProjectileEffect requires ParticleEffectData")
	process_mode = Node.PROCESS_MODE_INHERIT
	space.global_transform = shot.emission_space
	origin = space.to_local(global_position)
	target = space.to_local(shot.target)
	flight_time = shot.flight_time if shot.flight_time > 0 else 0.2475
	sprite.texture = shot.texture if shot.texture != null else _texture
	sprite.scale = Vector2.ONE * 108.0 / maxi(sprite.texture.get_width(), sprite.texture.get_height())
	sprite.visible = path_kind not in [PathKind.LIGHTNING, PathKind.LINK]
	bolt.visible = not sprite.visible
	if path_kind == PathKind.AIR_DROP or path_kind == PathKind.LIGHTNING:
		origin = Vector2(target.x, sky_y)
	_lifetime = create_tween()
	space.visible = shot.delay <= 0.0
	_move(0.0)
	if shot.delay > 0.0:
		_lifetime.tween_interval(shot.delay)
		_lifetime.tween_callback(space.show)
	_lifetime.tween_method(_move, 0.0, 1.0, flight_time)
	_lifetime.finished.connect(_finish)
	show()


func cancel() -> void:
	if _lifetime != null:
		_lifetime.kill()
		_lifetime = null
	sprite.texture = _texture
	space.transform = Transform2D.IDENTITY
	origin = Vector2.ZERO
	target = Vector2.ZERO
	bolt.clear_points()
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED

# --- Private ---

func _move(progress: float) -> void:
	var direction: Vector2 = target - origin
	if path_kind in [PathKind.LIGHTNING, PathKind.LINK]:
		bolt.clear_points()
		var normal: Vector2 = direction.normalized().orthogonal()
		for i: int in 10:
			var offset: float = 0.0 if i == 0 or i == 9 else sin(i * 5.2 + floorf(progress * 6.0)) * 24.0
			bolt.add_point(origin + direction * (i / 9.0) + normal * offset)
		return
	var t: float = progress * progress if path_kind == PathKind.AIR_DROP else progress
	sprite.position = origin.lerp(target, t)
	if path_kind == PathKind.ARC:
		sprite.position.y -= 4.0 * arc_height * t * (1.0 - t)
		direction.y -= 4.0 * arc_height * (1.0 - 2.0 * t)
	sprite.rotation = direction.angle() + PI * 0.5
