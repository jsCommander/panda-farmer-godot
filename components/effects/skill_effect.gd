class_name SkillEffect extends Node2D

# --- Constants ---

const SHIELD: Texture2D = preload("res://assets/battle/icons/skills/shield.png")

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
	var alpha: float = sin(progress * PI)
	if _skill.slot != null and _skill.slot.kind == Constants.SkillKind.ULTIMATE:
		for index: int in 14:
			var direction: Vector2 = Vector2.from_angle(index * TAU / 14 + progress * 0.25)
			var point: Vector2 = Vector2(960, 740) + direction * Vector2(560, 180) * (0.6 + progress * 0.4)
			BattleParticleArt.draw(self, BattleParticleArt.for_visual(_skill.visual), point,
				Vector2.ONE * 54, alpha * 0.3, direction.angle())
	match _skill.visual:
		Constants.SkillVisual.LIGHTNING, Constants.SkillVisual.CHAIN:
			for target: Vector2 in _targets:
				var start: Vector2 = Vector2(target.x - 65, 270) if _skill.visual == Constants.SkillVisual.LIGHTNING else _origin
				_draw_bolt(start, target, alpha, progress)
		Constants.SkillVisual.FIREBALL, Constants.SkillVisual.METEOR:
			for target: Vector2 in _targets:
				var start: Vector2 = _origin if _skill.visual == Constants.SkillVisual.FIREBALL else target + Vector2(-250, -430)
				var direction: Vector2 = (target - start).normalized()
				var point: Vector2 = start.lerp(target, minf(1.0, progress / 0.45))
				for index: int in 6:
					var trail: Vector2 = point - direction * (index + 1) * 18
					BattleParticleArt.draw(self, BattleParticleArt.EMBER, trail, Vector2(38, 58),
						alpha * (1.0 - index / 6.0), direction.angle() + PI * 0.25)
				BattleParticleArt.draw(self, BattleParticleArt.FLAME, point, Vector2(100, 120), alpha, direction.angle() + PI * 0.5)
				if progress >= 0.45:
					_draw_scatter(BattleParticleArt.FLAME, target, (progress - 0.45) / 0.55, 8, 100, 64)
					BattleParticleArt.draw(self, BattleParticleArt.SMOKE, target + Vector2(0, -progress * 45),
						Vector2.ONE * 110, alpha * 0.35)
		Constants.SkillVisual.HEAL, Constants.SkillVisual.RENEWAL:
			for index: int in 8:
				var phase: float = fmod(progress + index / 8.0, 1.0)
				var point: Vector2 = _origin + Vector2(sin(index * 2.4) * 85, 60 - phase * 190)
				var texture: Texture2D = BattleParticleArt.HEAL_SPARKLE if index % 2 == 0 else BattleParticleArt.HEAL_LEAF
				BattleParticleArt.draw(self, texture, point, Vector2.ONE * 52, sin(phase * PI) * alpha, sin(phase * TAU) * 0.3)
		Constants.SkillVisual.SHIELD, Constants.SkillVisual.THORNS:
			BattleParticleArt.draw(self, SHIELD, _origin, Vector2.ONE * (130 + alpha * 20), alpha * 0.8)
			for index: int in 10:
				var direction: Vector2 = Vector2.from_angle(index * TAU / 10 + progress * 0.25)
				var thorn: bool = _skill.visual == Constants.SkillVisual.THORNS
				BattleParticleArt.draw(self, BattleParticleArt.THORN if thorn else BattleParticleArt.IMPACT,
					_origin + direction * (70 + alpha * 25), Vector2.ONE * 42, alpha,
					direction.angle() + PI * 0.25, Color.WHITE if thorn else Color(0.65, 0.9, 1.0))
		Constants.SkillVisual.ICE:
			for target: Vector2 in _targets:
				BattleParticleArt.draw(self, BattleParticleArt.FROST_PUFF, target, Vector2.ONE * 150, alpha * 0.5)
				BattleParticleArt.draw(self, BattleParticleArt.SNOWFLAKE, target, Vector2.ONE * 105, alpha, progress * 0.4)
				_draw_scatter(BattleParticleArt.ICE_SHARD, target, progress, 8, 100, 66)
		Constants.SkillVisual.DRAIN:
			for target: Vector2 in _targets:
				for index: int in 6:
					var phase: float = fmod(progress + index / 6.0, 1.0)
					var point: Vector2 = target.lerp(_origin, phase) + Vector2(0, -sin(phase * PI) * 60)
					BattleParticleArt.draw(self, BattleParticleArt.DRAIN_MOTE, point, Vector2.ONE * 42,
						alpha * sin(phase * PI), (_origin - target).angle() + PI * 0.5)
		Constants.SkillVisual.POISON:
			for target: Vector2 in _targets:
				var phase: float = minf(1.0, progress / 0.45)
				var point: Vector2 = _origin.lerp(target, phase) - Vector2(0, sin(phase * PI) * 100)
				BattleParticleArt.draw(self, BattleParticleArt.POISON_DROP, point, Vector2.ONE * 82, alpha)
				if progress >= 0.45:
					_draw_scatter(BattleParticleArt.POISON_BUBBLE, target, (progress - 0.45) / 0.55, 8, 100, 40)
					BattleParticleArt.draw(self, BattleParticleArt.TOXIC_PUFF, target + Vector2(0, -progress * 30),
						Vector2.ONE * 125, alpha * 0.55)

# --- Public ---

func play(skill: SkillData, origin: Vector2, targets: Array[Vector2], duration: float) -> void:
	_skill = skill
	_origin = origin
	_targets = targets.duplicate()
	_duration = maxf(duration, 0.001)
	_elapsed = 0.0
	show()
	set_process(true)
	queue_redraw()


func cancel() -> void:
	_skill = null
	_targets.clear()
	hide()
	set_process(false)
	queue_redraw()

# --- Private ---

func _draw_bolt(start: Vector2, end: Vector2, alpha: float, progress: float) -> void:
	var direction: Vector2 = end - start
	var count: int = maxi(2, ceili(direction.length() / 60.0))
	for index: int in count:
		var point: Vector2 = start.lerp(end, (index + 0.5) / count)
		point.x += sin(index * 8.0 + floor(progress * 18.0)) * 16
		BattleParticleArt.draw(self, BattleParticleArt.LIGHTNING, point, Vector2(46, 92),
			alpha, direction.angle() - PI * 0.5)
	BattleParticleArt.draw(self, BattleParticleArt.IMPACT, end, Vector2.ONE * (70 + progress * 40), alpha)


func _draw_scatter(texture: Texture2D, center: Vector2, progress: float,
		count: int, radius: float, size: float) -> void:
	for index: int in count:
		var direction: Vector2 = Vector2.from_angle(index * TAU / count + 0.2)
		var point: Vector2 = center + direction * (15 + progress * radius)
		BattleParticleArt.draw(self, texture, point, Vector2.ONE * size * (1.0 - progress * 0.5),
			sin(progress * PI), direction.angle() + PI * 0.25)
