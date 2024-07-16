extends CharacterBody2D

@export var speed = 200  # Скорость движения панды (пиксели в секунду)
@export var turn_speed = 2.0  # Скорость поворота (радианы в секунду)

var movement_angle = 0.0

func _ready():
	GameManager.set_panda(self)

func _physics_process(delta):
	# Получаем ввод для изменения направления
	var turn_direction = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	
	# Меняем угол движения
	movement_angle += turn_direction * turn_speed * delta
	
	# Вычисляем новый вектор скорости
	var velocity = Vector2(cos(movement_angle), sin(movement_angle)) * speed
	var collision = move_and_collide(velocity * delta)
	
	if collision:
		var normal = collision.get_normal()
		var reflect_angle = normal.angle() + PI/4 * sign(normal.cross(velocity))
		velocity = Vector2(cos(reflect_angle), sin(reflect_angle)) * speed
		movement_angle = reflect_angle
		move_and_collide(velocity * delta)
	
	# Обновляем позицию панды с учетом столкновений
	move_and_slide()
	
	# Обновляем направление спрайта
	if velocity.x < 0:
		$Rig.scale.x = -1
	elif velocity.x > 0:
		$Rig.scale.x = 1
