extends CharacterBody2D

class_name Cart

@onready var animation_player := $AnimationPlayer

enum State {
	WAITING,
	RUNNING,
}

var current_state = State.WAITING

func _physics_process(_delta: float) -> void:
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
		velocity = Vector2.RIGHT * Globals.move_speed

	current_state = new_state
