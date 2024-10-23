extends Camera2D

class_name FollowingCamera

@export var target: Node2D
@export var target_offset_x: float = 0.0
@export var smoothing: float = 5.0

func _ready() -> void:
	if !target:
		push_error("Target is not set for FollowingCamera")

func _physics_process(delta):
	position.x = lerpf(position.x, target.position.x + target_offset_x, smoothing * delta)
