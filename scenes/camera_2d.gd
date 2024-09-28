extends Camera2D

@export var target: Node2D

func _physics_process(delta: float) -> void:
	# follow target
	if target:
		position = target.position
