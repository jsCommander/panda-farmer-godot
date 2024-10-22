extends CharacterBody2D

class_name Panda

@onready var animation_player := $AnimationPlayer
@onready var rig := %Rig
@onready var aura := %Aura
@onready var weapon := %WeaponSprite

enum State {
	WAITING,
	RUNNING,
}

var game_manager: GameManager
var current_state = State.WAITING

func _ready():
	game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)

	_update_hand_item(game_manager.game_data.hand_item)
	game_manager.game_data.hand_item_changed.connect(_update_hand_item)
	game_manager.combo_changed.connect(_update_aura)
	_update_aura(0)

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
		animation_player.play("idle")
		velocity = Vector2.ZERO

	if new_state == State.RUNNING:
		animation_player.play("run")
		velocity = Vector2.RIGHT * game_manager.move_speed

	current_state = new_state
	Logger.log(self.name, "set state: %s" % Utils.get_enum_key_name(State, new_state))


func _update_hand_item(item: Item):
	if !item:
		weapon.texture = null
		return

	weapon.texture = item.texture

func _update_aura(_combo: int):
	aura.visible = game_manager.has_aura()
	aura.modulate = game_manager.get_combo_aura_color()
