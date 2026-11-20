class_name CombatEffect extends Node2D

# --- State ---

var _particles: Array[ParticleEffect] = []

# --- Public ---

func burst(center: Vector2, color: Color, duration: float, size: float = 1.0,
		texture: Texture2D = BattleParticleArt.IMPACT) -> void:
	BattleParticleArt.emit(self, _particles, texture, duration, 9,
		{&"pattern": Constants.ParticlePattern.IMPACT, &"origin": center,
		&"effect_scale": size, &"tint": color.lerp(Color.WHITE, 0.75)})


func dash(start: Vector2, end: Vector2, duration: float, color: Color) -> void:
	BattleParticleArt.emit(self, _particles, BattleParticleArt.SPEED_STREAK, duration, 4,
		{&"pattern": Constants.ParticlePattern.DASH, &"origin": start, &"target": end,
		&"tint": color.lerp(Color.WHITE, 0.65)})


func cancel() -> void:
	BattleParticleArt.cancel(_particles)
