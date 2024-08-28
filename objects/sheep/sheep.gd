extends CharacterBody2D

class_name Sheep

@export var speed = 200
@export var min_distance = 120

@onready var anim_player := $AnimationPlayer

var follow_target: Node2D = null

# Called when the node enters the scene tree for the first time.
func _ready():
	anim_player.play("appear")
	await anim_player.animation_finished
	anim_player.play("idle")

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	_update_debug_info()

	if !follow_target:
		return
		
	var direction = global_position.direction_to(follow_target.global_position)
	var distance = global_position.distance_to(follow_target.global_position)
		
	if distance > min_distance:
		var velocity = direction * Globals.panda_speed * delta
		global_position += velocity
			
		# Запускаем анимацию бега
		if anim_player.get_current_animation() != 'run':
			anim_player.play("run")
			
		# Поворачиваем спрайт в нужную сторону
		if direction.x < 0:
			$Rig.scale.x = -1
		elif direction.x > 0:
			$Rig.scale.x = 1

func set_follow_target(target: Node2D):
	follow_target = target
	Logger.debug("Sheep follow target set to " + target.name)

func _on_panda_hit(body: Node2D):
	if body.is_in_group("panda"):
		if follow_target:
			GameManager.handle_collision_with_tail(self)
		else:
			GameManager.append_sheep(self)
			#$PickUpSound.play()

func remove():
	#anim_player.play("death")
	#await anim_player.animation_finished
	$InsideBarnSound.play()
	await $InsideBarnSound.finished
	queue_free()

func set_text(text: String):
	$Text.text = text

func _update_debug_info():
	if !Globals.debug_mode:
		return

	var info_text = "Name: " + name + "\n"
	var target_name = "none"

	if follow_target != null:
		target_name = follow_target.name

	info_text += "Target: " + target_name
	
	$InfoPanel.set_text(info_text)
