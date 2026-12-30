extends Node3D

# --- Constants ---

const MERCHANT: Texture2D = preload("res://assets/images/places/hustler.png")
const SMITH: Texture2D = preload("res://assets/images/places/grump.png")
const TRAINER: Texture2D = preload("res://assets/images/enemies/ice/frost_owl.png")

# --- State ---

var gate: Node3D = Node3D.new()
var actor: Sprite3D
var guarded: bool

# --- Public ---

func setup(portrait: Texture2D, guard: Texture2D, light: GroundedSprite, camera: Camera3D, defeated: bool) -> void:
	guarded = not defeated
	actor = _sprite(portrait, 2.1, light)
	actor.flip_h = portrait != SMITH
	add_child(gate)
	gate.basis = camera.global_basis
	gate.position = camera.global_basis.z * 0.1
	var iron: StandardMaterial3D = StandardMaterial3D.new()
	iron.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	iron.albedo_color = Color("41364c")
	for x: float in [-1.12, -0.56, 0.56, 1.12]:
		_bar(Vector3(x, 1.1, 0), Vector3(0.09, 2.3, 0.09), iron)
	for y: float in [0.05, 0.62, 2.2]:
		_bar(Vector3(0, y, 0), Vector3(2.42, 0.14, 0.13), iron)
	var lock: Sprite3D = Sprite3D.new()
	lock.texture = preload("res://assets/images/icons/rough/lock.png")
	lock.pixel_size = 0.63 / lock.texture.get_height()
	lock.position = Vector3(0, 0.62, 0.15)
	gate.add_child(lock)
	if guarded:
		for side: int in [-1, 1]:
			var sentry: Sprite3D = _sprite(guard, 1.45, light)
			sentry.position = camera.global_basis.x * side * 1.85
			sentry.flip_h = side < 0


func release() -> void:
	gate.hide()
	var departure: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	departure.tween_property(actor, "position:z", 0.55, 0.35)


func depart() -> void:
	var departure: Tween = create_tween()
	departure.tween_property(actor, "position", Vector3(-signf(position.x) * 2.5, 0, 3), 0.85)
	departure.parallel().tween_property(actor, "modulate:a", 0.0, 0.5).set_delay(0.35)
	departure.tween_callback(queue_free)

# --- Private ---

func _bar(at: Vector3, dimensions: Vector3, iron: Material) -> void:
	var bar: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = dimensions
	bar.mesh = box
	bar.material_override = iron
	bar.position = at
	gate.add_child(bar)


func _sprite(art: Texture2D, height: float, light: GroundedSprite) -> Sprite3D:
	var sprite: Sprite3D = Sprite3D.new()
	sprite.texture = art
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = height / maxi(art.get_height(), art.get_width())
	add_child(sprite)
	light.place(sprite, GroundedSprite.Shadow.FOLLOW)
	light.light.paint(sprite)
	return sprite
