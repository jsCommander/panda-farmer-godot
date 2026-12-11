class_name StorySkills extends RefCounted

# --- Public ---

static func effect(kind: SkillEffectData.Kind, duration: int = 0,
		target: SkillEffectData.Target = SkillEffectData.Target.OPPONENT) -> SkillEffectData:
	var result: SkillEffectData = SkillEffectData.new()
	result.id = "fixture_effect_" + str(kind)
	result.display_name = "Fixture effect"
	result.kind = kind
	result.duration = duration
	result.target = target
	return result


static func damage(multiplier: float, kind: SkillEffectData.Kind = SkillEffectData.Kind.DAMAGE,
		duration: int = 0, target: SkillEffectData.Target = SkillEffectData.Target.OPPONENT,
		damage_type: SkillEffectData.DamageType = SkillEffectData.DamageType.PHYSICAL) -> SkillEffectData:
	var result: SkillEffectData = effect(kind, duration, target)
	result.damage_multiplier = multiplier
	result.damage_type = damage_type
	return result


static func healing(fraction: float, target: SkillEffectData.Target) -> SkillEffectData:
	var result: SkillEffectData = effect(SkillEffectData.Kind.HEAL, 0, target)
	result.heal_fraction = fraction
	return result


static func shield_effect(hp: int, target: SkillEffectData.Target) -> SkillEffectData:
	var result: SkillEffectData = effect(SkillEffectData.Kind.SHIELD, 0, target)
	result.shield_hp = hp
	return result


static func stat_change(fraction: float, duration: int, target: SkillEffectData.Target,
		kind: SkillEffectData.Kind = SkillEffectData.Kind.MODIFY_STAT) -> SkillEffectData:
	var result: SkillEffectData = effect(kind, duration, target)
	result.stat_change_fraction = fraction
	return result


static func stat_addition(points: int, duration: int, target: SkillEffectData.Target) -> SkillEffectData:
	var result: SkillEffectData = effect(SkillEffectData.Kind.ADD_STAT, duration, target)
	result.stat_change_points = points
	return result


static func modifier(stat: Constants.CombatStat, fraction: float, duration: int,
		target: SkillEffectData.Target = SkillEffectData.Target.PET) -> SkillEffectData:
	var result: SkillEffectData = stat_change(fraction, duration, target)
	result.modified_stat = stat
	result.modifier_sign = 1
	result.particle_scene = preload("res://components/effects/particles/rising_particles.tscn")
	result.particle_texture = preload("res://assets/battle/effects/particles/arcane_spark.png")
	return result


static func skill(id: String, effects: Array[SkillEffectData], slot: String = "attack") -> SkillData:
	var result: SkillData = preload("res://game_data/skill/forest/heavy_root.tres").duplicate() as SkillData
	result.id = id
	result.display_name = id
	result.effects = effects
	result.slot = preload("res://game_data/player/player.tres").skill_slot(slot)
	result.cast_scene = null
	result.after_hit_scene = null
	result.ranged = true
	return result


static func shield() -> SkillData:
	return skill("fixture_shield", [shield_effect(1, SkillEffectData.Target.SELF)], "support")


static func pet_boost_attack(damage: float = 0.5, both_stats: bool = false) -> SkillData:
	var effects: Array[SkillEffectData] = [StorySkills.damage(damage),
		modifier(Constants.CombatStat.STRENGTH, 0.5, 3)]
	if both_stats:
		effects.append(modifier(Constants.CombatStat.MAGIC, 0.3, 2))
	return skill("fixture_pet_boost", effects)


static func magic_guard() -> SkillData:
	return skill("fixture_magic_guard", [modifier(Constants.CombatStat.MAGIC_DEFENSE, 0.4, 4, SkillEffectData.Target.SELF),
		modifier(Constants.CombatStat.MAGIC, 0.2, 2, SkillEffectData.Target.SELF)], "support")


static func poison_volley() -> SkillData:
	return skill("fixture_poison_volley", [damage(0.2, SkillEffectData.Kind.DAMAGE, 0, SkillEffectData.Target.ALL_OPPONENTS),
		damage(0.2, SkillEffectData.Kind.POISON, 2, SkillEffectData.Target.ALL_OPPONENTS)])


static func lightning() -> SkillData:
	var hit: SkillEffectData = damage(2.0)
	hit.damage_type = SkillEffectData.DamageType.MAGICAL
	hit.damage_symbol = Constants.DamageSymbol.LIGHTNING
	var result: SkillData = skill("fixture_lightning", [hit])
	result.cast_scene = preload("res://components/effects/particles/lightning_particles.tscn")
	result.cast_texture = preload("res://assets/battle/effects/particles/lightning.png")
	result.cast_forward_degrees = 123.0
	return result


static func rally_summon() -> SkillData:
	var result: SkillData = preload("res://game_data/skill/forest/sprout.tres").duplicate() as SkillData
	result.pet = result.pet.duplicate() as PetData
	result.pet.actor = result.pet.actor.duplicate() as EnemyData
	var rally: SkillData = skill("fixture_rally", [modifier(Constants.CombatStat.STRENGTH, 0.5, 1, SkillEffectData.Target.ALL_ALLIES),
		modifier(Constants.CombatStat.MAGIC, 0.5, 1, SkillEffectData.Target.ALL_ALLIES)])
	rally.effects[0].particle_texture = preload("res://assets/battle/effects/particles/speed_streak.png")
	rally.slot = null
	rally.hit_scene = null
	rally.cast_scene = preload("res://components/effects/particles/rising_particles.tscn")
	rally.cast_texture = preload("res://assets/battle/effects/particles/speed_streak.png")
	result.pet.actor.skills = [rally]
	return result
