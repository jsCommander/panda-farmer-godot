extends CharacterBody2D

class_name Cart

@export var follow_target: Node2D
@export var follow_distance: float = 100

@onready var animation_player := $AnimationPlayer
@onready var cart_land_area := $CartLandArea
@onready var unload_timer := $UnloadTimer
@onready var wait_after_unload_timer := $WaitAfterUnloadTimer

const sheep_packed_scene: PackedScene = preload("res://scenes/sheep/sheep.tscn")

var game_manager: GameManager
var animals: Array[Globals.AnimalType] = []
var animal_slots: Array[CartAnimal] = []
var is_unloading: bool = false

func _ready():
	game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)
	game_manager.game_state_changed.connect(_handle_game_state_changed)

	for animal in %Animals.get_children():
		animal_slots.append(animal)

	animal_slots.reverse()
	_update_animals(animals)

func _physics_process(_delta: float) -> void:
	var target_position = follow_target.global_position
	var distance = Utils.get_distance_to_target(global_position, target_position)

	if distance > follow_distance:
		velocity = Utils.get_direction_to_target(global_position, target_position) * game_manager.move_speed
		animation_player.play("run")
	else:
		velocity = Vector2.ZERO
		animation_player.play("idle")
	
	move_and_slide()

func _handle_game_state_changed(new_state: GameManager.GameState):
	if new_state == GameManager.GameState.ANIMALS_UNLOAD:
		is_unloading = true
		unload_timer.start()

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
	if !is_unloading:
		return

	if animals.size() == 0:
		is_unloading = false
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
