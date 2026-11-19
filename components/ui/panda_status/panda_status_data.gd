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
@export var attack: int = 0:
	set(value):
		if attack != value:
			attack = value
			emit_changed()
@export var defense: int = 0:
	set(value):
		if defense != value:
			defense = value
			emit_changed()
@export var money: int = 0:
	set(value):
		if money != value:
			money = value
			emit_changed()
