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

# --- Public ---

# Called only from the owning CanvasItem's _draw. No emitters, timers or live state.
static func draw(canvas: CanvasItem, texture: Texture2D, point: Vector2, dimensions: Vector2,
		alpha: float = 1.0, angle: float = 0.0, tint: Color = Color.WHITE) -> void:
	if alpha <= 0.0:
		return
	canvas.draw_set_transform(point, angle)
	canvas.draw_texture_rect(texture, Rect2(-dimensions * 0.5, dimensions), false,
		Color(tint, tint.a * clampf(alpha, 0.0, 1.0)))
	canvas.draw_set_transform(Vector2.ZERO)


static func for_visual(visual: Constants.SkillVisual) -> Texture2D:
	match visual:
		Constants.SkillVisual.LIGHTNING, Constants.SkillVisual.CHAIN:
			return LIGHTNING
		Constants.SkillVisual.FIREBALL, Constants.SkillVisual.METEOR:
			return FLAME
		Constants.SkillVisual.ICE:
			return ICE_SHARD
		Constants.SkillVisual.POISON:
			return POISON_BUBBLE
		Constants.SkillVisual.HEAL, Constants.SkillVisual.RENEWAL, Constants.SkillVisual.SHIELD:
			return HEAL_SPARKLE
		Constants.SkillVisual.THORNS:
			return THORN
		Constants.SkillVisual.DRAIN:
			return DRAIN_MOTE
	return IMPACT
