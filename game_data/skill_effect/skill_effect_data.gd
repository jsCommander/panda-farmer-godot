class_name SkillEffectData extends BaseGameData

# --- Enums ---

enum Kind { DAMAGE, HEAL, SHIELD, POISON, BURN, WEAKEN, FREEZE, REFLECT, HINT, MODIFY_STAT, SUMMON }
enum Target { OPPONENT, ALL_OPPONENTS, SELF, DISTRIBUTED_OPPONENTS, WEAKEST_OPPONENTS, PET }

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var icon_texture: Texture2D
## Shared one-shot particle pattern for application feedback; null means no particles.
@export var particle_scene: PackedScene
@export var particle_texture: Texture2D
## Present the application on living opponents rather than the status recipient.
@export var particles_on_opponents: bool = false
@export var kind: Kind = Kind.DAMAGE
## Кому применяется эффект: цели, всем противникам или владельцу навыка.
@export var target: Target = Target.OPPONENT
## Урон за удар/тик, величина лечения, щита или ослабления.
@export_range(1, 100) var power: int = 1
## Число ответов для статусов; число срабатываний для льда, отражения и подсказок.
@export_range(0, 100) var duration: int = 0
## Вместо фиксированной силы удар использует атаку своего владельца.
@export var use_attack: bool = false
## Сколько единиц защиты игнорирует удар; запас эффекта щита расходуется отдельно.
@export_range(0, 100) var defense_piercing: int = 0
@export var bypass_defense: bool = false
## Накладывать статус, только если предыдущий удар этого навыка отнял здоровье.
@export var requires_wound: bool = false
## Scaling is evaluated once on application. Shared effect Resources stay immutable.
@export var scaling_stat: Constants.CombatStat = Constants.CombatStat.NONE
@export_range(0.0, 10.0) var scaling: float = 0.0
@export var modified_stat: Constants.CombatStat = Constants.CombatStat.NONE
@export_enum("Decrease:-1", "Increase:1") var modifier_sign: int = -1
## Bonus damage per existing harmful status, without consuming those statuses.
@export_range(0, 20) var damage_per_debuff: int = 0


# --- Public ---

func deals_damage() -> bool:
	return kind in [Kind.DAMAGE, Kind.POISON, Kind.BURN, Kind.REFLECT]


func is_debuff() -> bool:
	if kind in [Kind.POISON, Kind.BURN, Kind.WEAKEN]:
		return true
	return kind == Kind.MODIFY_STAT and ((modifier_sign < 0 and modified_stat != Constants.CombatStat.DOT_VULNERABILITY)
		or (modifier_sign > 0 and modified_stat == Constants.CombatStat.DOT_VULNERABILITY))


func status_key() -> int:
	if kind == Kind.MODIFY_STAT:
		return 100 + int(modified_stat) * 2 + (1 if modifier_sign > 0 else 0)
	return kind


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty():
		errors.append("Effect requires an id and name.")
	if not Kind.values().has(kind) or not Target.values().has(target):
		errors.append("Invalid effect kind or target: " + id)
	if power <= 0 or duration < 0 or defense_piercing < 0:
		errors.append("Invalid effect power or duration: " + id)
	if kind in [Kind.POISON, Kind.BURN, Kind.WEAKEN, Kind.FREEZE, Kind.REFLECT, Kind.HINT, Kind.MODIFY_STAT] and duration <= 0:
		errors.append("Lasting effects need a duration: " + id)
	if use_attack and kind != Kind.DAMAGE:
		errors.append("Only direct damage can use the caster's attack: " + id)
	if target in [Target.DISTRIBUTED_OPPONENTS, Target.WEAKEST_OPPONENTS] and (kind != Kind.DAMAGE or use_attack):
		errors.append("Distributed damage needs a fixed damage budget: " + id)
	if requires_wound and (kind not in [Kind.POISON, Kind.BURN, Kind.WEAKEN, Kind.MODIFY_STAT] or target in [Target.SELF, Target.PET]):
		errors.append("Wound condition belongs to an offensive status: " + id)
	# Freeze protects its recipient by cancelling incoming actions; reflection and
	# hints are also buffs of the caster, not separate enemy-only mechanics.
	if kind in [Kind.FREEZE, Kind.REFLECT, Kind.HINT] and target != Target.SELF:
		errors.append("This effect must target the caster: " + id)
	if not Constants.CombatStat.values().has(scaling_stat) or not is_finite(scaling) or scaling < 0.0:
		errors.append("Invalid effect scaling: " + id)
	if scaling > 0.0 and (scaling_stat == Constants.CombatStat.NONE or use_attack):
		errors.append("Scaling needs one explicit stat, not legacy attack scaling: " + id)
	if kind == Kind.MODIFY_STAT and (modified_stat == Constants.CombatStat.NONE
			or not Constants.CombatStat.values().has(modified_stat) or modifier_sign not in [-1, 1]):
		errors.append("Stat modifier needs a stat and sign: " + id)
	if kind == Kind.SUMMON:
		if target != Target.SELF:
			errors.append("Summon requires self target: " + id)
	if damage_per_debuff < 0 or (damage_per_debuff > 0 and kind != Kind.DAMAGE):
		errors.append("Debuff bonus belongs to direct damage: " + id)
	return errors
