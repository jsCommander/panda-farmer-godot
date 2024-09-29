extends Node2D

class_name CartAnimal

enum AnimalType {
	SHEEP
}

var current_type: AnimalType = AnimalType.SHEEP

func set_type(type: AnimalType):
	current_type = type
