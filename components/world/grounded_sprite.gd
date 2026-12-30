class_name GroundedSprite extends RefCounted

# --- Enums ---

enum Shadow { NONE, FIXED, FOLLOW }

# --- Constants ---

const SHADE: Texture2D = preload("res://assets/images/places/shade.png")
const WalkLight = preload("res://components/world/walk_light.gd")
# Свет спереди слева. В экранных координатах тень уходит вправо и назад.
const DRIFT: Vector2 = Vector2(0.105, -0.035)
const FLATNESS: float = 0.26
const PANDA_WIDTH: float = 286.0
const PET_WIDTH: float = 128.0

# --- State ---

var _bases: Dictionary[Texture2D, Rect2i] = {}
var light: WalkLight = WalkLight.new()
var _companion_shadow: Sprite3D
var _pet_anchor: Vector2 = Vector2.INF

# --- Public ---

func place(sprite: Sprite3D, shadow: Shadow, shade: Sprite3D = null) -> Sprite3D:
	var art: Texture2D = sprite.texture
	if not _bases.has(art):
		var image: Image = art.get_image()
		var bounds: Rect2i = image.get_used_rect()
		var band: int = maxi(1, ceili(bounds.size.y * 0.08))
		var start: Vector2i = Vector2i(bounds.position.x, bounds.end.y - band)
		var base: Rect2i = image.get_region(Rect2i(start, Vector2i(bounds.size.x, band))).get_used_rect()
		base.position += start
		_bases[art] = base
	var support: Rect2i = _bases[art]
	sprite.offset.y = support.end.y - art.get_height() * 0.5
	if shadow == Shadow.NONE:
		return null
	if shade == null:
		shade = Sprite3D.new()
		if shadow == Shadow.FIXED:
			# Качание лодки и пульсация огня не двигают точку опоры.
			sprite.get_parent().add_child(shade)
			shade.position = sprite.position
		else:
			sprite.add_child(shade)
	var width: float = support.size.x * sprite.pixel_size * 1.34
	var center: float = (support.get_center().x - art.get_width() * 0.5) * sprite.pixel_size
	configure(shade, width, Vector2(-center if sprite.flip_h else center, 0), art.get_height() * sprite.pixel_size,
		art == WalkLight.STORE)
	return shade


func refresh_companion() -> void:
	_pet_anchor = Vector2.INF


func track_companion(hero: Sprite3D, panda: MapPanda, grounded: bool) -> void:
	if not grounded or panda.companion == null:
		if _companion_shadow != null:
			_companion_shadow.hide()
		return
	if _companion_shadow == null:
		_companion_shadow = Sprite3D.new()
		hero.add_child(_companion_shadow)
	var anchor: Vector2 = panda.companion.position * hero.pixel_size
	if hero.flip_h:
		anchor.x = -anchor.x
	_companion_shadow.show()
	if anchor != _pet_anchor:
		_pet_anchor = anchor
		configure(_companion_shadow, PET_WIDTH * hero.pixel_size, anchor)


func configure(shade: Sprite3D, width: float, anchor: Vector2 = Vector2.ZERO, height: float = 0.0, cap: bool = false) -> void:
	var length_y: float = height if height > 0 else width * 1.35
	shade.texture = SHADE
	shade.pixel_size = 1.0 / SHADE.get_width()
	shade.scale = Vector3(width, length_y, 1)
	shade.offset = anchor / Vector2(width, -length_y) / shade.pixel_size
	shade.extra_cull_margin = length_y
	shade.material_override = light.shadow(cap)


static func flat_shadow(width: float) -> Sprite2D:
	var shade: Sprite2D = Sprite2D.new()
	configure_flat(shade, width)
	return shade


static func configure_flat(shade: Sprite2D, width: float) -> void:
	shade.texture = SHADE
	shade.scale = Vector2(1.0, FLATNESS) * width / SHADE.get_width()
	shade.offset = DRIFT * width / shade.scale
