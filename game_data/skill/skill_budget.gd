class_name SkillBudget extends Resource

# --- Exports ---

@export var damage_cost: float = 1.0
@export var healing_cost: float = 2.0
@export var shield_cost: float = 2.0
@export var hint_cost: float = 1.0
@export var freeze_cost: float = 2.0
@export var ricochet_cost: float = 1.3333333333
@export var reference_enemies: int = 3
@export var periodic_damage_cost: float = 1.0
@export var modifier_cost: float = 1.0
@export var summon_cost: float = 4.0
@export var reference_stat: float = 1.0


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	for weight: float in [damage_cost, healing_cost, shield_cost, hint_cost, freeze_cost, ricochet_cost, periodic_damage_cost, modifier_cost, summon_cost, reference_stat]:
		if not is_finite(weight) or weight <= 0:
			errors.append("Point costs must be positive and finite.")
	if reference_enemies != 3:
		errors.append("This balance model is calibrated for three enemies.")
	return errors


func cost(skill: SkillData) -> float:
	var total: float = 0.0
	for effect: SkillEffectData in skill.effects:
		if effect == null:
			continue
		var targets: int = reference_enemies if effect.target == SkillEffectData.Target.ALL_OPPONENTS else 1
		var power: float = effect.power + effect.scaling * reference_stat + effect.damage_per_debuff
		match effect.kind:
			SkillEffectData.Kind.DAMAGE:
				var weight: float = ricochet_cost if effect.target == SkillEffectData.Target.WEAKEST_OPPONENTS else damage_cost
				total += power * targets * weight
			SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN:
				total += power * effect.duration * targets * periodic_damage_cost
			SkillEffectData.Kind.HEAL:
				total += power * targets * healing_cost
			SkillEffectData.Kind.SHIELD:
				total += power * targets * shield_cost
			SkillEffectData.Kind.HINT:
				total += effect.duration * hint_cost
			SkillEffectData.Kind.FREEZE:
				total += effect.duration * freeze_cost
			SkillEffectData.Kind.REFLECT:
				total += power * effect.duration * damage_cost
			SkillEffectData.Kind.MODIFY_STAT:
				total += power * effect.duration * targets * modifier_cost
			SkillEffectData.Kind.SUMMON:
				total += summon_cost
	return total
