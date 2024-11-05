extends CharacterBody2D

class_name Panda

enum State {
	WAITING,
	RUNNING,
}
@onready var panda_sprite: Node2D = %PandaSprite

var game_manager: GameManager
var current_state = State.WAITING

func _ready():
	game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)
	game_manager.game_data.item_equiped.connect(_update_item)

	if game_manager.game_data.hand_item:
		_update_item(game_manager.game_data.hand_item)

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
		velocity = Vector2.RIGHT * game_manager.move_speed

	current_state = new_state
	Logger.log("Panda", "set state: %s" % Utils.get_enum_key_name(State, new_state))


func _update_item(item: Item):
	panda_sprite.set_item(item)
