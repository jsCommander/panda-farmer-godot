class_name CombatEffect extends Node2D

# --- State ---

var _bursts: Array[Dictionary] = []
var _trails: Array[Dictionary] = []


# --- Lifecycle ---

func _process(delta: float) -> void:
	for particle_burst: Dictionary in _bursts:
		particle_burst.time += delta
	for trail: Dictionary in _trails:
		trail.time += delta
	_bursts = _bursts.filter(func(particle_burst: Dictionary) -> bool: return particle_burst.time < particle_burst.duration)
	_trails = _trails.filter(func(trail: Dictionary) -> bool: return trail.time < trail.duration)
	queue_redraw()


func _draw() -> void:
	for trail: Dictionary in _trails:
		var t: float = trail.time / trail.duration
		var color: Color = trail.color
		color.a = (1.0 - t) * 0.5
		for index: int in 5:
			var offset: Vector2 = Vector2(0, (index - 2) * 22)
			draw_line(trail.start.lerp(trail.end, t * 0.7) + offset,
				trail.end + offset, color, 8.0 - index, true)
	for particle_burst: Dictionary in _bursts:
		var t: float = particle_burst.time / particle_burst.duration
		var color: Color = particle_burst.color
		color.a = 1.0 - t
		var center: Vector2 = particle_burst.center
		var size: float = particle_burst.size
		draw_arc(center, (12 + t * 90) * size, 0, TAU, 32, color, (1.0 - t) * 6 + 1, true)
		for index: int in 12:
			var direction: Vector2 = Vector2.from_angle(index * TAU / 12 + 0.2)
			draw_line(center + direction * (10 + t * 28) * size,
				center + direction * (30 + t * 90) * size, color, (1.0 - t) * 7 + 1, true)
		if t < 0.35:
			draw_circle(center, 26 * (1.0 - t / 0.35) * size, Color(1, 1, 0.9, 0.85))


# --- Public ---

func burst(center: Vector2, color: Color, duration: float, size: float = 1.0) -> void:
	_bursts.append({"center": center, "color": color, "time": 0.0, "duration": duration, "size": size})


func dash(start: Vector2, end: Vector2, duration: float, color: Color) -> void:
	_trails.append({"start": start, "end": end, "time": 0.0, "duration": duration, "color": color})


func cancel() -> void:
	_bursts.clear()
	_trails.clear()
	queue_redraw()
