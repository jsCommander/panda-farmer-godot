extends CharacterBody2D

class_name Sheep


@onready var anim_player := $AnimationPlayer
@onready var text_label := $PanelContainer/Text
@onready var text_container := $PanelContainer
@onready var health_label: Label = %Health

var syllable: Syllable

enum SheepState {
	IDLE,
}

var animal_type: Globals.AnimalType = Globals.AnimalType.SHEEP
var current_state: SheepState = SheepState.IDLE

var target: Node2D

var health: int = 5

func _ready():
	_set_state(SheepState.IDLE)

func _physics_process(_delta: float):
	health_label.text = str(health)
	
	if velocity.x > 0:
		$Rig.scale.x = 1
	else:
		$Rig.scale.x = -1

func set_syllable(_syllable: Syllable):
	syllable = _syllable
	_update_label()

func _set_state(new_state: SheepState):
	var old_state = current_state

	if old_state == new_state:
		return

	if new_state == SheepState.IDLE:
		anim_player.play("idle")
		text_container.visible = true

	current_state = new_state

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if !GM.can_select_animals():
		return

	var is_select_event = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed()

	if is_select_event:
		health -= 1
		GM.handle_animal_selected(self)

func _update_label():
	text_label.text = syllable.name
