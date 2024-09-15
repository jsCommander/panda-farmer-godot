extends CharacterBody2D

class_name Panda

@export var turn_speed := 2.0
@export var bounce_control_lock_time := 0.5

@onready var animation_player := $AnimationPlayer
@onready var rig := $Rig
@onready var aura := $Rig/Aura

enum State {
	IDLE,
	RUN,
	BOUNCE,
}

var current_state = State.IDLE
var target_direction := Vector2.RIGHT
var control_lock_timer = 0.0

func _ready():
	GameManager.set_panda(self)
	name = "panda"
	_set_state(State.RUN)
	_update_hand_item(GameManager.game_data.hand_item)
	GameManager.game_data.hand_item_changed.connect(_update_hand_item)
	GameManager.combo_changed.connect(_update_aura)
	_update_aura(0)

func _input(event):
	var has_mouse_or_touch_input = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or event is InputEventScreenTouch
	
	if has_mouse_or_touch_input:
		var mouse_pos = get_global_mouse_position()
		target_direction = (mouse_pos - global_position).normalized()
		return


	var x = Input.get_axis("move_left", "move_right")
	var y = Input.get_axis("move_up", "move_down")
	var input_direction = Vector2(x, y).normalized()
		
	if !input_direction.is_zero_approx():
		target_direction = input_direction

func _physics_process(delta):
	if current_state == State.IDLE:
		return

	if current_state == State.RUN:
		velocity = target_direction * Globals.panda_speed

		var collision = move_and_collide(velocity * delta)

		if collision:
			var normal = collision.get_normal()
			velocity = velocity.bounce(normal)
			target_direction = velocity.normalized()
			_set_state(State.BOUNCE)

	if current_state == State.BOUNCE:
		if control_lock_timer > 0:
			control_lock_timer -= delta
		else:
			_set_state(State.RUN)
			
		velocity = target_direction * Globals.panda_speed
		move_and_slide()

	
	_update_rig_direction()

func _update_rig_direction():
	if velocity.x < 0:
		rig.scale.x = -1
	elif velocity.x > 0:
		rig.scale.x = 1

func _set_state(new_state: State):
	var old_state = current_state

	Logger.debug("Panda state changed from " + _get_state_name(old_state) + " to " + _get_state_name(new_state))

	if new_state == State.BOUNCE:
		_lock_control(bounce_control_lock_time)

	if new_state == State.RUN:
		animation_player.play("run")

	current_state = new_state

func _lock_control(time: float):
	control_lock_timer = time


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
