class_name CatalogTile extends Button

# --- Constants ---

const CONCEALED: ShaderMaterial = preload("res://resources/concealed_art.tres")

# --- @onready ---

@onready var artwork: TextureRect = %Artwork
@onready var gem: TextureRect = %Gem
@onready var equipped_badge: CheckBadge = %EquippedBadge
@onready var rarity_frame: RarityFrame = %RarityFrame

# --- State ---

var show_ownership: bool = false
var _gem_id: String

# --- Lifecycle ---

func _get_drag_data(_position: Vector2) -> Variant:
	if _gem_id.is_empty():
		return null
	var origin: Control = Control.new()
	for part: TextureRect in [gem, artwork]:
		var image: TextureRect = TextureRect.new()
		image.texture = part.texture
		image.self_modulate = part.self_modulate
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.size = part.size
		image.position = -part.size * 0.5
		origin.add_child(image)
	set_drag_preview(origin)
	return self


# --- Public ---

func prepare_gem(id: String, tint: Color) -> void:
	_gem_id = id
	gem.show()
	gem.self_modulate = tint
	show_ownership = false
	custom_minimum_size = Vector2(132, 132)
	self_modulate = Color.TRANSPARENT
	artwork.offset_left = 28
	artwork.offset_top = 28
	artwork.offset_right = -28
	artwork.offset_bottom = -28


func gem_id() -> String:
	return _gem_id


func highlight_gem(active: bool) -> void:
	pivot_offset = custom_minimum_size * 0.5
	scale = Vector2.ONE * (1.1 if active else 0.92)
	gem.modulate = Color(1.32, 1.32, 1.32) if active else Color.WHITE


func configure(art: Texture2D, title: String, concealed: bool = false, equipped: bool = false, purchased: bool = false, reveal_title: bool = false, rarity: Constants.Rarity = Constants.Rarity.COMMON) -> void:
	artwork.texture = art
	artwork.self_modulate = Color.BLACK if concealed else Color.WHITE
	artwork.material = CONCEALED if concealed else null
	equipped_badge.visible = equipped and not concealed
	equipped_badge.configure("Экипировано")
	rarity_frame.visible = show_ownership
	rarity_frame.configure(rarity, not concealed)
	accessibility_name = "???" if concealed and not reveal_title else title
	accessibility_description = "Куплено" if show_ownership and purchased else ""
