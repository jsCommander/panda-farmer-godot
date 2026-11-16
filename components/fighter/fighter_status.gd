class_name FighterStatus extends Node2D

const STATUS_ICONS: Array[Texture2D] = [
	preload("res://assets/battle/icons/skills/shield.png"),
	preload("res://assets/battle/icons/skills/ice.png"),
	preload("res://assets/battle/icons/skills/thorns.png"),
	preload("res://assets/battle/icons/skills/renewal.png"),
	preload("res://assets/battle/icons/skills/fireball.png"),
	preload("res://assets/battle/icons/skills/poison.png"),
]
const COUNT_FONT: Font = preload("res://resources/fonts/inter_semibold.tres")

var _amounts: Array[int] = [0, 0, 0, 0, 0, 0]


func display(shield_amount: int, freeze_amount: int, reflect_amount: int, hint_amount: int,
		burn_turns: int = 0, poison_turns: int = 0) -> void:
	_amounts.assign([shield_amount, freeze_amount, reflect_amount, hint_amount, burn_turns, poison_turns])
	visible = _amounts.any(func(amount: int) -> bool: return amount > 0)
	queue_redraw()


func _draw() -> void:
	var count: int = 0
	for amount: int in _amounts:
		if amount > 0:
			count += 1
	var column: int = 0
	for kind: int in _amounts.size():
		if _amounts[kind] <= 0:
			continue
		var center: Vector2 = Vector2((column - (count - 1) * 0.5) * 68, 0)
		var color: Color = [Color("639acb"), Color("82c4dd"), Color("9980c5"), Color("d9ac47"), Color("ef792c"), Color("72a943")][kind]
		draw_texture_rect(STATUS_ICONS[kind], Rect2(center - Vector2(22, 22), Vector2(44, 44)), false)
		var text: String = str(_amounts[kind])
		var point: Vector2 = center + Vector2(15, 30)
		var shadow_point: Vector2 = point + Vector2(2, 3)
		draw_string_outline(COUNT_FONT, shadow_point, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 3, Color.WHITE)
		draw_string(COUNT_FONT, shadow_point, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
		draw_string(COUNT_FONT, point, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, color.darkened(0.4))
		column += 1
