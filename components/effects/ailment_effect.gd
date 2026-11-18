class_name AilmentEffect extends Node2D

# --- State ---

# Persistent body visuals only. Turns/damage are owned by BattleSession, not a timer.
var _burning: bool = false
var _poisoned: bool = false
var _frozen: bool = false
var _time: float = 0.0
var _poison_particle: Texture2D = BattleParticleArt.POISON_BUBBLE
var _poison_ambient: Texture2D = BattleParticleArt.TOXIC_PUFF


# --- Lifecycle ---

func _ready() -> void:
	clear()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if _frozen:
		for index: int in 6:
			var direction: Vector2 = Vector2.from_angle(index * TAU / 6 + 0.3)
			BattleParticleArt.draw(self, BattleParticleArt.ICE_SHARD, direction * Vector2(72, 80),
				Vector2(62, 86), 0.85, direction.angle() + PI * 0.25)
		for index: int in 3:
			var phase: float = fmod(_time * 0.35 + index / 3.0, 1.0)
			var point: Vector2 = Vector2(sin(index * 3.5) * 85, 60 - phase * 155)
			BattleParticleArt.draw(self, BattleParticleArt.SNOWFLAKE, point, Vector2.ONE * 36,
				0.35 + sin(phase * PI) * 0.5, _time * 0.15)
		BattleParticleArt.draw(self, BattleParticleArt.FROST_PUFF, Vector2(0, 65), Vector2(160, 60), 0.4)
	if _poisoned:
		for index: int in 7:
			var phase: float = fmod(_time * 0.65 + index / 7.0, 1.0)
			var point: Vector2 = Vector2(sin(index * 4.2 + _time) * 67, 75 - phase * 155)
			BattleParticleArt.draw(self, _poison_particle, point,
				Vector2.ONE * (24 + sin(index + _time * 2) * 6), sin(phase * PI) * 0.85)
		for index: int in 2:
			var phase: float = fmod(_time * 0.3 + index * 0.5, 1.0)
			BattleParticleArt.draw(self, _poison_ambient, Vector2((index * 2 - 1) * 45, 50 - phase * 120),
				Vector2.ONE * 78, sin(phase * PI) * 0.35)
	if _burning:
		for index: int in 5:
			var base: Vector2 = Vector2((index - 2) * 33 + sin(_time * 7 + index) * 5, 72)
			var height: float = 48 + sin(_time * 9 + index * 2) * 18
			BattleParticleArt.draw(self, BattleParticleArt.FLAME, base - Vector2(0, height * 0.5),
				Vector2(46, height * 1.5), 0.9, sin(_time * 3 + index) * 0.1)
		for index: int in 4:
			var phase: float = fmod(_time * 0.8 + index * 0.25, 1.0)
			BattleParticleArt.draw(self, BattleParticleArt.EMBER, Vector2(sin(index * 3 + _time) * 60, 65 - phase * 155),
				Vector2(16, 26), sin(phase * PI), sin(index + _time) * 0.5)

# --- Public ---

func display(burn_turns: int, poison_turns: int, freeze_charges: int, poison_particle: Texture2D = null) -> void:
	_poison_particle = poison_particle if poison_particle != null else BattleParticleArt.POISON_BUBBLE
	_poison_ambient = poison_particle if poison_particle != null else BattleParticleArt.TOXIC_PUFF
	_burning = burn_turns > 0
	_poisoned = poison_turns > 0
	_frozen = freeze_charges > 0
	visible = _burning or _poisoned or _frozen
	set_process(visible)
	queue_redraw()


func clear() -> void:
	_time = 0.0
	display(0, 0, 0)
