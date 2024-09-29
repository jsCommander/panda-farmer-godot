extends CharacterBody2D

class_name Sheep

@export var sheep_type := SheepType.NORMAL

@onready var anim_player := $AnimationPlayer
@onready var text_label := $PanelContainer/Text

var syllable: Syllable

enum SheepState {
	IDLE,
	WAIT_FOR_SELECTION,
	WAIT_FOR_CART
}

enum SheepType {
	NORMAL,
	GOLDEN,
	DIAMOND
}

var current_state: SheepState = SheepState.IDLE

func _ready():
	_set_state(SheepState.IDLE)

func set_syllable(_syllable: Syllable):
	syllable = _syllable
	_update_label()

func set_ready_to_be_selected():
	_set_state(SheepState.WAIT_FOR_SELECTION)

func set_not_ready_to_be_selected():
	_set_state(SheepState.IDLE)

func set_wait_for_cart():
	_set_state(SheepState.WAIT_FOR_CART)

func jump_to_cart():
	anim_player.play("jump_to_cart")
	queue_free()

func _set_state(new_state: SheepState):
	var old_state = current_state

	if old_state == new_state:
		return

	if new_state == SheepState.IDLE:
		anim_player.play("idle")
		text_label.visible = true

	if new_state == SheepState.WAIT_FOR_SELECTION:
		anim_player.play("idle")
		text_label.visible = true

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
	return current_state == SheepState.WAIT_FOR_SELECTION

func is_waiting_for_cart() -> bool:
	return current_state == SheepState.WAIT_FOR_CART
