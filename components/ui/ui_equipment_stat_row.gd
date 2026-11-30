class_name EquipmentStatRow extends HBoxContainer

# --- @onready ---

@onready var icon: TextureRect = %Icon
@onready var stat_name_label: Label = %StatName
@onready var value_label: Label = %StatValue
@onready var change_label: Label = %StatChange

# --- Public ---

func configure(stat_name: String, texture: Texture2D, current: int, delta: int, known: bool = true) -> void:
	icon.texture = texture
	stat_name_label.text = stat_name
	value_label.text = str(current)
	change_label.text = "%+d" % delta if known else "?"
	change_label.visible = not known or delta != 0
	value_label.accessibility_name = "%s сейчас: %s" % [stat_name, value_label.text] if known \
		else "%s сейчас: %s · бонус неизвестен" % [stat_name, value_label.text]
	change_label.accessibility_name = "%s: изменение %s" % [stat_name, change_label.text]
	accessibility_name = value_label.accessibility_name
	if known and delta != 0:
		accessibility_name += " · изменение: %+d" % delta
	var color_name: StringName = &"unchanged"
	if known and delta != 0:
		color_name = &"increase" if delta > 0 else &"decrease"
	change_label.add_theme_color_override("font_color", get_theme_color(color_name))
