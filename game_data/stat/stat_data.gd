class_name StatData extends Resource

# --- Exports ---

@export_enum("max_health", "strength", "defense", "magic", "summoning") var id: String = "strength"
@export var display_name: String
@export_range(0, 10000) var value: int = 0
