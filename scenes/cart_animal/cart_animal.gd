extends Node2D

class_name CartAnimal

var current_type: Globals.AnimalType = Globals.AnimalType.SHEEP

func set_type(type: Globals.AnimalType):
	current_type = type
