class_name MapCatalog extends Resource

# --- Exports ---

@export var items: Dictionary[String, ItemData] = {}
@export var skills: Dictionary[String, SkillData] = {}
@export var pets: Dictionary[String, PetData] = {}
@export var enemies: Dictionary[String, EnemyData] = {}
@export var portraits: Dictionary[String, Texture2D] = {}
@export var textures: Dictionary[String, Texture2D] = {}

# --- Public ---

func skill_icon(skill: SkillData) -> Texture2D:
	return textures.get(skill.icon_texture_path) if skill != null else null


func companion(skill: SkillData) -> PetData:
	return skill.pet if skill.pet_path.is_empty() else pets[skill.id]
