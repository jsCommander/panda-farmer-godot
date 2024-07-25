extends CharacterBody2D

@export var turn_speed := 2.0
@export var control_lock_time := 0.5

@onready var animation_player := $AnimationPlayer

enum State {
	IDLE,
	RUN,
	BOUNCE,
}

var current_state = State.IDLE
var current_direction := Vector2.RIGHT
var target_direction := Vector2.ZERO
var control_lock_timer = 0.0

func _ready():
	GameManager.set_panda(self)
	name = "panda"
	_set_state(State.RUN)

func _physics_process(delta):
	if current_state == State.IDLE:
		return

	if current_state == State.RUN:
		var x = Input.get_axis("move_left", "move_right")
		var y = Input.get_axis("move_up", "move_down")
		var input_direction = Vector2(x, y).normalized()
		
		if !input_direction.is_zero_approx():
			target_direction = input_direction

		var angle_diff = current_direction.angle_to(target_direction)
		var rotation_amount = min(abs(angle_diff), turn_speed * delta)
		current_direction = current_direction.rotated(sign(angle_diff) * rotation_amount)

		queue_redraw()
		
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
			
		move_and_slide()
	
	# Обновляем направление спрайта
	if velocity.x < 0:
		$Rig.scale.x = -1
	elif velocity.x > 0:
		$Rig.scale.x = 1

func _draw():
	draw_line(Vector2.ZERO, current_direction * 100, Color.RED, 4)
	draw_line(Vector2.ZERO, target_direction * 100, Color.BLUE, 4)

func _set_state(new_state: State):
	var old_state = current_state

	Logger.debug("Panda state changed from " + str(old_state) + " to " + str(new_state))

	if new_state == State.BOUNCE:
		control_lock_timer = control_lock_time

	current_state = new_state
