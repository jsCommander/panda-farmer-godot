class_name CatalogTile extends Button

# --- Constants ---

const CONCEALED: ShaderMaterial = preload("res://resources/concealed_art.tres")

# --- @onready ---

@onready var artwork: TextureRect = %Artwork
@onready var equipped_badge: CheckBadge = %EquippedBadge
@onready var rarity_frame: RarityFrame = %RarityFrame

# --- State ---

var show_ownership: bool = false


# --- Public ---

func configure(art: Texture2D, title: String, concealed: bool = false, equipped: bool = false, purchased: bool = false, reveal_title: bool = false, rarity: Constants.Rarity = Constants.Rarity.COMMON) -> void:
	artwork.texture = art
	artwork.self_modulate = Color.BLACK if concealed else Color.WHITE
	artwork.material = CONCEALED if concealed else null
	equipped_badge.visible = equipped and not concealed
	equipped_badge.configure("Экипировано")
	rarity_frame.visible = show_ownership
	rarity_frame.configure(rarity, not concealed)
	tooltip_text = "???" if concealed and not reveal_title else title
	accessibility_name = tooltip_text
	accessibility_description = "Куплено" if show_ownership and purchased else ""
