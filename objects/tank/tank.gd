extends Node2D

@export var phase := Sheep.Phases.FOOD

var sheeps_queue: Array[Sheep] = []

# Called when the node enters the scene tree for the first time.
func _ready():
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	pass

func on_timer_timeout():
	if sheeps_queue.size() == 0:
		return

	var sheep = sheeps_queue.pop_front()
	sheep.set_follow_target($Rig/exit)
	var first_sheep = null

	if sheeps_queue.size() > 0:
		first_sheep = sheeps_queue[0]

	if first_sheep:
		first_sheep.set_follow_target($Rig/tank)
	else:
		$Timer.stop()


func on_sheep_enter(body: Node2D):
	if not body.is_in_group("sheep"):
		return

	var sheep = body as Sheep

	if not sheep.current_phase == phase:
		return

	var has_sheeps = sheeps_queue.size() > 0

	if has_sheeps:
		var last_sheep = sheeps_queue[sheeps_queue.size()]
		sheep.set_follow_target(last_sheep)
	else:
		sheep.set_follow_target($Rig/tank)

	sheeps_queue.append(sheep)


	if $Timer.is_stopped():
		$Timer.start()
