class_name SkillData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var rarity: Constants.Rarity = Constants.Rarity.COMMON
## Рекомендуемые сборки, не ограничения на назначение навыка.
@export var archetypes: Array[Constants.BuildArchetype] = []
## Краткое описание характера и действия; числовые правила задаются эффектами.
@export_multiline var description: String
@export var icon: String
@export_file("*.png") var icon_texture_path: String
@export var color: Color = Color.WHITE
## Категория звука; оформление частиц настраивается отдельно ниже.
@export var effect_type: Constants.SkillEffectType = Constants.SkillEffectType.IMPACT
## При дальнем действии боец не подходит к получателю.
@export var ranged: bool = false
## Только для выбора навыка в сборке панды. Боевые навыки не обязаны иметь слот.
@export var slot: SkillSlotData
## Общие GameData эффектов. Порядок важен: например, удар, затем ожог.
@export var effects: Array[SkillEffectData] = []
@export var target_rule: Constants.TargetRule = Constants.TargetRule.FIRST_ALIVE
@export var preferred_unafflicted: SkillEffectData.Kind = SkillEffectData.Kind.POISON
@export var ordinary_attack: bool = false
@export var can_upgrade: bool = false
## Путь к общему неизменяемому ресурсу питомца.
@export_file("*.tres") var pet_path: String
## Неназначаемый навык призыва для врагов, включая боссов.
@export var enemy_summon: EnemySummonData

@export_group("Частицы применения", "cast_")
@export_file("*.tscn") var cast_scene_path: String
@export_file("*.png") var cast_texture_path: String
## Куда направлен передний край PNG: 0 — вправо, 90 — вниз.
@export_range(-180.0, 180.0) var cast_forward_degrees: float = 0.0

@export_group("Частицы попадания", "hit_")
@export_file("*.tscn") var hit_scene_path: String
@export_file("*.png") var hit_texture_path: String

@export_group("Частицы после попадания", "after_hit_")
@export_file("*.tscn") var after_hit_scene_path: String
@export_file("*.png") var after_hit_texture_path: String

## Копируется вместе с навыком, когда бой подставляет изменённые данные питомца.
@export_storage var _pet_override: PetData

# --- State ---

var pet: PetData:
	get:
		if _pet_override != null or pet_path.is_empty():
			return _pet_override
		var content: PetData = load(pet_path) as PetData
		assert(content != null, "Skill '%s' needs a PetData resource at '%s'." % [id, pet_path])
		return content
	set(value):
		pet_path = ""
		_pet_override = value

var price: int:
	get:
		return SkillPricing.purchase_price(effects, pet)
var icon_texture: Texture2D:
	get:
		return load(icon_texture_path) as Texture2D if not icon_texture_path.is_empty() else null
var cast_scene: PackedScene:
	get:
		return load(cast_scene_path) as PackedScene if not cast_scene_path.is_empty() else null
var cast_texture: Texture2D:
	get:
		return load(cast_texture_path) as Texture2D if not cast_texture_path.is_empty() else null
var hit_scene: PackedScene:
	get:
		return load(hit_scene_path) as PackedScene if not hit_scene_path.is_empty() else null
var hit_texture: Texture2D:
	get:
		return load(hit_texture_path) as Texture2D if not hit_texture_path.is_empty() else null
var after_hit_scene: PackedScene:
	get:
		return load(after_hit_scene_path) as PackedScene if not after_hit_scene_path.is_empty() else null
var after_hit_texture: Texture2D:
	get:
		return load(after_hit_texture_path) as Texture2D if not after_hit_texture_path.is_empty() else null

# --- Public ---

func has_pet() -> bool:
	return _pet_override != null or not pet_path.is_empty()


func is_equippable() -> bool:
	return ordinary_attack or slot != null


func experience_per_level() -> int:
	return Constants.ORDINARY_ATTACK_LEVEL_XP if ordinary_attack else Constants.SKILL_LEVEL_XP


func at_level(level: int) -> SkillData:
	if not can_upgrade or level <= 1:
		return self
	var scaled: SkillData = duplicate()
	scaled.effects = effects.duplicate()
	var multiplier: float = minf(pow(1.08, level - 1), Constants.MAX_COMBAT_SCALING)
	for index: int in effects.size():
		if effects[index].kind == SkillEffectData.Kind.DAMAGE:
			var effect: SkillEffectData = effects[index].duplicate()
			effect.damage_multiplier *= multiplier
			scaled.effects[index] = effect
	return scaled


func has_effect(kind: SkillEffectData.Kind) -> bool:
	for effect: SkillEffectData in effects:
		if effect != null and effect.kind == kind:
			return true
	return false


func effect_duration(kind: SkillEffectData.Kind) -> int:
	var duration: int = 0
	for effect: SkillEffectData in effects:
		if effect != null and effect.kind == kind:
			duration = maxi(duration, effect.duration)
	return duration


class Prepared extends RefCounted:
	# --- State ---

	var data: SkillData
	var pet: PetData
	var icon_texture: Texture2D
	var cast_scene: PackedScene
	var cast_texture: Texture2D
	var hit_scene: PackedScene
	var hit_texture: Texture2D
	var after_hit_scene: PackedScene
	var after_hit_texture: Texture2D

	# --- Lifecycle ---

	func _init(source: SkillData, companion: PetData, resources: Dictionary[String, Resource]) -> void:
		data = source
		pet = companion
		icon_texture = resources.get(source.icon_texture_path) as Texture2D
		cast_scene = resources.get(source.cast_scene_path) as PackedScene
		cast_texture = resources.get(source.cast_texture_path) as Texture2D
		hit_scene = resources.get(source.hit_scene_path) as PackedScene
		hit_texture = resources.get(source.hit_texture_path) as Texture2D
		after_hit_scene = resources.get(source.after_hit_scene_path) as PackedScene
		after_hit_texture = resources.get(source.after_hit_texture_path) as Texture2D
