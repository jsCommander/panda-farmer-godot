extends CharacterBody2D

class_name Sheep

@export var jump_height: float = 800.0

@onready var anim_player := $AnimationPlayer
@onready var text_label := $PanelContainer/Text
@onready var text_container := $PanelContainer

var syllable: Syllable

enum SheepState {
	IDLE,
	LANDING_TO_CART
}

var current_state: SheepState = SheepState.IDLE

var land_target: Node2D
var jump_gravity: float

func _ready():
	_set_state(SheepState.IDLE)

func _physics_process(_delta: float):
	if current_state == SheepState.LANDING_TO_CART:
		velocity.y += jump_gravity * _delta

		move_and_slide()

func set_syllable(_syllable: Syllable):
	syllable = _syllable
	_update_label()

func is_landing_to_cart() -> bool:
	return current_state == SheepState.LANDING_TO_CART

func land_to_cart(target: Node2D):
	land_target = target
	_set_state(SheepState.LANDING_TO_CART)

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

		var distance = abs(land_target.global_position.x - global_position.x)
		var time = distance / Globals.move_speed

		jump_gravity = 4 * jump_height / (time * time)

		var initial_velocity_y = 0.5 * jump_gravity * time

		velocity = Vector2(0, -initial_velocity_y)

	current_state = new_state

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if !GameManager.can_select_animals():
		return

	var is_select_event = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed()

	if is_select_event:
		GameManager.handle_animal_selected(self)

func _update_label():
	text_label.text = syllable.name
