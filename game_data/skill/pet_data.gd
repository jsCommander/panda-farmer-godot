class_name PetData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var actor: EnemyData
## Second and third forms, reached by reusing the charged summon.
@export var upgrades: Array[EnemyData] = []
## Reusing the summon at the final form applies these pet buffs or shields instead.
@export var final_form_effects: Array[SkillEffectData] = [
	preload("res://game_data/skill_effect/common/summoning_empowered_strength.tres"),
	preload("res://game_data/skill_effect/common/summoning_empowered_magic.tres"),
]
