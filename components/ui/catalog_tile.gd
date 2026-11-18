class_name CatalogTile extends Button

# --- Constants ---

const CONCEALED: ShaderMaterial = preload("res://resources/concealed_art.tres")
const OWNED_BORDER: Color = Color(0.25, 0.46, 0.29, 1)
const UNOWNED_BORDER: Color = Color(0.62, 0.62, 0.62, 1)

# --- @onready ---

@onready var artwork: TextureRect = %Artwork
@onready var equipped_badge: PanelContainer = %EquippedBadge
@onready var marker: Label = %Marker

# --- State ---

var show_ownership: bool = false
var _ownership: int = -1


# --- Public ---

func configure(art: Texture2D, title: String, concealed: bool = false, equipped: bool = false, purchased: bool = false) -> void:
	artwork.texture = art
	artwork.self_modulate = Color.BLACK if concealed else Color.WHITE
	artwork.material = CONCEALED if concealed else null
	equipped_badge.visible = equipped and not concealed
	marker.text = "✓" if equipped_badge.visible else ""
	marker.visible = equipped_badge.visible
	if show_ownership and _ownership != int(purchased):
		_set_ownership(purchased)
	tooltip_text = "???" if concealed else title
	accessibility_name = tooltip_text


# --- Private ---

func _set_ownership(purchased: bool) -> void:
	_ownership = int(purchased)
	# Ownership controls the border in every interaction state. Selection only changes the fill.
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var style: StyleBoxFlat = get_theme_stylebox(state).duplicate() as StyleBoxFlat
		style.border_color = OWNED_BORDER if purchased else UNOWNED_BORDER
		style.set_border_width_all(3)
		if state in [&"pressed", &"hover_pressed"]:
			style.bg_color = Color(0.87, 0.92, 0.97, 1)
		elif state == &"hover":
			style.bg_color = Color(0.95, 0.96, 0.97, 1)
		add_theme_stylebox_override(state, style)
	# Keyboard focus has a separate neutral outer outline, never a false green ownership border.
	var focus: StyleBoxFlat = StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color(0.27, 0.33, 0.39, 1)
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(14)
	focus.set_expand_margin_all(4)
	add_theme_stylebox_override("focus", focus)
