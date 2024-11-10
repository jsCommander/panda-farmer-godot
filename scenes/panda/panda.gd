extends CharacterBody2D

class_name Panda

const logger_name = "Panda"

enum State {
	WAITING,
	RUNNING,
}
@onready var panda_sprite: Node2D = %PandaSprite

var current_state = State.WAITING

func _ready():
	GM.equiped_items_changed.connect(_update_item)

	for item in GM.game_data.equipped_items.values():
		_update_item(item)

func _physics_process(_delta):
	if current_state == State.WAITING:
		return
	
	move_and_slide()

func run():
	_set_state(State.RUNNING)

func wait():
	_set_state(State.WAITING)

func _set_state(new_state: State):
	var _old_state = current_state

	if new_state == State.WAITING:
		panda_sprite.set_animation(PandaSprite.PandaAnimation.IDLE)
		velocity = Vector2.ZERO

	if new_state == State.RUNNING:
		panda_sprite.set_animation(PandaSprite.PandaAnimation.RUN)
		velocity = Vector2.RIGHT * GM.move_speed

	current_state = new_state
	Logger.info(logger_name, "set state: %s" % Utils.get_enum_key_name(State, new_state))


func _update_item(_items_dict: Dictionary):
	panda_sprite.reset_items()
	for item in _items_dict.values():
		panda_sprite.set_item(item)
