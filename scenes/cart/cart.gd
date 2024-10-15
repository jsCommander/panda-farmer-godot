extends CharacterBody2D

class_name Cart

@onready var animation_player := $AnimationPlayer
@onready var cart_land_area := $CartLandArea

enum State {
	WAITING,
	RUNNING,
}

var current_state = State.WAITING
var animals: Array[CartAnimal] = []

func _ready() -> void:
	for animal in $Animals.get_children():
		animals.append(animal)

	animals.reverse()

	_update_animals(GameManager.cart_animals)

	GameManager.cart_animals_changed.connect(_update_animals)

func _physics_process(_delta: float) -> void:
	if current_state == State.WAITING:
		return
	
	move_and_slide()

func run():
	_set_state(State.RUNNING)

func wait():
	_set_state(State.WAITING)

func get_land_area() -> Area2D:
	return cart_land_area

func _set_state(new_state: State):
	var _old_state = current_state

	if new_state == State.WAITING:
		animation_player.play("idle")
		velocity = Vector2.ZERO

	if new_state == State.RUNNING:
		animation_player.play("run")
		velocity = Vector2.RIGHT * Globals.move_speed

	current_state = new_state

func _update_animals(animals_type: Array[Globals.AnimalType]):
	for i in range(animals.size()):
		var slot = animals[i]

		var has_animal := animals_type.size() > i

		if has_animal:
			slot.show()
			var animal_type = animals_type[i]
			slot.set_type(animal_type)
		else:
			slot.hide()

func _on_animal_hit_land_area(body: Node2D) -> void:
	var animal: Sheep = body as Sheep
	
	GameManager.handle_animal_hit_cart(animal)

func _on_animal_hit_cart_jump_area(body: Node2D) -> void:
	var animal: Sheep = body as Sheep
	
	GameManager.handle_animal_hit_cart_jump_area(animal)
