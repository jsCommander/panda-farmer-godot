class_name SkillBudget extends Resource

@export var damage_cost: float = 1.0
@export var healing_cost: float = 2.0
@export var shield_cost: float = 2.0
@export var hint_cost: float = 1.0
@export var freeze_cost: float = 2.0
@export var ricochet_cost: float = 1.3333333333
@export var reference_enemies: int = 3
@export var periodic_damage_cost: float = 1.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	for weight: float in [damage_cost, healing_cost, shield_cost, hint_cost, freeze_cost, ricochet_cost, periodic_damage_cost]:
		if not is_finite(weight) or weight <= 0:
			errors.append("Point costs must be positive and finite.")
	if reference_enemies != 3:
		errors.append("This balance model is calibrated for three enemies.")
	return errors


func cost(skill: SkillData) -> float:
	var damage: int = skill.target_damage + skill.area_damage * reference_enemies
	damage += skill.distributed_damage
	damage += skill.reflect_damage * skill.reflect_charges
	var periodic_damage: int = skill.burn_damage * skill.burn_turns + skill.poison_damage * skill.poison_turns
	if skill.ailments_hit_all:
		periodic_damage *= reference_enemies
	return damage * damage_cost + skill.healing * healing_cost + skill.shielding * shield_cost \
		+ skill.hints * hint_cost + skill.freeze_charges * freeze_cost + skill.ricochet_damage * ricochet_cost \
		+ periodic_damage * periodic_damage_cost
