@tool
class_name EnemySlot extends Polygon2D

# --- Exports ---

@export var joint: Bone2D
@export var end_joint: Bone2D

# --- Public ---

func assign(part: EnemyLimb) -> void:
	visible = part != null
	if part == null:
		texture = null
		return
	texture = part.texture
	joint.position = part.pivot
	joint.rest = Transform2D(0.0, part.pivot)
	polygon = part.vertices
	uv = part.uv
	polygons = part.cells
	set_bone_weights(0, part.body_weights)
	set_bone_weights(1, part.weights)
	if end_joint != null:
		end_joint.position = part.end
		end_joint.rest = Transform2D(0.0, part.end)
		set_bone_weights(2, part.end_weights)
