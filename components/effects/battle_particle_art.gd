class_name BattleParticleArt extends RefCounted

# --- Constants ---

const FLAME: Texture2D = preload("res://assets/battle/effects/particles/flame.png")
const EMBER: Texture2D = preload("res://assets/battle/effects/particles/ember.png")
const SMOKE: Texture2D = preload("res://assets/battle/effects/particles/smoke.png")
const IMPACT: Texture2D = preload("res://assets/battle/effects/particles/impact.png")
const POISON_DROP: Texture2D = preload("res://assets/battle/effects/particles/poison_drop.png")
const POISON_BUBBLE: Texture2D = preload("res://assets/battle/effects/particles/poison_bubble.png")
const TOXIC_PUFF: Texture2D = preload("res://assets/battle/effects/particles/toxic_puff.png")
const THORN: Texture2D = preload("res://assets/battle/effects/particles/thorn.png")
const ICE_SHARD: Texture2D = preload("res://assets/battle/effects/particles/ice_shard.png")
const SNOWFLAKE: Texture2D = preload("res://assets/battle/effects/particles/snowflake.png")
const FROST_PUFF: Texture2D = preload("res://assets/battle/effects/particles/frost_puff.png")
const LIGHTNING: Texture2D = preload("res://assets/battle/effects/particles/lightning.png")
const HEAL_SPARKLE: Texture2D = preload("res://assets/battle/effects/particles/heal_sparkle.png")
const HEAL_LEAF: Texture2D = preload("res://assets/battle/effects/particles/heal_leaf.png")
const DRAIN_MOTE: Texture2D = preload("res://assets/battle/effects/particles/drain_mote.png")
const SPEED_STREAK: Texture2D = preload("res://assets/battle/effects/particles/speed_streak.png")
const TRAJECTORY_SCENE: String = "res://components/effects/particles/trajectory_particles.tscn"

# --- Public ---

static func emit(context: Node2D, active: Array[ParticleEffect], texture: Texture2D,
		duration: float, count: int, parameters: Dictionary[StringName, Variant]) -> ParticleEffect:
	var level: Node2D = context.get_tree().get_first_node_in_group("level") as Node2D
	if level == null:
		return null
	var scene: PackedScene = load(TRAJECTORY_SCENE) as PackedScene
	var particles: ParticleEffect = scene.instantiate() as ParticleEffect
	particles.configure(texture, maxf(duration, 0.001), count, parameters)
	particles.transform = level.global_transform.affine_inverse() * context.global_transform
	particles.z_index = context.z_index
	active.append(particles)
	particles.tree_exited.connect(func() -> void: active.erase(particles))
	level.add_child(particles)
	return particles


static func cancel(active: Array[ParticleEffect]) -> void:
	for particles: ParticleEffect in active:
		if is_instance_valid(particles):
			particles.queue_free()
	active.clear()


static func for_effect_type(effect_type: Constants.SkillEffectType) -> Texture2D:
	match effect_type:
		Constants.SkillEffectType.LIGHTNING, Constants.SkillEffectType.CHAIN:
			return LIGHTNING
		Constants.SkillEffectType.FIREBALL, Constants.SkillEffectType.METEOR:
			return FLAME
		Constants.SkillEffectType.ICE:
			return ICE_SHARD
		Constants.SkillEffectType.POISON:
			return POISON_BUBBLE
		Constants.SkillEffectType.HEAL, Constants.SkillEffectType.RENEWAL, Constants.SkillEffectType.SHIELD:
			return HEAL_SPARKLE
		Constants.SkillEffectType.THORNS:
			return THORN
		Constants.SkillEffectType.DRAIN:
			return DRAIN_MOTE
	return IMPACT
