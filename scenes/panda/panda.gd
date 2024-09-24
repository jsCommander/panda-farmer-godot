extends CharacterBody2D

class_name Panda

@onready var animation_player := $AnimationPlayer
@onready var rig := $Rig
@onready var aura := $Rig/Aura

enum State {
	IDLE,
	RUN,
	BOUNCE,
}

var current_state = State.IDLE

func _ready():
	_update_hand_item(GameManager.game_data.hand_item)
	GameManager.game_data.hand_item_changed.connect(_update_hand_item)
	GameManager.combo_changed.connect(_update_aura)
	_update_aura(0)

func _physics_process(delta):
	if current_state == State.IDLE:
		return

func _set_state(new_state: State):
	var old_state = current_state

	Logger.debug("Panda state changed from " + _get_state_name(old_state) + " to " + _get_state_name(new_state))

	if new_state == State.RUN:
		animation_player.play("run")

	current_state = new_state

func _get_state_name(state: State) -> String:
	return State.find_key(state)

func _update_hand_item(item: Item):
	if !item:
		$Rig/R_hand/Weapon.texture = null
		return

	$Rig/R_hand/Weapon.texture = item.texture

func _update_aura(_combo: int):
	aura.visible = GameManager.has_aura()
	aura.modulate = GameManager.get_combo_aura_color()
