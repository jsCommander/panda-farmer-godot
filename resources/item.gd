extends Resource

class_name Item

enum Type {
	HAND,
	HEAD,
	LEG
}

@export var id: String
@export var type: Type
@export var price: int
@export var texture: Texture
@export var offset: Vector2 = Vector2.ZERO
@export var hide_ears: bool = false
@export var modulate: Color = Color.WHITE
