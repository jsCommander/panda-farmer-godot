@tool
class_name PandaStatusData extends Resource

# --- Exports ---

## A presentation snapshot, not a combatant or a saved profile.
@export var health: int = 0:
	set(value):
		if health != value:
			health = value
			emit_changed()
@export var max_health: int = 0:
	set(value):
		if max_health != value:
			max_health = value
			emit_changed()
@export var attack: float = 0.0:
	set(value):
		if attack != value:
			attack = value
			emit_changed()
@export var magic: float = 0.0:
	set(value):
		if magic != value:
			magic = value
			emit_changed()
@export var defense: float = 0.0:
	set(value):
		if defense != value:
			defense = value
			emit_changed()
@export var magic_defense: float = 0.0:
	set(value):
		if magic_defense != value:
			magic_defense = value
			emit_changed()
@export var money: int = 0:
	set(value):
		if money != value:
			money = value
			emit_changed()
