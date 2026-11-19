class_name CombatantData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export_range(1, 100) var max_health: int = 1
@export var rig_scene: PackedScene
@export var texture: Texture2D
## Optional intact, weakened pose instead of fading a defeated actor.
@export var defeated_texture: Texture2D
@export var tint: Color = Color.WHITE
@export var overhead_offset: Vector2 = Vector2(0, -385)
@export var impact_offset: Vector2 = Vector2(0, -120)
@export_range(1, 100) var attack: int = 1
@export_range(0, 100) var defense: int = 0
@export_range(0, 100) var magic: int = 1
@export_range(0, 100) var summoning: int = 1
@export var skills: Array[SkillData] = []


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty() or max_health <= 0 or rig_scene == null:
		errors.append("Combatant needs an id, name, positive HP and a rig.")
	if attack < 1 or defense < 0 or magic < 0 or summoning < 0 or skills.is_empty():
		errors.append("Combatant needs valid stats and skills: " + id)
	for skill: SkillData in skills:
		if skill == null:
			errors.append("Combatant contains a null skill: " + id)
		else:
			errors.append_array(skill.validate())
	return errors
