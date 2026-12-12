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
## Uniform scale of the defeated pose relative to the standing artwork.
@export_range(0.5, 2.0, 0.001) var defeated_scale: float = 1.0
@export var tint: Color = Color.WHITE
@export var aura: AuraData
@export var skills: Array[SkillData] = []
@export_range(0, 10000) var money_reward: int = 3
@export var arrival_particle: Texture2D
@export_range(0.01, 5.0) var arrival_duration: float = 0.6
