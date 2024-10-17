extends Node2D

@export var shop_scene: PackedScene

# Called when the node enters the scene tree for the first time.
func _ready():
	Globals.gm.set_panda($Panda)
	Globals.gm.set_cart($Cart)
	Globals.gm._setup_next_scene()
