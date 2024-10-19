extends CharacterBody2D

class_name Sheep


@export var jump_height: float = 1000.0
@export var jump_gravity: float = 1200.0

@onready var anim_player := $AnimationPlayer
@onready var text_label := $PanelContainer/Text
@onready var text_container := $PanelContainer

var syllable: Syllable

enum SheepState {
	IDLE,
	WAITING_TO_PICKUP,
	LANDING_TO_CART,
	GO_TO_BARN
}

var game_manager: GameManager

var animal_type: Globals.AnimalType = Globals.AnimalType.SHEEP
var current_state: SheepState = SheepState.IDLE

var target: Node2D

func _ready():
	game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)

	_set_state(SheepState.IDLE)

func _physics_process(_delta: float):
	if current_state == SheepState.LANDING_TO_CART:
		velocity.y += jump_gravity * _delta

		move_and_slide()

	if current_state == SheepState.GO_TO_BARN:
		move_and_slide()

	if velocity.x > 0:
		$Rig.scale.x = 1
	else:
		$Rig.scale.x = -1

func set_syllable(_syllable: Syllable):
	syllable = _syllable
	_update_label()

func is_landing_to_cart() -> bool:
	return current_state == SheepState.LANDING_TO_CART

func land_to_cart():
	_set_state(SheepState.LANDING_TO_CART)

func is_waiting_to_pickup() -> bool:
	return current_state == SheepState.WAITING_TO_PICKUP

func wait_for_pickup():
	_set_state(SheepState.WAITING_TO_PICKUP)

func go_to_barn():
	_set_state(SheepState.GO_TO_BARN)

func _set_state(new_state: SheepState):
	var old_state = current_state

	if old_state == new_state:
		return

	if new_state == SheepState.IDLE:
		anim_player.play("idle")
		text_container.visible = true

	if new_state == SheepState.LANDING_TO_CART:
		anim_player.play("jump")
		text_container.visible = false
		velocity = Vector2(0, -jump_height)

	if new_state == SheepState.GO_TO_BARN:
		anim_player.play("idle")
		text_container.visible = false
		velocity = Vector2.RIGHT * game_manager.move_speed

	current_state = new_state

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if !game_manager.can_select_animals():
		return

	var is_select_event = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed()

	if is_select_event:
		game_manager.handle_animal_selected(self)

func _update_label():
	text_label.text = syllable.name
