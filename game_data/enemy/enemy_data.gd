class_name EnemyData extends CharacterData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var zone_id: String
@export var role: Constants.EnemyRole = Constants.EnemyRole.WARRIOR
@export var rig_scene: PackedScene
@export var texture: Texture2D
## Intact resting pose; required for active campaign enemies by the registry.
@export var defeated_texture: Texture2D
@export var tint: Color = Color.WHITE
@export var overhead_offset: Vector2 = Vector2(0, -385)
@export var impact_offset: Vector2 = Vector2(0, -120)
@export var shadow_scale: Vector2 = Vector2(1, 0.25)
@export var skills: Array[SkillData] = []
## With two skills, use the first attack normally and the second by this rule.
@export var special_rule: Constants.EnemySpecialRule = Constants.EnemySpecialRule.ALTERNATE
@export_range(0, 10000) var money_reward: int = 3
@export var arrival_particle: Texture2D
@export_range(0.01, 5.0) var arrival_duration: float = 0.6


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = super.validate()
	if id.is_empty() or display_name.is_empty() or max_health <= 0 or rig_scene == null:
		errors.append("Enemy needs an id, name, positive HP and a rig.")
	if skills.is_empty() or skills.size() > 2 or money_reward < 0:
		errors.append("Enemy needs skills and a nonnegative money reward: " + id)
	if not Constants.EnemyRole.values().has(role) or not Constants.EnemySpecialRule.values().has(special_rule):
		errors.append("Enemy needs a valid role and special-action rule: " + id)
	for skill: SkillData in skills:
		if skill == null:
			errors.append("Enemy contains a null skill: " + id)
		elif skill.has_effect(SkillEffectData.Kind.SHIELD):
			errors.append("Only the panda can use attack-blocking shields: " + id)
	return errors
