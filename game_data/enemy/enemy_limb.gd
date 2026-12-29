@tool
class_name EnemyLimb extends Resource

# --- Exports ---

@export var texture: Texture2D
@export var pivot: Vector2
@export var end: Vector2
@export var vertices: PackedVector2Array
@export var uv: PackedVector2Array
@export var cells: Array[PackedInt32Array]
@export var body_weights: PackedFloat32Array
@export var weights: PackedFloat32Array
@export var end_weights: PackedFloat32Array
