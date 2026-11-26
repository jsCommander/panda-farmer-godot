class_name SkillEffectData extends BaseGameData

# --- Enums ---

enum Kind { DAMAGE, HEAL, SHIELD, POISON, BURN, WEAKEN, FREEZE, REFLECT, HINT, MODIFY_STAT, SUMMON, ADD_STAT }
enum Target { OPPONENT, ALL_OPPONENTS, SELF, DISTRIBUTED_OPPONENTS, WEAKEST_OPPONENTS, PET, ALL_ALLIES, ALLY }
enum DamageType { PHYSICAL, MAGICAL }

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
## Optional action icon for non-damage, non-stat effects.
@export var icon_texture: Texture2D
@export var particle_scene: PackedScene
@export var particle_texture: Texture2D
@export var particles_on_opponents: bool = false
## Hide effect details, status badges and particles without changing its mechanics.
@export var hidden: bool = false
@export var kind: Kind = Kind.DAMAGE
@export var target: Target = Target.OPPONENT
## Damage multiplier, recipient max-HP fraction, percentage/flat modifier or shield count.
@export_range(0.1, 100.0, 0.1) var magnitude: float = 1.0
## -1 is a permanent stat effect; positive values count turns or charges.
@export_range(-1, 100) var duration: int = 0
@export var damage_type: DamageType = DamageType.PHYSICAL
## Presentation only; DEFAULT uses the effect kind and physical/magical calculation.
@export var damage_symbol: Constants.DamageSymbol = Constants.DamageSymbol.DEFAULT
@export var modified_stat: Constants.CombatStat = Constants.CombatStat.NONE
@export_enum("Decrease:-1", "Increase:1") var modifier_sign: int = -1

@export_group("Periodic damage particles", "tick_")
@export var tick_scene: PackedScene
@export var tick_texture: Texture2D
@export var tick_sfx: Constants.Sfx = Constants.Sfx.HIT

# --- Public ---

func deals_damage() -> bool:
	return kind in [Kind.DAMAGE, Kind.POISON, Kind.BURN, Kind.REFLECT]


func is_periodic() -> bool:
	return kind in [Kind.POISON, Kind.BURN]


func resolved_damage_symbol() -> Constants.DamageSymbol:
	if damage_symbol != Constants.DamageSymbol.DEFAULT:
		return damage_symbol
	if kind == Kind.POISON:
		return Constants.DamageSymbol.POISON
	if kind == Kind.BURN:
		return Constants.DamageSymbol.FIRE
	return Constants.DamageSymbol.MAGICAL if damage_type == DamageType.MAGICAL else Constants.DamageSymbol.PHYSICAL


func is_mass() -> bool:
	return target in [Target.ALL_OPPONENTS, Target.ALL_ALLIES]


func changes_stat() -> bool:
	return kind in [Kind.MODIFY_STAT, Kind.ADD_STAT, Kind.WEAKEN]


func is_debuff() -> bool:
	if is_periodic() or kind == Kind.WEAKEN:
		return true
	return changes_stat() and modifier_sign < 0


func status_key() -> int:
	if changes_stat():
		return (200 if kind == Kind.ADD_STAT else 100) + int(modified_stat) * 2 + (1 if modifier_sign > 0 else 0)
	return int(kind) + int(damage_type) * 1000


func parameter_id() -> String:
	var scope: String = "mass_" if is_mass() else "single_"
	var damage: String = "physical" if damage_type == DamageType.PHYSICAL else "magical"
	match kind:
		Kind.DAMAGE:
			return scope + damage + "_damage"
		Kind.POISON, Kind.BURN:
			return scope + "periodic_" + damage + "_damage"
		Kind.HEAL:
			return scope + "heal"
		Kind.MODIFY_STAT, Kind.WEAKEN:
			return scope + ("debuff" if is_debuff() else "buff")
		Kind.REFLECT:
			return damage + "_reflect"
		Kind.SHIELD:
			return "shield"
		Kind.FREEZE:
			return "freeze"
		Kind.HINT:
			return "hint"
		Kind.SUMMON:
			return "summon"
	return ""


func pricing_key() -> String:
	# Poison and bleeding with identical recipients/type are one periodic purchase.
	var attribute: int = modified_stat if changes_stat() else Constants.CombatStat.NONE
	var sign: int = modifier_sign if changes_stat() else 0
	return "%s:%d:%d:%d" % [parameter_id(), target, attribute, sign]


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty():
		errors.append("Effect requires an id and name.")
	if not Kind.values().has(kind) or not Target.values().has(target) or not DamageType.values().has(damage_type):
		errors.append("Invalid effect kind, target or damage type: " + id)
	if not Constants.DamageSymbol.values().has(damage_symbol):
		errors.append("Invalid damage symbol: " + id)
	if not Constants.Sfx.values().has(tick_sfx):
		errors.append("Invalid periodic sound: " + id)
	if tick_scene != null and not is_periodic():
		errors.append("Only periodic damage can have tick particles: " + id)
	if damage_symbol != Constants.DamageSymbol.DEFAULT and not deals_damage():
		errors.append("Only damage effects can have a damage symbol: " + id)
	if not is_finite(magnitude) or magnitude <= 0.0 or not is_equal_approx(magnitude * 10.0, roundf(magnitude * 10.0)) or duration < -1:
		errors.append("Effect needs a positive magnitude in 0.1 steps: " + id)
	if target in [Target.DISTRIBUTED_OPPONENTS, Target.WEAKEST_OPPONENTS]:
		errors.append("Distributed and spillover damage are not supported: " + id)
	if kind in [Kind.POISON, Kind.BURN, Kind.WEAKEN, Kind.FREEZE, Kind.REFLECT, Kind.HINT, Kind.MODIFY_STAT, Kind.ADD_STAT] and duration == 0:
		errors.append("Lasting effects need a duration: " + id)
	if duration == -1 and not changes_stat():
		errors.append("Only stat effects can be permanent: " + id)
	if kind in [Kind.SHIELD, Kind.SUMMON, Kind.FREEZE, Kind.REFLECT, Kind.HINT] and target != Target.SELF:
		errors.append("This effect must target the caster: " + id)
	if changes_stat() and (modified_stat == Constants.CombatStat.NONE
			or not Constants.CombatStat.values().has(modified_stat) or modifier_sign not in [-1, 1]):
		errors.append("Stat modifier requires strength, intellect or a defense, with sign -1 or +1: " + id)
	if kind in [Kind.MODIFY_STAT, Kind.WEAKEN] and magnitude > Constants.MAX_STAT_MODIFIER:
		errors.append("Percentage modifiers cannot exceed 50%: " + id)
	if kind == Kind.WEAKEN and modifier_sign != -1:
		errors.append("Weakening must decrease its chosen stat: " + id)
	if kind == Kind.ADD_STAT and (modified_stat not in [Constants.CombatStat.STRENGTH, Constants.CombatStat.MAGIC,
			Constants.CombatStat.PHYSICAL_DEFENSE, Constants.CombatStat.MAGIC_DEFENSE]
			or not is_equal_approx(magnitude, roundf(magnitude))):
		errors.append("Flat bonuses require a base stat and a whole magnitude: " + id)
	if kind == Kind.HEAL and magnitude > 1.0:
		errors.append("Healing cannot exceed 100% max HP: " + id)
	if kind in [Kind.SHIELD, Kind.SUMMON] and not is_equal_approx(magnitude, roundf(magnitude)):
		errors.append("Shield and summon counts must be whole: " + id)
	if kind == Kind.SUMMON and magnitude != 1.0:
		errors.append("Only one pet can be summoned: " + id)
	return errors
