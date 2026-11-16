class_name SkillData extends BaseGameData

@export var display_name: String
@export_multiline var description: String
@export var icon: String
@export var icon_texture: Texture2D
@export var color: Color = Color.WHITE
@export var visual: Constants.SkillVisual
@export var slot: SkillSlotData
@export_range(0, 10000) var price: int = 0
@export_range(0, 12) var required_stars: int = 0
@export_range(0, 20) var target_damage: int = 0
@export_range(0, 20) var area_damage: int = 0
@export_range(0, 10) var healing: int = 0
@export_range(0, 10) var shielding: int = 0
@export_range(0, 20) var distributed_damage: int = 0
@export_range(0, 20) var ricochet_damage: int = 0
@export_range(0, 10) var hints: int = 0
@export_range(0, 10) var freeze_charges: int = 0
@export_range(0, 10) var reflect_damage: int = 0
@export_range(0, 10) var reflect_charges: int = 0
@export_range(0, 10) var burn_damage: int = 0
@export_range(0, 10) var burn_turns: int = 0
@export_range(0, 10) var poison_damage: int = 0
@export_range(0, 10) var poison_turns: int = 0
@export var ailments_hit_all: bool = false


func point_cost() -> float:
	return slot.balance.cost(self) if slot != null and slot.balance != null else 0.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty():
		errors.append("Skill requires an id and name.")
	for value: int in [target_damage, area_damage, healing, shielding, distributed_damage,
			ricochet_damage, hints, freeze_charges, reflect_damage, reflect_charges,
			burn_damage, burn_turns, poison_damage, poison_turns, price, required_stars]:
		if value < 0:
			errors.append("Skill values cannot be negative.")
	if slot == null:
		errors.append("Skill requires a typed slot.")
		return errors
	errors.append_array(slot.validate())
	if not is_equal_approx(point_cost(), slot.power_budget):
		errors.append("%s costs %.1f points; slot budget is %.1f." % [id, point_cost(), slot.power_budget])
	if slot.kind == Constants.SkillKind.SUPPORT and target_damage + area_damage + distributed_damage + ricochet_damage + reflect_damage + burn_damage + poison_damage > 0:
		errors.append("Support cannot deal damage.")
	if slot.kind == Constants.SkillKind.ATTACK and target_damage + distributed_damage + ricochet_damage + area_damage + burn_damage + poison_damage <= 0:
		errors.append("Attack requires damage.")
	if (reflect_damage > 0) != (reflect_charges > 0):
		errors.append("Reflection needs both damage and charges.")
	if (burn_damage > 0) != (burn_turns > 0) or (poison_damage > 0) != (poison_turns > 0):
		errors.append("Damage-over-time effects need both damage and duration.")
	return errors
