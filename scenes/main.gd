extends Node2D

func _ready():
	ServiceLocator.set_service(ServiceLocator.Type.PANDA, $Panda)
	ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER).initialize()
