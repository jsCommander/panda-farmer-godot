extends Node2D

@export var shop_scene: PackedScene

# Called when the node enters the scene tree for the first time.
func _ready():
	ServiceLocator.set_service(ServiceLocator.Type.PANDA, $Panda)
	ServiceLocator.set_service(ServiceLocator.Type.CART, $Cart)
	$GameManager.initialize()
