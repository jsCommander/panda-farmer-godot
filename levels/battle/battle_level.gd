extends Node2D

# --- Exports ---

@export var battle: BattleData

# --- @onready ---

@onready var controller: BattleController = %BattleController

# --- Lifecycle ---

func _ready() -> void:
	add_to_group("level")
	controller.start(battle)
