class_name EquippedItem extends Sprite2D

# --- Constants ---

const CONCEALED: ShaderMaterial = preload("res://resources/concealed_art.tres")
const PARTICLES: PackedScene = preload("res://components/effects/particles/equipment_idle_particles.tscn")
const GRIP_FROM_BOTTOM: float = 166.0

# --- State ---

var _item: ItemData
var _concealed: bool = false
var _sparks: EquipmentIdleParticles

# --- Public ---

func equip(value: ItemData) -> void:
	if _item == value:
		return
	_item = value
	texture = value.texture if value != null else null
	if value != null:
		if value.slot in [Constants.EquipmentSlotKind.BODY, Constants.EquipmentSlotKind.FEET]:
			self_modulate = Crafting.COLORS[Crafting.affinity(value)]
		offset = value.offset
		if value.worn_texture != null:
			texture = value.worn_texture
			offset = Vector2(0, GRIP_FROM_BOTTOM - texture.get_height() * 0.5)
		scale = value.item_scale
		rotation_degrees = value.rotation_degrees
		if value.particle_texture != null:
			if _sparks == null:
				_sparks = PARTICLES.instantiate() as EquipmentIdleParticles
				add_child(_sparks)
			var bounds: Rect2 = get_rect()
			var spread: Rect2 = value.particle_spread
			_sparks.configure(value.particle_texture,
				Rect2(bounds.position + spread.position * bounds.size, spread.size * bounds.size))
	_update_sparks()


func set_concealed(value: bool) -> void:
	if _concealed == value:
		return
	_concealed = value
	self_modulate = Color.BLACK if value else Color.WHITE
	material = CONCEALED if value else null
	_update_sparks()

# --- Private ---

func _update_sparks() -> void:
	if _sparks != null:
		_sparks.set_active(not _concealed and _item != null and _item.particle_texture != null)
