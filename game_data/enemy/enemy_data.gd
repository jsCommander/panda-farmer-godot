class_name EnemyData extends CharacterData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var zone_id: String
@export var rig_scene: PackedScene
@export var texture: Texture2D
## Optional intact, weakened pose instead of fading a defeated actor.
@export var defeated_texture: Texture2D
@export var tint: Color = Color.WHITE
@export var overhead_offset: Vector2 = Vector2(0, -385)
@export var impact_offset: Vector2 = Vector2(0, -120)
@export var shadow_scale: Vector2 = Vector2(1, 0.25)
@export var skills: Array[SkillData] = []
@export_range(0, 10000) var money_reward: int = 3
## Construct self-typed arrays per instance, not in the script's default-value cache.
@export var phases: Array[EnemyData] = _empty_enemies()
@export var summons: Array[EnemyData] = _empty_enemies()
@export var phase_transition_particle: Texture2D
@export_range(0.01, 5.0) var phase_transition_duration: float = 1.2


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = super.validate()
	if id.is_empty() or display_name.is_empty() or max_health <= 0 or rig_scene == null:
		errors.append("Enemy needs an id, name, positive HP and a rig.")
	if skills.is_empty() or money_reward < 0:
		errors.append("Enemy needs skills and a nonnegative money reward: " + id)
	for skill: SkillData in skills:
		if skill == null:
			errors.append("Enemy contains a null skill: " + id)
		else:
			errors.append_array(skill.validate())
	return errors

# --- Private ---

func _empty_enemies() -> Array[EnemyData]:
	return []
