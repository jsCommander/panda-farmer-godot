class_name BossPhaseEffect extends Node2D

# --- State ---

var _elapsed: float = 0.0
var _duration: float = 1.0
var _origin: Vector2
var _targets: Array[Vector2] = []
var _particle: Texture2D
var _transforming: bool = false
var _attacking: bool = false
var _power: float = 1.0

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
	var progress: float = clampf(_elapsed / _duration, 0.0, 1.0)
	var alpha: float = sin(progress * PI)
	if _attacking:
		var target: Vector2 = _targets[0]
		for index: int in 7:
			var phase: float = clampf(progress * 1.4 - index * 0.045, 0.0, 1.0)
			var point: Vector2 = _origin.lerp(target, phase) + Vector2(0, sin(phase * PI) * (index - 3) * 14)
			BattleParticleArt.draw(self, _particle, point, Vector2.ONE * (55 + _power * 15), alpha,
				(target - _origin).angle() + PI * 0.25)
		return
	for index: int in 22:
		var angle: float = index * TAU / 22 + progress * TAU * 0.65
		var radius: float = (170 - progress * 100) if _transforming else 80
		var point: Vector2 = _origin + Vector2.from_angle(angle) * Vector2(radius, radius * 1.7)
		BattleParticleArt.draw(self, _particle,
			point, Vector2.ONE * (44 + progress * 24), alpha, angle)
	if _transforming:
		# Leaves rise from the roots; no hit, poison-cloud or magic-mote artwork.
		for index: int in 6:
			var phase: float = fmod(progress * 1.3 + index / 6.0, 1.0)
			var point: Vector2 = _origin + Vector2(sin(phase * TAU + index) * 65, 150 - phase * 330)
			BattleParticleArt.draw(self, _particle, point, Vector2(34, 50),
				sin(phase * PI) * alpha * 0.85, phase * TAU + index)
	else:
		for target: Vector2 in _targets:
			for index: int in 5:
				var phase: float = clampf(progress * 1.5 - index * 0.07, 0.0, 1.0)
				var point: Vector2 = _origin.lerp(target, phase) - Vector2(0, sin(phase * PI) * 100)
				BattleParticleArt.draw(self, _particle, point, Vector2.ONE * 48, alpha, phase * TAU)
			for index: int in 7:
				var angle: float = index * TAU / 7 + progress
				var point: Vector2 = target + Vector2.from_angle(angle) * Vector2(75, 40) * progress
				BattleParticleArt.draw(self, _particle, point, Vector2.ONE * 48, alpha, angle)

# --- Public ---

func transform_form(origin: Vector2, duration: float, particle: Texture2D = null) -> void:
	_begin(origin, [], duration)
	_particle = particle if particle != null else BattleParticleArt.HEAL_LEAF
	_transforming = true


func summon(origin: Vector2, targets: Array[Vector2], duration: float, particle: Texture2D = null) -> void:
	_begin(origin, targets, duration)
	_particle = particle if particle != null else BattleParticleArt.HEAL_LEAF


func attack(origin: Vector2, target: Vector2, particle: Texture2D, duration: float, power: float) -> void:
	_begin(origin, [target], duration)
	_particle = particle
	_power = power
	_attacking = true


func cancel() -> void:
	_targets.clear()
	set_process(false)
	hide()
	queue_redraw()

# --- Private ---

func _begin(origin: Vector2, targets: Array[Vector2], duration: float) -> void:
	_origin = origin
	_targets = targets.duplicate()
	_duration = maxf(0.001, duration)
	_elapsed = 0.0
	_transforming = false
	_attacking = false
	show()
	set_process(true)
	queue_redraw()
