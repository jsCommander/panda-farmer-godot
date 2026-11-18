class_name CombatEffect extends Node2D

# --- State ---

var _bursts: Array[Dictionary] = []
var _trails: Array[Dictionary] = []


# --- Lifecycle ---

func _ready() -> void:
	cancel()


func _process(delta: float) -> void:
	for particle_burst: Dictionary in _bursts:
		particle_burst.time += delta
	for trail: Dictionary in _trails:
		trail.time += delta
	_bursts = _bursts.filter(func(particle_burst: Dictionary) -> bool: return particle_burst.time < particle_burst.duration)
	_trails = _trails.filter(func(trail: Dictionary) -> bool: return trail.time < trail.duration)
	set_process(not _bursts.is_empty() or not _trails.is_empty())
	queue_redraw()


func _draw() -> void:
	for trail: Dictionary in _trails:
		var t: float = trail.time / trail.duration
		var color: Color = trail.color
		var start: Vector2 = trail.start
		var end: Vector2 = trail.end
		var direction: Vector2 = end - start
		var tint: Color = color.lerp(Color.WHITE, 0.65)
		for index: int in 4:
			var offset: Vector2 = direction.normalized().orthogonal() * (index - 1.5) * 22
			var point: Vector2 = start.lerp(end, minf(1.0, t + index * 0.08)) + offset
			BattleParticleArt.draw(self, BattleParticleArt.SPEED_STREAK, point,
				Vector2(minf(190, direction.length() * 0.4), 28), (1.0 - t) * 0.8, direction.angle(), tint)
	for particle_burst: Dictionary in _bursts:
		var t: float = particle_burst.time / particle_burst.duration
		var color: Color = particle_burst.color
		var center: Vector2 = particle_burst.center
		var size: float = particle_burst.size
		var texture: Texture2D = particle_burst.texture
		var tint: Color = color.lerp(Color.WHITE, 0.75)
		BattleParticleArt.draw(self, texture, center, Vector2.ONE * (85 + t * 35) * size,
			maxf(0, 1.0 - t * 1.8), -0.15, tint)
		for index: int in 8:
			var direction: Vector2 = Vector2.from_angle(index * TAU / 8 + 0.2)
			BattleParticleArt.draw(self, texture, center + direction * (15 + t * 95) * size,
				Vector2.ONE * (38 - t * 20) * size, 1.0 - t, direction.angle(), tint)


# --- Public ---

func burst(center: Vector2, color: Color, duration: float, size: float = 1.0,
		texture: Texture2D = BattleParticleArt.IMPACT) -> void:
	_bursts.append({"center": center, "color": color, "time": 0.0,
		"duration": maxf(duration, 0.001), "size": size, "texture": texture})
	set_process(true)
	queue_redraw()


func dash(start: Vector2, end: Vector2, duration: float, color: Color) -> void:
	_trails.append({"start": start, "end": end, "time": 0.0, "duration": maxf(duration, 0.001), "color": color})
	set_process(true)
	queue_redraw()


func cancel() -> void:
	_bursts.clear()
	_trails.clear()
	set_process(false)
	queue_redraw()
