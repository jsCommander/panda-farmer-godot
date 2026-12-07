class_name PetData extends BaseGameData

# --- Exports ---

@export var display_name: String
## Первая форма с собственными характеристиками и действиями.
@export var actor: EnemyData
## Вторая и третья формы, открываемые повторным заряженным призывом.
@export var upgrades: Array[EnemyData] = []
## Усиления или щиты при повторном призыве последней формы.
@export var final_form_effects: Array[SkillEffectData] = [
	preload("res://game_data/skill_effect/common/summoning_empowered_strength.tres"),
	preload("res://game_data/skill_effect/common/summoning_empowered_magic.tres"),
]

# --- Public ---

## Собственные действия всех форм; общие действия возвращаются один раз.
func actions() -> Array[SkillData]:
	var result: Array[SkillData] = []
	var forms: Array[EnemyData] = [actor]
	forms.append_array(upgrades)
	for form: EnemyData in forms:
		for action: SkillData in form.skills:
			if not result.has(action):
				result.append(action)
	return result
