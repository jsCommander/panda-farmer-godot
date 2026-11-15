class_name BattleProgress extends VBoxContainer

var total: int = 0
var completed: int = 0
var _boss: bool = false
var _caption: Label
var _segments: HBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)
	_caption = Label.new()
	_caption.add_theme_font_size_override("font_size", 24)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption)
	_segments = HBoxContainer.new()
	_segments.add_theme_constant_override("separation", 10)
	_segments.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_segments)


func configure(target: int, boss: bool) -> void:
	total = target
	completed = 0
	_boss = boss
	for child: Node in _segments.get_children():
		_segments.remove_child(child)
		child.queue_free()
	for index: int in total:
		var segment: PanelContainer = PanelContainer.new()
		segment.custom_minimum_size = Vector2(0, 38)
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mark: Label = Label.new()
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.add_theme_font_size_override("font_size", 22)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		segment.add_child(mark)
		_segments.add_child(segment)
	set_progress(0)


func set_progress(defeated: int) -> void:
	var previous: int = completed
	completed = clampi(defeated, 0, total)
	_caption.text = "Победа!" if completed == total else (("До победы осталось целей: %d" if _boss else "До победы осталось врагов: %d") % (total - completed))
	for index: int in _segments.get_child_count():
		var done: bool = index < completed
		var panel: PanelContainer = _segments.get_child(index)
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = Color("70a45f") if done else Color("e4e9dc")
		style.border_color = Color("537f49") if done else Color("b6c5ad")
		style.set_border_width_all(2)
		style.set_corner_radius_all(9)
		panel.add_theme_stylebox_override("panel", style)
		var mark: Label = panel.get_child(0)
		mark.text = "✓" if done else "·"
		mark.add_theme_color_override("font_color", Color.WHITE if done else Color("829577"))
		if index >= previous and index < completed and is_visible_in_tree():
			panel.modulate = Color(1.35, 1.35, 1.0)
			create_tween().tween_property(panel, "modulate", Color.WHITE, 0.3)
