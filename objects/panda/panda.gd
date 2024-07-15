extends CharacterBody2D

@export var speed = 200  # Скорость движения панды (пиксели в секунду)

func _ready():
	GameManager.set_panda(self)
	velocity = Vector2.RIGHT * speed

func _physics_process(delta):
	var direction = Vector2.ZERO  # Вектор направления движения
	
	# Получаем направление движения на основе пользовательского ввода
	direction.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	direction.y = Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
	

	if direction.x < 0:
		$Rig.scale.x = -1
	elif direction.x > 0:
		$Rig.scale.x = 1
	
	# Нормализуем вектор направления
	if direction.length() > 1:
		direction = direction.normalized()
		

	
		
	# Если есть ввод от игрока, обновляем направление движения
	if direction != Vector2.ZERO:
		velocity = direction * speed
	

	# Обновляем позицию панды с учетом столкновений
	move_and_slide()
