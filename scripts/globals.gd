extends Node

const move_speed := 600
const cart_capacity := 2

enum AnimalType {
	SHEEP
}

func get_enum_key_name(_enum, key):
	return _enum.get_key(key)
