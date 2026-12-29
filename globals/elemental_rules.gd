class_name ElementalRules extends RefCounted

# --- State ---

static var frost: SkillEffectData = _mark(SkillEffectData.Kind.FROST, "Иней")
static var frozen: SkillEffectData = _mark(SkillEffectData.Kind.FREEZE, "Заморозка")
static var charge: SkillEffectData = _mark(SkillEffectData.Kind.CHARGE, "Заряд")
static var venom: SkillEffectData = _mark(SkillEffectData.Kind.VULNERABILITY, "Уязвимость")
static var water: SkillEffectData = _mark(SkillEffectData.Kind.WATER_GUARD, "Водная защита")
static var bubble: SkillEffectData = _bubble()
static var burn: SkillEffectData = _mark(SkillEffectData.Kind.BURN, "Горение")

# --- Public ---

static func apply_water(owner: BattleCombatantState, turn: int) -> int:
	if not owner.add_stack(water, Constants.WATER_LIMIT, turn):
		return 0
	owner.clear_mark(water.kind)
	return owner.gain_shield(bubble, turn)


static func chill(target: BattleCombatantState, turn: int) -> void:
	if target.status_turns(frozen.kind) == 0 and target.add_stack(frost, Constants.FROST_LIMIT, turn):
		target.clear_mark(frost.kind)
		target.apply_status(frozen, turn)


static func poison(target: BattleCombatantState, turn: int) -> void:
	target.add_stack(venom, Constants.VENOM_LIMIT, turn)

# --- Private ---

static func _mark(kind: SkillEffectData.Kind, title: String) -> SkillEffectData:
	var effect: SkillEffectData = SkillEffectData.new()
	effect.kind = kind
	effect.id = "element_" + SkillEffectData.Kind.keys()[SkillEffectData.Kind.values().find(kind)].to_lower()
	effect.display_name = title
	effect.duration = 1
	if kind == SkillEffectData.Kind.BURN:
		effect.damage_type = SkillEffectData.DamageType.MAGICAL
		effect.duration = 2
	return effect


static func _bubble() -> SkillEffectData:
	var effect: SkillEffectData = _mark(SkillEffectData.Kind.SHIELD, "Водяной пузырь")
	effect.shield_hp = Constants.BUBBLE_HP
	effect.particle_scene = preload("res://components/effects/particles/pulse_particles.tscn")
	effect.particle_texture = preload("res://assets/images/effects/particles/water_splash.png")
	return effect
