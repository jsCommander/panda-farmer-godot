class_name StorySkills extends RefCounted

# --- Public ---

static func effect(kind: SkillEffectData.Kind, magnitude: float, duration: int = 0,
		target: SkillEffectData.Target = SkillEffectData.Target.OPPONENT) -> SkillEffectData:
	var result: SkillEffectData = SkillEffectData.new()
	result.kind = kind
	result.magnitude = magnitude
	result.duration = duration
	result.target = target
	return result


static func modifier(stat: Constants.CombatStat, magnitude: float, duration: int,
		target: SkillEffectData.Target = SkillEffectData.Target.PET) -> SkillEffectData:
	var result: SkillEffectData = effect(SkillEffectData.Kind.MODIFY_STAT, magnitude, duration, target)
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
	return skill("fixture_shield", [effect(SkillEffectData.Kind.SHIELD, 1.0, 0, SkillEffectData.Target.SELF)], "support")


static func pet_boost_attack(damage: float = 0.5, both_stats: bool = false) -> SkillData:
	var effects: Array[SkillEffectData] = [effect(SkillEffectData.Kind.DAMAGE, damage),
		modifier(Constants.CombatStat.STRENGTH, 0.5, 3)]
	if both_stats:
		effects.append(modifier(Constants.CombatStat.MAGIC, 0.3, 2))
	return skill("fixture_pet_boost", effects)


static func magic_guard() -> SkillData:
	return skill("fixture_magic_guard", [modifier(Constants.CombatStat.MAGIC_DEFENSE, 0.4, 4, SkillEffectData.Target.SELF),
		modifier(Constants.CombatStat.MAGIC, 0.2, 2, SkillEffectData.Target.SELF)], "support")


static func poison_volley() -> SkillData:
	return skill("fixture_poison_volley", [effect(SkillEffectData.Kind.DAMAGE, 0.2, 0, SkillEffectData.Target.ALL_OPPONENTS),
		effect(SkillEffectData.Kind.POISON, 0.2, 2, SkillEffectData.Target.ALL_OPPONENTS)])


static func lightning() -> SkillData:
	var hit: SkillEffectData = effect(SkillEffectData.Kind.DAMAGE, 2.0)
	hit.damage_type = SkillEffectData.DamageType.MAGICAL
	hit.damage_symbol = Constants.DamageSymbol.LIGHTNING
	var result: SkillData = skill("fixture_lightning", [hit])
	result.cast_scene = preload("res://components/effects/particles/lightning_particles.tscn")
	result.cast_texture = preload("res://assets/battle/effects/particles/lightning.png")
	return result


static func rally_summon() -> SkillData:
	var result: SkillData = preload("res://game_data/skill/forest/sprout.tres").duplicate() as SkillData
	result.pet = result.pet.duplicate() as PetData
	result.pet.actor = result.pet.actor.duplicate() as EnemyData
	var rally: SkillData = skill("fixture_rally", [modifier(Constants.CombatStat.STRENGTH, 0.5, 1, SkillEffectData.Target.ALL_ALLIES),
		modifier(Constants.CombatStat.MAGIC, 0.5, 1, SkillEffectData.Target.ALL_ALLIES)])
	rally.effects[0].particle_texture = preload("res://assets/battle/effects/particles/speed_streak.png")
	rally.slot = null
	rally.pet_attack = true
	rally.hit_scene = null
	rally.cast_scene = preload("res://components/effects/particles/rising_particles.tscn")
	rally.cast_texture = preload("res://assets/battle/effects/particles/speed_streak.png")
	result.pet.actor.skills = [rally]
	return result
