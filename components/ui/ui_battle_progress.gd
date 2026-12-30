@tool
class_name BattleProgress extends Backplate

# --- State ---

var total: int = 0
var completed: int = 0
var choices_after: PackedInt32Array = PackedInt32Array()
var choices_made: int = 0
var choosing_challenge: bool = false


# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)




func _draw() -> void:
	var panel: StyleBox = get_theme_stylebox("panel")
	var stages: int = total + choices_after.size()
	if stages == 0:
		return
	var left: float = panel.get_content_margin(SIDE_LEFT)
	var width: float = size.x - panel.get_minimum_size().x
	var spacing: float = maxf(0.0, width - 56.0) / maxi(1, stages - 1)
	var stage: int = 0
	var decision: int = 0
	for pack: int in total:
		var center: Vector2 = Vector2(left + 28.0 + stage * spacing, size.y * 0.5)
		_draw_stage(center, spacing, stage < stages - 1, false,
			pack < completed, pack == completed and not choosing_challenge)
		stage += 1
		if choices_after.has(pack + 1):
			center.x = left + 28.0 + stage * spacing
			_draw_stage(center, spacing, stage < stages - 1, true,
				decision < choices_made, choosing_challenge and completed == pack + 1)
			decision += 1
			stage += 1


# --- Public ---

func configure(target: int, _boss: bool, packs: bool = false,
		choices: PackedInt32Array = PackedInt32Array()) -> void:
	total = target
	visible = total + choices_after.size() > 1
	completed = 0
	choices_after = choices.duplicate() if packs else PackedInt32Array()
	set_progress(0)


func set_progress(defeated: int, decisions: int = 0, choosing: bool = false) -> void:
	completed = clampi(defeated, 0, total)
	choices_made = clampi(decisions, 0, choices_after.size())
	choosing_challenge = choosing
	queue_redraw()

# --- Private ---

func _draw_stage(center: Vector2, spacing: float, has_next: bool,
		choice: bool, done: bool, active: bool) -> void:
	var stroke: Color = Color("537f49") if done or active else Color("b6c5ad")
	var fill: Color = Color("70a45f") if done else Color("e4e9dc")
	if choice and not done:
		stroke = Color("bd9446")
		fill = Color("f8edce")
	elif active:
		fill = Color("d7e8c9")
	if has_next and spacing > 56.0:
		draw_dashed_line(center + Vector2(26, 0), center + Vector2(spacing - 26, 0),
			Color("70a45f") if done else Color("b6c5ad"), 3.0, 6.0)
	if active:
		draw_arc(center, 25.0, 0.0, TAU, 48, stroke, 3.0, true)
	if choice:
		var points: PackedVector2Array = PackedVector2Array([
			center + Vector2(0, -18), center + Vector2(18, 0),
			center + Vector2(0, 18), center + Vector2(-18, 0)])
		draw_colored_polygon(points, fill)
		points.append(points[0])
		draw_polyline(points, stroke, 2.0, true)
		var ink: Color = Color.WHITE if done else stroke
		# Forked arrows distinguish a choice from an ordinary pack, without a caption.
		draw_line(center + Vector2(0, 9), center, ink, 2.5, true)
		for side: int in [-1, 1]:
			var tip: Vector2 = center + Vector2(side * 7, -7)
			draw_line(center, tip, ink, 2.5, true)
			draw_line(tip, tip + Vector2(0, 5), ink, 2.5, true)
			draw_line(tip, tip + Vector2(-side * 5, 0), ink, 2.5, true)
	else:
		draw_circle(center, 14.0, fill)
		draw_arc(center, 14.0, 0.0, TAU, 40, stroke, 2.0, true)
		if done:
			draw_line(center + Vector2(-6, 0), center + Vector2(-1, 5), Color.WHITE, 2.5, true)
			draw_line(center + Vector2(-1, 5), center + Vector2(7, -5), Color.WHITE, 2.5, true)
		elif active:
			draw_circle(center, 5.0, stroke)
