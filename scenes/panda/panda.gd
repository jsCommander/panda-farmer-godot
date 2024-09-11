extends CharacterBody2D

class_name Panda

@export var turn_speed := 2.0
@export var bounce_control_lock_time := 0.5

@onready var animation_player := $AnimationPlayer
@onready var rig := $Rig
@onready var debug_panel := $InfoPanel

enum State {
	IDLE,
	RUN,
	BOUNCE,
	HIDDEN,
}

var current_state = State.IDLE
var current_direction := Vector2.RIGHT
var target_direction := Vector2.ZERO
var control_lock_timer = 0.0

func _ready():
	GameManager.set_panda(self)
	name = "panda"
	_set_state(State.RUN)
	_update_hand_item(GameManager.game_data.hand_item)
	GameManager.game_data.hand_item_changed.connect(_update_hand_item)

func _input(event):
	var has_follow_input = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or event is InputEventScreenTouch
	
	if has_follow_input:
		var mouse_pos = get_global_mouse_position()
		target_direction = (mouse_pos - global_position).normalized()
		return


	var x = Input.get_axis("move_left", "move_right")
	var y = Input.get_axis("move_up", "move_down")
	var input_direction = Vector2(x, y).normalized()
		
	if !input_direction.is_zero_approx():
		target_direction = input_direction

func _physics_process(delta):
	_update_debug_info()
	queue_redraw()

	if current_state == State.IDLE or current_state == State.HIDDEN:
		return

	if current_state == State.RUN:
		var angle_diff = current_direction.angle_to(target_direction)
		var rotation_amount = min(abs(angle_diff), turn_speed * delta)
		current_direction = current_direction.rotated(sign(angle_diff) * rotation_amount)
		
		velocity = current_direction * Globals.panda_speed

		var collision = move_and_collide(velocity * delta)

		if collision:
			var normal = collision.get_normal()
			velocity = velocity.bounce(normal)
			current_direction = velocity.normalized()
			_set_state(State.BOUNCE)

	if current_state == State.BOUNCE:
		if control_lock_timer > 0:
			control_lock_timer -= delta
		else:
			_set_state(State.RUN)
			
		velocity = current_direction * Globals.panda_speed
		move_and_slide()

	
	_update_rig_direction()

func _draw():
	draw_line(Vector2.ZERO, current_direction * 100, Color.RED, 4)
	draw_line(Vector2.ZERO, target_direction * 100, Color.BLUE, 4)

func hide_panda():
	_set_state(State.HIDDEN)

func show_panda():
	_set_state(State.RUN)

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

	if new_state == State.HIDDEN:
		visible = false
		target_direction = Vector2.ZERO
		current_direction = Vector2.ZERO

	if old_state == State.HIDDEN and new_state != State.HIDDEN:
		visible = true
		target_direction = Vector2.DOWN
		current_direction = Vector2.DOWN

	current_state = new_state

func _lock_control(time: float):
	control_lock_timer = time


func _get_state_name(state: State) -> String:
	return State.find_key(state)

func _update_debug_info():
	if !Globals.debug_mode:
		return

	debug_panel.set_text("State: " + _get_state_name(current_state))

func _update_hand_item(item: Item):
	if !item:
		$Rig/R_hand/Weapon.texture = null
		return

	$Rig/R_hand/Weapon.texture = item.texture
