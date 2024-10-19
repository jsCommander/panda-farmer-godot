extends CharacterBody2D

class_name Cart

const sheep_packed_scene: PackedScene = preload("res://scenes/sheep/sheep.tscn")

@onready var animation_player := $AnimationPlayer
@onready var cart_land_area := $CartLandArea
@onready var unload_timer := $UnloadTimer
@onready var wait_after_unload_timer := $WaitAfterUnloadTimer

enum State {
	WAITING,
	RUNNING,
	UNLOADING
}

var game_manager: GameManager
var current_state = State.WAITING
var animals: Array[Globals.AnimalType] = []
var animal_slots: Array[CartAnimal] = []

func _ready():
	game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)

	for animal in $Animals.get_children():
		animal_slots.append(animal)

	animal_slots.reverse()
	_update_animals(animals)

func _physics_process(_delta: float) -> void:
	if current_state == State.WAITING or current_state == State.UNLOADING:
		return
	
	move_and_slide()

func run():
	_set_state(State.RUNNING)

func wait():
	_set_state(State.WAITING)

func unload():
	_set_state(State.UNLOADING)

func _set_state(new_state: State):
	var _old_state = current_state

	if new_state != State.UNLOADING:
		unload_timer.stop()

	if new_state == State.WAITING:
		animation_player.play("idle")
		velocity = Vector2.ZERO

	if new_state == State.RUNNING:
		animation_player.play("run")
		velocity = Vector2.RIGHT * game_manager.move_speed

	if new_state == State.UNLOADING:
		animation_player.play("idle")
		unload_timer.start()
		_on_cart_unload_timer_timeout()

	current_state = new_state

func _update_animals(animals_type: Array[Globals.AnimalType]):
	for i in range(animal_slots.size()):
		var slot = animal_slots[i]

		var has_animal := animals_type.size() > i

		if has_animal:
			slot.show()
			var animal_type = animals_type[i]
			slot.set_type(animal_type)
		else:
			slot.hide()

func _on_animal_hit_land_area(body: Node2D) -> void:
	var animal: Sheep = body as Sheep

	if !animal.is_landing_to_cart():
		return

	var animal_type = animal.animal_type

	animals.append(animal_type)

	body.queue_free()
	
	_update_animals(animals)

func _on_animal_hit_cart_jump_area(body: Node2D) -> void:
	var animal: Sheep = body as Sheep
	
	game_manager.handle_animal_hit_cart_jump_area(animal)


func _on_cart_unload_timer_timeout() -> void:
	if current_state != State.UNLOADING:
		return

	if animals.size() == 0:
		_set_state(State.WAITING)
		unload_timer.stop()
		wait_after_unload_timer.start()
		return

	animals.pop_back()
	var sheep: Sheep = sheep_packed_scene.instantiate() as Sheep
	sheep.position = global_position
	get_tree().root.add_child(sheep)
	sheep.go_to_barn()

	_update_animals(animals)


func _on_wait_after_unload_timer_timeout() -> void:
	wait_after_unload_timer.stop()

	game_manager.handle_cart_finished_unloading()
