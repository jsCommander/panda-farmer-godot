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
