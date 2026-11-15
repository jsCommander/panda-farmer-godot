class_name CombatantData extends BaseGameData

@export var display_name: String
@export_range(1, 100) var max_health: int = 1
@export var rig_scene: PackedScene
@export var texture: Texture2D
@export var tint: Color = Color.WHITE
@export var overhead_offset: Vector2 = Vector2(0, -385)
@export var impact_offset: Vector2 = Vector2(0, -120)
