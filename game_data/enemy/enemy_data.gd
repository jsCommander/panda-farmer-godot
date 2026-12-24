class_name EnemyData extends CharacterData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var zone_id: String
@export var role: Constants.EnemyRole = Constants.EnemyRole.DAMAGE
@export_file("*.tscn") var rig_scene_path: String
@export_file("*.png") var texture_path: String
## Intact resting pose; required for active campaign enemies by the content tests.
@export_file("*.png") var defeated_texture_path: String
## Uniform scale of the defeated pose relative to the standing artwork.
@export_range(0.5, 2.0, 0.001) var defeated_scale: float = 1.0
@export var tint: Color = Color.WHITE
@export_file("*.tres") var aura_path: String
@export var skills: Array[SkillData] = []
@export_range(0, 10000) var money_reward: int = 3
@export_file("*.png") var arrival_particle_path: String
@export_range(0.01, 5.0) var arrival_duration: float = 0.6

# --- State ---

var rig_scene: PackedScene:
	get:
		return load(rig_scene_path) as PackedScene
var texture: Texture2D:
	get:
		return load(texture_path) as Texture2D
var defeated_texture: Texture2D:
	get:
		return load(defeated_texture_path) as Texture2D if not defeated_texture_path.is_empty() else null
var aura: AuraData:
	get:
		return load(aura_path) as AuraData if not aura_path.is_empty() else null
var arrival_particle: Texture2D:
	get:
		return load(arrival_particle_path) as Texture2D if not arrival_particle_path.is_empty() else null


class Prepared extends RefCounted:
	# --- State ---

	var data: EnemyData
	var rig_scene: PackedScene
	var texture: Texture2D
	var defeated_texture: Texture2D
	var aura: AuraData
	var arrival_particle: Texture2D

	# --- Lifecycle ---

	func _init(source: EnemyData, resources: Dictionary[String, Resource]) -> void:
		data = source
		rig_scene = resources.get(source.rig_scene_path) as PackedScene
		texture = resources.get(source.texture_path) as Texture2D
		defeated_texture = resources.get(source.defeated_texture_path) as Texture2D
		aura = resources.get(source.aura_path) as AuraData
		arrival_particle = resources.get(source.arrival_particle_path) as Texture2D
