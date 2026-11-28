class_name RarityFrame extends Panel

# --- Constants ---

const STYLES: Array[StringName] = [&"common", &"uncommon", &"rare", &"epic", &"legendary", &"mythic"]
const RARITY_THEME: Theme = preload("res://resources/rarity_theme.tres")

# --- Public ---

func configure(rarity: Constants.Rarity, known: bool = true) -> void:
	var style: StringName = STYLES[rarity] if known else &"common"
	add_theme_stylebox_override("panel", get_theme_stylebox(style, &"RarityFrame"))


static func color_for(rarity: Constants.Rarity) -> Color:
	var style: StyleBoxFlat = RARITY_THEME.get_stylebox(STYLES[rarity], &"RarityFrame") as StyleBoxFlat
	return style.border_color
