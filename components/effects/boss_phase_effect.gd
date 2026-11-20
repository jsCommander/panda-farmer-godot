class_name BossPhaseEffect extends Node2D

# --- State ---

var _particles: Array[ParticleEffect] = []

# --- Public ---

func transform_form(origin: Vector2, duration: float, particle: Texture2D = null) -> void:
	cancel()
	var texture: Texture2D = particle if particle != null else BattleParticleArt.HEAL_LEAF
	_orbit(origin, duration, texture, Vector2(170, 289), Vector2(-100, -170))
	BattleParticleArt.emit(self, _particles, texture, duration, 6,
		{&"pattern": Constants.ParticlePattern.LEAVES, &"origin": origin,
		&"dimensions": Vector2(34, 50), &"opacity": 0.85})


func summon(origin: Vector2, targets: Array[Vector2], duration: float, particle: Texture2D = null) -> void:
	cancel()
	var texture: Texture2D = particle if particle != null else BattleParticleArt.HEAL_LEAF
	_orbit(origin, duration, texture, Vector2(80, 136), Vector2.ZERO)
	for target: Vector2 in targets:
		BattleParticleArt.emit(self, _particles, texture, duration, 5,
			{&"pattern": Constants.ParticlePattern.FLOW, &"origin": origin, &"target": target,
			&"dimensions": Vector2.ONE * 48, &"travel_rate": 1.5, &"phase_lag": 0.07,
			&"arc_height": 100.0, &"spin": TAU})
		BattleParticleArt.emit(self, _particles, texture, duration, 7,
			{&"pattern": Constants.ParticlePattern.RING, &"origin": target,
			&"dimensions": Vector2.ONE * 48, &"radius": Vector2.ZERO,
			&"radius_growth": Vector2(75, 40), &"spin": 1.0})


func attack(origin: Vector2, target: Vector2, particle: Texture2D, duration: float, power: float) -> void:
	cancel()
	BattleParticleArt.emit(self, _particles, particle, duration, 7,
		{&"pattern": Constants.ParticlePattern.FLOW, &"origin": origin, &"target": target,
		&"dimensions": Vector2.ONE * (55 + power * 15), &"travel_rate": 1.4,
		&"phase_lag": 0.045, &"arc_spread": 14.0, &"angle_offset": (target - origin).angle() + PI * 0.25})


func cancel() -> void:
	BattleParticleArt.cancel(_particles)

# --- Private ---

func _orbit(origin: Vector2, duration: float, texture: Texture2D, radius: Vector2, growth: Vector2) -> void:
	BattleParticleArt.emit(self, _particles, texture, duration, 22,
		{&"pattern": Constants.ParticlePattern.RING, &"origin": origin,
		&"radius": radius, &"radius_growth": growth, &"spin": TAU * 0.65,
		&"dimensions": Vector2.ONE * 44, &"size_growth": Vector2.ONE * 24})
