class_name SkillEffect extends Node2D

# --- State ---

var _skill: SkillData
var _origin: Vector2
var _targets: Array[Vector2] = []
var _duration: float = 1.0
var _elapsed: float = 0.0

# --- Lifecycle ---

func _ready() -> void:
	cancel()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _duration:
		cancel()
	else:
		queue_redraw()


func _draw() -> void:
	if _skill == null:
		return
	var progress: float = clampf(_elapsed / _duration, 0.0, 1.0)
	var color: Color = _skill.color
	color.a = sin(progress * PI)
	if _skill.slot != null and _skill.slot.kind == Constants.SkillKind.ULTIMATE:
		for index: int in 18:
			var direction: Vector2 = Vector2.from_angle(index * TAU / 18 + progress * 0.25)
			draw_line(Vector2(960, 650) + direction * 200,
				Vector2(960, 650) + direction * (900 + progress * 200), Color(color, color.a * 0.12), 16, true)
		draw_arc(Vector2(960, 650), 180 + progress * 500, 0, TAU, 64, Color(color, color.a * 0.35), 9, true)
	match _skill.visual:
		Constants.SkillVisual.LIGHTNING, Constants.SkillVisual.CHAIN:
			for target: Vector2 in _targets:
				var start: Vector2 = Vector2(target.x - 65, 270) if _skill.visual == Constants.SkillVisual.LIGHTNING else _origin
				_draw_bolt(start, target, color, progress)
		Constants.SkillVisual.FIREBALL, Constants.SkillVisual.METEOR:
			for target: Vector2 in _targets:
				var start: Vector2 = _origin if _skill.visual == Constants.SkillVisual.FIREBALL else target + Vector2(-250, -430)
				var point: Vector2 = start.lerp(target, minf(1.0, progress * 1.7))
				draw_line(point - (target - start).normalized() * 90, point, Color(color, color.a * 0.4), 20, true)
				draw_circle(point, 26, color)
				draw_circle(point, 12, Color(1, 0.94, 0.68, color.a))
				draw_arc(target, 15 + progress * 65, 0, TAU, 32, color, 4, true)
		Constants.SkillVisual.HEAL, Constants.SkillVisual.RENEWAL:
			for index: int in 5:
				var point: Vector2 = _origin + Vector2((index - 2) * 35, -progress * 130 + sin(index * 2.0) * 30)
				draw_line(point - Vector2(10, 0), point + Vector2(10, 0), color, 6, true)
				draw_line(point - Vector2(0, 10), point + Vector2(0, 10), color, 6, true)
			draw_arc(_origin, 60 + progress * 60, 0, TAU, 40, color, 4, true)
		Constants.SkillVisual.SHIELD, Constants.SkillVisual.THORNS:
			draw_arc(_origin, 32 + sin(progress * PI) * 6, 0, TAU, 32, color, 4, true)
			if _skill.visual == Constants.SkillVisual.THORNS:
				var guardian: PackedVector2Array = [_origin + Vector2(-28, -35), _origin + Vector2(28, -35),
					_origin + Vector2(25, 5), _origin + Vector2(0, 35), _origin + Vector2(-25, 5)]
				draw_colored_polygon(guardian, Color(color, color.a * 0.3))
				for index: int in 12:
					var direction: Vector2 = Vector2.from_angle(index * TAU / 12)
					draw_line(_origin + direction * 36, _origin + direction * 46, color, 4, true)
		Constants.SkillVisual.ICE:
			for target: Vector2 in _targets:
				for index: int in 6:
					var direction: Vector2 = Vector2.from_angle(index * TAU / 6)
					draw_line(target - direction * 45, target + direction * 45, color, 4, true)
				draw_arc(target, 22 + progress * 20, 0, TAU, 32, color, 3, true)
		Constants.SkillVisual.DRAIN:
			for target: Vector2 in _targets:
				for index: int in 6:
					var phase: float = fmod(progress + index / 6.0, 1.0)
					var point: Vector2 = target.lerp(_origin, phase) + Vector2(0, -sin(phase * PI) * 60)
					draw_circle(point, 8, color)
		Constants.SkillVisual.POISON:
			for target: Vector2 in _targets:
				var point: Vector2 = _origin.lerp(target, minf(1, progress * 1.8))
				point.y -= sin(minf(1, progress * 1.8) * PI) * 100
				draw_circle(point, 23, color)
				draw_circle(point + Vector2(-7, -7), 8, Color(0.85, 0.96, 0.48, color.a))
				for index: int in 8:
					var direction: Vector2 = Vector2.from_angle(index * TAU / 8)
					draw_circle(target + direction * progress * 65, 7 * (1 - progress), color)

# --- Public ---

func play(skill: SkillData, origin: Vector2, targets: Array[Vector2], duration: float) -> void:
	_skill = skill
	_origin = origin
	_targets = targets.duplicate()
	_duration = duration
	_elapsed = 0.0
	show()
	set_process(true)
	queue_redraw()


func cancel() -> void:
	_skill = null
	hide()
	set_process(false)
	queue_redraw()

# --- Private ---

func _draw_bolt(start: Vector2, end: Vector2, color: Color, progress: float) -> void:
	var points: PackedVector2Array = [start]
	for index: int in range(1, 9):
		var point: Vector2 = start.lerp(end, index / 9.0)
		point.x += sin(index * 8.0 + floor(progress * 18.0)) * 30
		points.append(point)
	points.append(end)
	draw_polyline(points, color, 10, true)
	draw_polyline(points, Color(1, 1, 0.9, color.a), 3, true)
	draw_arc(end, 30 + progress * 50, 0, TAU, 32, color, 4, true)
