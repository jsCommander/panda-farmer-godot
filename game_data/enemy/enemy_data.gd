class_name EnemyData extends CharacterData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var zone_id: String
@export var role: Constants.EnemyRole = Constants.EnemyRole.DAMAGE
@export var rig_scene: PackedScene
@export var texture: Texture2D
## Intact resting pose; required for active campaign enemies by the content tests.
@export var defeated_texture: Texture2D
@export var tint: Color = Color.WHITE
@export var aura: AuraData
@export var skills: Array[SkillData] = []
@export_range(0, 10000) var money_reward: int = 3
@export var arrival_particle: Texture2D
@export_range(0.01, 5.0) var arrival_duration: float = 0.6


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = super.validate()
	if id.is_empty() or display_name.is_empty() or max_health <= 0 or rig_scene == null:
		errors.append("Enemy needs an id, name, positive HP and a rig.")
	if skills.size() != 1 or money_reward < 0:
		errors.append("Enemy needs exactly one skill and a nonnegative money reward: " + id)
	if not Constants.EnemyRole.values().has(role):
		errors.append("Enemy needs a valid role: " + id)
	for skill: SkillData in skills:
		if skill == null:
			errors.append("Enemy contains a null skill: " + id)
	return errors
