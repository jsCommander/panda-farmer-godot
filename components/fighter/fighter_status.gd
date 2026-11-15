class_name FighterStatus extends Node2D

const DEFENSE_ICON: Texture2D = preload("res://assets/battle/icons/defense.svg")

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
		draw_circle(center, 26, Color(1, 0.99, 0.94, 0.95))
		match kind:
			0:
				draw_texture_rect(DEFENSE_ICON, Rect2(center - Vector2(22, 22), Vector2(44, 44)), false)
			2:
				var points: PackedVector2Array = PackedVector2Array([
					center + Vector2(-15, -17), center + Vector2(15, -17),
					center + Vector2(13, 5), center + Vector2(0, 17), center + Vector2(-13, 5)])
				draw_colored_polygon(points, color)
				points.append(points[0])
				draw_polyline(points, color.darkened(0.25), 2, true)
				if kind == 2:
					draw_line(center + Vector2(0, -9), center + Vector2(0, 8), Color.WHITE, 3, true)
					draw_line(center + Vector2(-7, -2), center, Color.WHITE, 3, true)
					draw_line(center + Vector2(7, -2), center, Color.WHITE, 3, true)
			1:
				for index: int in 6:
					var direction: Vector2 = Vector2.from_angle(index * TAU / 6)
					draw_line(center, center + direction * 18, color, 3, true)
					draw_line(center + direction * 11, center + direction * 14 + direction.orthogonal() * 5, color, 2, true)
					draw_line(center + direction * 11, center + direction * 14 - direction.orthogonal() * 5, color, 2, true)
			3:
				draw_circle(center + Vector2(0, -5), 11, color)
				draw_line(center + Vector2(-6, 10), center + Vector2(6, 10), color, 4, true)
				draw_line(center + Vector2(-4, 16), center + Vector2(4, 16), color, 3, true)
			4:
				draw_colored_polygon(PackedVector2Array([
					center + Vector2(-13, 12), center + Vector2(-16, -2), center + Vector2(-7, -14),
					center + Vector2(-2, -4), center + Vector2(4, -20), center + Vector2(16, 0),
					center + Vector2(12, 14), center + Vector2(0, 19)]), color)
				draw_circle(center + Vector2(0, 9), 7, Color("ffe19b"))
			5:
				draw_colored_polygon(PackedVector2Array([
					center + Vector2(0, -20), center + Vector2(-14, 3),
					center + Vector2(-9, 16), center + Vector2(9, 16), center + Vector2(14, 3)]), color)
				draw_circle(center + Vector2(-4, 4), 3, Color("edf5c7"))
		var text: String = str(_amounts[kind])
		var font: Font = ThemeDB.fallback_font
		var point: Vector2 = center + Vector2(15, 30)
		draw_string_outline(font, point, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 5, Color("fffbed"))
		draw_string(font, point, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, color.darkened(0.4))
		column += 1
