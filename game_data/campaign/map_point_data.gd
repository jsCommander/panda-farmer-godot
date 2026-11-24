@tool
class_name MapPointData extends Resource

# --- Exports ---

## Local to the island in authored data; local to MapWorld in the assembled route.
@export var position: Vector2:
	set(value):
		position = value
		emit_changed()
@export var level: CampaignLevelData:
	set(value):
		level = value
		emit_changed()
## Optional bends before the next marker, in the same coordinates as position.
@export var route_to_next: PackedVector2Array = []:
	set(value):
		route_to_next = value
		emit_changed()
