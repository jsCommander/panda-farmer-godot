extends CharacterBody2D

class_name Sheep

@export var sheep_type := SheepType.NORMAL
@export var jump_height: float = 800.0

@onready var anim_player := $AnimationPlayer
@onready var text_label := $PanelContainer/Text
@onready var text_container := $PanelContainer

var syllable: Syllable

enum SheepState {
	IDLE,
	WAITING_FOR_SELECTION,
	LANDING_TO_CART
}

enum SheepType {
	NORMAL,
	GOLDEN,
	DIAMOND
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

func set_ready_to_be_selected(ready_to_be_selected: bool):
	if ready_to_be_selected:
		_set_state(SheepState.WAITING_FOR_SELECTION)
	else:
		_set_state(SheepState.IDLE)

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

	if new_state == SheepState.WAITING_FOR_SELECTION:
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

func update_sheep_type(type: SheepType):
	sheep_type = type
	var body := $Rig/Body
	
	match sheep_type:
		SheepType.NORMAL:
			body.modulate = Color.WHITE
		SheepType.GOLDEN:
			body.modulate = Color.GOLD
		SheepType.DIAMOND:
			body.modulate = Color.AQUAMARINE
		_:
			pass

func is_normal_sheep() -> bool:
	return sheep_type == SheepType.NORMAL

func is_golden_sheep() -> bool:
	return sheep_type == SheepType.GOLDEN

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if !_can_be_selected():
		return

	var is_select_event = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed()

	if is_select_event:
		GameManager.handle_sheep_selected(self)

func _update_label():
	text_label.text = syllable.name

func _can_be_selected() -> bool:
	return current_state == SheepState.WAITING_FOR_SELECTION
