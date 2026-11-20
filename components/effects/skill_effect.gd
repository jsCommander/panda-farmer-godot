class_name SkillEffect extends Node2D

# --- Constants ---

const SHIELD: Texture2D = preload("res://assets/battle/icons/skills/shield.png")

# --- State ---

var _particles: Array[ParticleEffect] = []

# --- Public ---

func play(skill: SkillData, origin: Vector2, targets: Array[Vector2], duration: float) -> void:
	cancel()
	if skill.slot != null and skill.slot.kind == Constants.SkillKind.ULTIMATE:
		BattleParticleArt.emit(self, _particles, BattleParticleArt.for_effect_type(skill.effect_type), duration, 14,
			{&"pattern": Constants.ParticlePattern.RING, &"origin": Vector2(960, 740),
			&"radius": Vector2(336, 108), &"radius_growth": Vector2(224, 72), &"spin": 0.25,
			&"dimensions": Vector2.ONE * 54, &"opacity": 0.3})
	match skill.effect_type:
		Constants.SkillEffectType.LIGHTNING, Constants.SkillEffectType.CHAIN:
			for target: Vector2 in targets:
				var start: Vector2 = Vector2(target.x - 65, 270) if skill.effect_type == Constants.SkillEffectType.LIGHTNING else origin
				BattleParticleArt.emit(self, _particles, BattleParticleArt.LIGHTNING, duration, maxi(2, ceili(start.distance_to(target) / 60.0)),
					{&"pattern": Constants.ParticlePattern.BOLT, &"origin": start, &"target": target,
					&"dimensions": Vector2(46, 92), &"angle_offset": -PI * 0.5})
				_sprite(BattleParticleArt.IMPACT, target, duration, Vector2.ONE * 70,
					{&"size_growth": Vector2.ONE * 40})
		Constants.SkillEffectType.FIREBALL, Constants.SkillEffectType.METEOR:
			for target: Vector2 in targets:
				var start: Vector2 = origin if skill.effect_type == Constants.SkillEffectType.FIREBALL else target + Vector2(-250, -430)
				BattleParticleArt.emit(self, _particles, BattleParticleArt.EMBER, duration, 6,
					{&"pattern": Constants.ParticlePattern.PROJECTILE, &"origin": start, &"target": target,
					&"dimensions": Vector2(38, 58), &"trail_spacing": 18.0, &"angle_offset": PI * 0.25})
				BattleParticleArt.emit(self, _particles, BattleParticleArt.FLAME, duration, 1,
					{&"pattern": Constants.ParticlePattern.PROJECTILE, &"origin": start, &"target": target,
					&"dimensions": Vector2(100, 120), &"angle_offset": PI * 0.5})
				_scatter(BattleParticleArt.FLAME, target, duration, 64, 0.45)
				_sprite(BattleParticleArt.SMOKE, target, duration, Vector2.ONE * 110,
					{&"start_fraction": 0.45, &"drift": Vector2(0, -45), &"opacity": 0.35})
		Constants.SkillEffectType.HEAL, Constants.SkillEffectType.RENEWAL:
			for index: int in 2:
				BattleParticleArt.emit(self, _particles,
					BattleParticleArt.HEAL_SPARKLE if index == 0 else BattleParticleArt.HEAL_LEAF, duration, 4,
					{&"pattern": Constants.ParticlePattern.RISE, &"origin": origin,
					&"dimensions": Vector2.ONE * 52, &"index_offset": float(index), &"index_step": 2.0})
		Constants.SkillEffectType.SHIELD, Constants.SkillEffectType.THORNS:
			_sprite(SHIELD, origin, duration, Vector2.ONE * 130,
				{&"pulse_growth": Vector2.ONE * 20, &"opacity": 0.8})
			var thorn: bool = skill.effect_type == Constants.SkillEffectType.THORNS
			BattleParticleArt.emit(self, _particles, BattleParticleArt.THORN if thorn else BattleParticleArt.IMPACT, duration, 10,
				{&"pattern": Constants.ParticlePattern.RING, &"origin": origin,
				&"dimensions": Vector2.ONE * 42, &"radius": Vector2.ONE * 70,
				&"radius_pulse": Vector2.ONE * 25, &"spin": 0.25, &"angle_offset": PI * 0.25,
				&"tint": Color.WHITE if thorn else Color(0.65, 0.9, 1.0)})
		Constants.SkillEffectType.ICE:
			for target: Vector2 in targets:
				_sprite(BattleParticleArt.FROST_PUFF, target, duration, Vector2.ONE * 150, {&"opacity": 0.5})
				_sprite(BattleParticleArt.SNOWFLAKE, target, duration, Vector2.ONE * 105, {&"spin": 0.4})
				_scatter(BattleParticleArt.ICE_SHARD, target, duration, 66)
		Constants.SkillEffectType.DRAIN:
			for target: Vector2 in targets:
				BattleParticleArt.emit(self, _particles, BattleParticleArt.DRAIN_MOTE, duration, 6,
					{&"pattern": Constants.ParticlePattern.FLOW, &"origin": target, &"target": origin,
					&"dimensions": Vector2.ONE * 42, &"phase_loop": true, &"phase_fade": true,
					&"phase_lag": -1.0 / 6.0, &"arc_height": 60.0, &"angle_offset": (origin - target).angle() + PI * 0.5})
		Constants.SkillEffectType.POISON:
			for target: Vector2 in targets:
				BattleParticleArt.emit(self, _particles, BattleParticleArt.POISON_DROP, duration, 1,
					{&"pattern": Constants.ParticlePattern.PROJECTILE, &"origin": origin, &"target": target,
					&"dimensions": Vector2.ONE * 82, &"arc_height": 100.0, &"angle_offset": -(target - origin).angle()})
				_scatter(BattleParticleArt.POISON_BUBBLE, target, duration, 40, 0.45)
				_sprite(BattleParticleArt.TOXIC_PUFF, target, duration, Vector2.ONE * 125,
					{&"start_fraction": 0.45, &"drift": Vector2(0, -30), &"opacity": 0.55})


func cancel() -> void:
	BattleParticleArt.cancel(_particles)

# --- Private ---

func _sprite(texture: Texture2D, origin: Vector2, duration: float, dimensions: Vector2,
		parameters: Dictionary[StringName, Variant]) -> void:
	parameters[&"pattern"] = Constants.ParticlePattern.SPRITE
	parameters[&"origin"] = origin
	parameters[&"dimensions"] = dimensions
	BattleParticleArt.emit(self, _particles, texture, duration, 1, parameters)


func _scatter(texture: Texture2D, origin: Vector2, duration: float, size: float, start: float = 0.0) -> void:
	BattleParticleArt.emit(self, _particles, texture, duration, 8,
		{&"pattern": Constants.ParticlePattern.SCATTER, &"origin": origin,
		&"dimensions": Vector2.ONE * size, &"radius": Vector2.ONE * 100,
		&"start_fraction": start, &"angle_offset": PI * 0.25})
