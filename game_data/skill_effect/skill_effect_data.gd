class_name SkillEffectData extends BaseGameData

# --- Enums ---

# Числовые ID эффектов сохраняются; значение 8 не используется.
enum Kind { DAMAGE, HEAL, SHIELD, POISON, BURN, WEAKEN, FREEZE, REFLECT, MODIFY_STAT = 9, SUMMON, ADD_STAT, CLEANSE, FROST, CHARGE, VULNERABILITY, WATER_GUARD }
enum Target { OPPONENT, ALL_OPPONENTS, SELF, DISTRIBUTED_OPPONENTS, WEAKEST_OPPONENTS, PET, ALL_ALLIES, ALLY }
enum DamageType { PHYSICAL, MAGICAL }

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
## Необязательный значок действия без урона или изменения характеристик.
@export var icon_texture: Texture2D
@export var particle_scene: PackedScene
@export var particle_texture: Texture2D
## Скрывает описание, значок статуса и частицы, не меняя действие эффекта.
@export var hidden: bool = false
@export var kind: Kind = Kind.DAMAGE
@export var target: Target = Target.OPPONENT
## DAMAGE, POISON, BURN, REFLECT: множитель силы или интеллекта владельца.
@export_range(0.1, 100.0, 0.1) var damage_multiplier: float = 1.0
## HEAL: доля максимального здоровья получателя.
@export_range(0.0, 1.0, 0.01) var heal_fraction: float = 0.0
## SHIELD: защитные HP, которые расходуются раньше здоровья.
@export_range(0, 100) var shield_hp: int = 0
## MODIFY_STAT, WEAKEN: доля изменения силы, интеллекта или защиты; 0.2 = 20%.
@export_range(0.0, 1.0, 0.01) var stat_change_fraction: float = 0.0
## ADD_STAT: изменение силы, интеллекта или защиты в целых очках, не процентах.
@export_range(0, 100) var stat_change_points: int = 0
## -1 — постоянное изменение характеристики; положительное число — тики или заряды.
@export_range(-1, 100) var duration: int = 0
@export var damage_type: DamageType = DamageType.PHYSICAL
## Только значок: DEFAULT выбирает его по виду эффекта и типу урона.
@export var damage_symbol: Constants.DamageSymbol = Constants.DamageSymbol.DEFAULT
@export var modified_stat: Constants.CombatStat = Constants.CombatStat.NONE
@export_enum("Decrease:-1", "Increase:1") var modifier_sign: int = -1

@export_group("Частицы периодического урона", "tick_")
@export var tick_scene: PackedScene
@export var tick_texture: Texture2D
@export var tick_sfx: AudioStream = Constants.Sfx.HIT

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
	if is_periodic() or kind in [Kind.WEAKEN, Kind.FROST, Kind.CHARGE, Kind.VULNERABILITY, Kind.FREEZE]:
		return true
	return changes_stat() and modifier_sign < 0


func status_key() -> int:
	if changes_stat():
		return (200 if kind == Kind.ADD_STAT else 100) + int(modified_stat) * 2 + (1 if modifier_sign > 0 else 0)
	return int(kind)
