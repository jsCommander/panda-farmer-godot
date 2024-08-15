extends CharacterBody2D

class_name Sheep

@export var speed = 200
@export var min_distance = 120

@onready var animation_player := $AnimationPlayer

var follow_target: Node2D = null

enum State {
	IDLE,
	WANDERING,
	FOLLOWING,
	WAITING_IN_ORDER,
}
var current_state := State.IDLE

enum Phases {
	FOOD,
	WATER,
	SLEEP,
	REST,
	SHEARING
}
var current_phase := Phases.FOOD

# Called when the node enters the scene tree for the first time.
func _ready():
	animation_player.play("idle")

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	_update_debug_info()
		
	if current_state == State.FOLLOWING:
		var direction = global_position.direction_to(follow_target.global_position)
		var distance = global_position.distance_to(follow_target.global_position)
			
		if distance > min_distance:
			velocity = direction * Globals.panda_speed * delta
			global_position += velocity

	# Поворачиваем спрайт в нужную сторону
	if velocity.x < 0:
		$Rig.scale.x = -1
	elif velocity.x > 0:
		$Rig.scale.x = 1
	

func set_follow_target(target: Node2D):
	follow_target = target
	_set_state(State.FOLLOWING)
	Logger.debug("Sheep follow target set to " + target.name)

func _on_panda_hit(body: Node2D):
	if body.is_in_group("panda"):
		if follow_target:
			GameManager.handle_collision_with_tail(self)
		else:
			GameManager.append_sheep(self)
			$PickUpSound.play()

func remove():
	$InsideBarnSound.play()
	await $InsideBarnSound.finished
	queue_free()

func _update_debug_info():
	if !Globals.debug_mode:
		return

	var info_text = "Name: " + name + "\n"
	var target_name = "none"

	if follow_target != null:
		target_name = follow_target.name

	info_text += "Target: " + target_name
	
	$InfoPanel.set_text(info_text)

func _set_state(new_state: State):
	var old_state = current_state

	if old_state == new_state:
		return

	if new_state == State.FOLLOWING:
		animation_player.play("run")

	current_state = new_state
