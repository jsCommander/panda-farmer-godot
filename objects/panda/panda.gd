extends CharacterBody2D

@export var speed = 200 # Скорость движения панды (пиксели в секунду)
@export var turn_speed = 2.0 # Скорость поворота (радианы в секунду)
@export var bounce_angle_degrees = 60 # Угол отскока в градусах
@export var control_lock_time = 0.5 #

var movement_angle = 0.0
var control_lock_timer = 0.0

func _ready():
	GameManager.set_panda(self)
	name = "panda"

func _physics_process(delta):
	if control_lock_timer > 0:
		control_lock_timer -= delta
	else:
		var turn_direction = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
		movement_angle += turn_direction * turn_speed * delta
	
	# Вычисляем новый вектор скорости
	var velocity = Vector2(cos(movement_angle), sin(movement_angle)) * speed
	var collision = move_and_collide(velocity * delta)
	
	if collision:
		var normal = collision.get_normal()
		var bounce_angle_rad = deg_to_rad(bounce_angle_degrees)
		var reflect_angle = normal.angle() + bounce_angle_rad * sign(normal.cross(velocity))
		velocity = Vector2(cos(reflect_angle), sin(reflect_angle)) * speed
		movement_angle = reflect_angle
		move_and_collide(velocity * delta)
		control_lock_timer = control_lock_time
		
	# Обновляем позицию панды с учетом столкновений
	move_and_slide()
	
	# Обновляем направление спрайта
	if velocity.x < 0:
		$Rig.scale.x = -1
	elif velocity.x > 0:
		$Rig.scale.x = 1
