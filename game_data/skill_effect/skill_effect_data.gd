class_name SkillEffectData extends BaseGameData

# --- Enums ---

enum Kind { DAMAGE, HEAL, SHIELD, POISON, BURN, WEAKEN, FREEZE, REFLECT, HINT }
enum Target { OPPONENT, ALL_OPPONENTS, SELF, DISTRIBUTED_OPPONENTS, WEAKEST_OPPONENTS }

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var icon_texture: Texture2D
@export var kind: Kind = Kind.DAMAGE
## Кому применяется эффект: цели, всем противникам или владельцу навыка.
@export var target: Target = Target.OPPONENT
## Урон за удар/тик, величина лечения, щита или ослабления.
@export_range(1, 100) var power: int = 1
## Число ответов для статусов; число срабатываний для льда, отражения и подсказок.
@export_range(0, 100) var duration: int = 0
## Вместо фиксированной силы удар использует атаку своего владельца.
@export var use_attack: bool = false
## Сколько единиц постоянной защиты экипировки игнорирует удар; щит не пробивает.
@export_range(0, 100) var armor_piercing: int = 0
@export var bypass_defense: bool = false
@export var bypass_armor: bool = false
## Накладывать статус, только если предыдущий удар этого навыка отнял здоровье.
@export var requires_wound: bool = false


# --- Public ---

func deals_damage() -> bool:
	return kind in [Kind.DAMAGE, Kind.POISON, Kind.BURN, Kind.REFLECT]


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty():
		errors.append("Effect requires an id and name.")
	if kind < Kind.DAMAGE or kind > Kind.HINT or target < Target.OPPONENT or target > Target.WEAKEST_OPPONENTS:
		errors.append("Invalid effect kind or target: " + id)
	if power <= 0 or duration < 0 or armor_piercing < 0:
		errors.append("Invalid effect power or duration: " + id)
	if kind in [Kind.POISON, Kind.BURN, Kind.WEAKEN, Kind.FREEZE, Kind.REFLECT, Kind.HINT] and duration <= 0:
		errors.append("Lasting effects need a duration: " + id)
	if use_attack and kind != Kind.DAMAGE:
		errors.append("Only direct damage can use the caster's attack: " + id)
	if target in [Target.DISTRIBUTED_OPPONENTS, Target.WEAKEST_OPPONENTS] and (kind != Kind.DAMAGE or use_attack):
		errors.append("Distributed damage needs a fixed damage budget: " + id)
	if requires_wound and (kind not in [Kind.POISON, Kind.BURN, Kind.WEAKEN] or target == Target.SELF):
		errors.append("Wound condition belongs to an offensive status: " + id)
	# Freeze protects its recipient by cancelling incoming actions; reflection and
	# hints are also buffs of the caster, not separate enemy-only mechanics.
	if kind in [Kind.FREEZE, Kind.REFLECT, Kind.HINT] and target != Target.SELF:
		errors.append("This effect must target the caster: " + id)
	return errors
